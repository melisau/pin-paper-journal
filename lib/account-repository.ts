import { createClient } from "@/lib/supabase/client";
import { deleteEncryptedJournal, JournalDeletionCleanupError, listPendingAssetDeletions, retryPendingAssetDeletion } from "@/lib/journal-repository";
import { clearPersistedAccountMasterKey } from "@/lib/key-vault";

const BUCKET = "encrypted-journal-assets";

export class AccountDeletionError extends Error {
  constructor(readonly code: "wrong-password" | "cleanup" | "server", detail?: string) {
    super(detail || code);
    this.name = "AccountDeletionError";
  }
}

/** Lists every object under `{userId}/` so orphaned files cannot block deletion. */
async function listOwnedObjects(userId: string): Promise<string[]> {
  const storage = createClient().storage.from(BUCKET);
  const { data: folders, error } = await storage.list(userId, { limit: 1000 });
  if (error) throw new AccountDeletionError("cleanup", error.message);
  const paths: string[] = [];
  for (const entry of folders ?? []) {
    const { data: files, error: fileError } = await storage.list(`${userId}/${entry.name}`, { limit: 1000 });
    if (fileError) throw new AccountDeletionError("cleanup", fileError.message);
    if (!files?.length) paths.push(`${userId}/${entry.name}`);
    for (const file of files ?? []) paths.push(`${userId}/${entry.name}/${file.name}`);
  }
  return paths;
}

/**
 * Deletes every journal, page and encrypted photo the signed-in user owns, and any
 * Storage object left under `{userId}/`. Used by account deletion and by the
 * "I lost my recovery code" vault reset. The key bundle and auth user stay.
 */
export async function deleteAllEncryptedContent(userId: string) {
  const supabase = createClient();
  const { data: journals, error: journalsError } = await supabase.from("journals").select("id");
  if (journalsError) throw new AccountDeletionError("server", journalsError.message);
  for (const journal of journals ?? []) {
    try {
      await deleteEncryptedJournal(journal.id as string);
    } catch (error) {
      if (!(error instanceof JournalDeletionCleanupError)) throw new AccountDeletionError("server", error instanceof Error ? error.message : undefined);
    }
  }

  try {
    for (const job of await listPendingAssetDeletions()) await retryPendingAssetDeletion(job);
    const leftovers = await listOwnedObjects(userId);
    if (leftovers.length) {
      const { error } = await supabase.storage.from(BUCKET).remove(leftovers);
      if (error) throw new AccountDeletionError("cleanup", error.message);
    }
  } catch (error) {
    if (error instanceof AccountDeletionError) throw error;
    throw new AccountDeletionError("cleanup", error instanceof Error ? error.message : undefined);
  }
}

/**
 * Permanently deletes the signed-in account: re-checks the password, deletes every
 * journal (and its encrypted photos), then removes the auth user through the
 * `delete_own_account` RPC. Local keys and caches are cleared afterwards.
 */
export async function deleteOwnAccount(password: string) {
  const supabase = createClient();
  const { data: userData, error: userError } = await supabase.auth.getUser();
  const user = userData?.user;
  if (userError || !user?.email) throw new AccountDeletionError("server", userError?.message ?? "Not signed in");

  const { error: authError } = await supabase.auth.signInWithPassword({ email: user.email, password });
  if (authError) throw new AccountDeletionError("wrong-password", authError.message);

  await deleteAllEncryptedContent(user.id);

  const { error: deleteError } = await supabase.rpc("delete_own_account");
  if (deleteError) {
    const cleanup = /account_cleanup_pending|account_media_remaining/.test(deleteError.message);
    throw new AccountDeletionError(cleanup ? "cleanup" : "server", deleteError.message);
  }

  await supabase.auth.signOut({ scope: "local" }).catch(() => undefined);
  await clearPersistedAccountMasterKey().catch(() => undefined);
  clearLocalAccountData(user.id);
}

export function clearLocalAccountData(userId: string) {
  try {
    for (let i = localStorage.length - 1; i >= 0; i--) {
      const key = localStorage.key(i);
      if (key && (key.startsWith("pin-paper-cloud-draft-v2:") || key === `pin-paper-wrapped-key:${userId}` || key === `pin-paper-recovery-unconfirmed:${userId}`)) localStorage.removeItem(key);
    }
  } catch { /* storage may be unavailable */ }
  try { indexedDB.deleteDatabase("pin-paper-encrypted-assets"); } catch { /* ignore */ }
}
