import { createClient } from "@/lib/supabase/client";
import {
  createAccountKeyBundle,
  createRecoveryWrap,
  unwrapJournalKey,
  unwrapKey,
  wrapKey,
  type MasterWrappedKey,
  type WrappedKey,
} from "@/lib/crypto";
import { clearLocalAccountData, deleteAllEncryptedContent } from "@/lib/account-repository";
import { markRecoveryCodeUnconfirmed } from "@/lib/recovery-reminder";
import { clearPersistedAccountMasterKey, isHighSecurityMode, setAccountMasterKey } from "@/lib/key-vault";

/**
 * Recovery paths that do not need the old recovery code (see mobile/SHARED_CONTRACT.md §3):
 * - a new recovery code while the account password is known (settings),
 * - a new password with the master key this browser still holds,
 * - starting a fresh encrypted vault when neither the password nor the code is left.
 * None of them weakens the encryption: a key is only ever rewrapped by someone who
 * already holds it, and the reset deletes the content that can no longer be opened.
 */

export type RecoveryErrorCode = "session" | "wrong-password" | "key-mismatch" | "cleanup" | "server";

export { confirmRecoveryCodeSaved, hasUnconfirmedRecoveryCode, markRecoveryCodeUnconfirmed } from "@/lib/recovery-reminder";

export class RecoveryError extends Error {
  constructor(readonly code: RecoveryErrorCode, detail?: string) {
    super(detail || code);
    this.name = "RecoveryError";
  }
}

const wrappedKeyCacheKey = (userId: string) => `pin-paper-wrapped-key:${userId}`;
async function currentUser() {
  const supabase = createClient();
  const { data, error } = await supabase.auth.getUser();
  if (error || !data.user) throw new RecoveryError("session", error?.message);
  return { supabase, user: data.user };
}

/** Supabase refuses to "change" a password to the one it already has; for a retry that is fine. */
async function setAuthPassword(password: string) {
  const { error } = await createClient().auth.updateUser({ password });
  if (error && !/same_password|should be different/i.test(`${(error as { code?: string }).code ?? ""} ${error.message}`)) {
    throw new RecoveryError("server", error.message);
  }
}

async function rememberMasterKey(userId: string, masterKey: CryptoKey, wrappedByPassword: WrappedKey) {
  await setAccountMasterKey(masterKey, userId, !isHighSecurityMode());
  try { localStorage.setItem(wrappedKeyCacheKey(userId), JSON.stringify(wrappedByPassword)); } catch { /* ignore */ }
}

/**
 * Settings: replaces the recovery code. The password opens the master key from the
 * server bundle, so the new code always matches the key the journals use. The old
 * code stops working.
 */
export async function rotateRecoveryCode(password: string) {
  const { supabase, user } = await currentUser();
  if (!user.email) throw new RecoveryError("session");
  const { error: authError } = await supabase.auth.signInWithPassword({ email: user.email, password });
  if (authError) throw new RecoveryError("wrong-password", authError.message);
  const { data, error } = await supabase.from("user_key_bundles").select("wrapped_by_password").eq("user_id", user.id).single();
  if (error || !data) throw new RecoveryError("server", error?.message);
  let masterKey: CryptoKey;
  try {
    masterKey = await unwrapKey(data.wrapped_by_password as WrappedKey, password);
  } catch {
    throw new RecoveryError("key-mismatch");
  }
  const { recoveryCode, wrappedByRecovery } = await createRecoveryWrap(masterKey);
  const { error: updateError } = await supabase
    .from("user_key_bundles")
    .update({ wrapped_by_recovery: wrappedByRecovery, updated_at: new Date().toISOString() })
    .eq("user_id", user.id);
  if (updateError) throw new RecoveryError("server", updateError.message);
  markRecoveryCodeUnconfirmed(user.id);
  return { userId: user.id, recoveryCode };
}

/**
 * Checks a master key kept on this device against the account's journals. A key left
 * from an earlier vault would open none of them; with no journals there is nothing
 * to lose, and both wraps are replaced together, so the bundle stays consistent.
 */
async function deviceKeyOpensJournals(masterKey: CryptoKey) {
  const { data, error } = await createClient().from("journals").select("wrapped_key_by_master").limit(5);
  if (error) throw new RecoveryError("server", error.message);
  if (!data?.length) return true;
  for (const row of data) {
    try {
      await unwrapJournalKey(masterKey, row.wrapped_key_by_master as MasterWrappedKey);
      return true;
    } catch { /* try the next journal */ }
  }
  return false;
}

/**
 * Reset link opened in a browser that still holds the unlocked master key: set the new
 * password without the recovery code, and issue a new recovery code at the same time.
 */
export async function resetPasswordWithDeviceKey(masterKey: CryptoKey, newPassword: string) {
  const { supabase, user } = await currentUser();
  if (!await deviceKeyOpensJournals(masterKey)) throw new RecoveryError("key-mismatch");
  const wrappedByPassword = await wrapKey(masterKey, newPassword);
  const { recoveryCode, wrappedByRecovery } = await createRecoveryWrap(masterKey);
  await setAuthPassword(newPassword);
  const { error } = await supabase
    .from("user_key_bundles")
    .update({ wrapped_by_password: wrappedByPassword, wrapped_by_recovery: wrappedByRecovery, updated_at: new Date().toISOString() })
    .eq("user_id", user.id);
  if (error) throw new RecoveryError("server", error.message);
  await rememberMasterKey(user.id, masterKey, wrappedByPassword);
  markRecoveryCodeUnconfirmed(user.id);
  return { userId: user.id, recoveryCode };
}

/**
 * No password and no recovery code: the old journals can never be opened again. With
 * the person's explicit confirmation, set the new password, delete every journal and
 * photo, and start a fresh encrypted vault (new master key, new recovery code) on the
 * same account. Safe to retry: each step can run again after a failure.
 */
export async function startFreshVault(newPassword: string) {
  const { supabase, user } = await currentUser();
  await setAuthPassword(newPassword);
  try {
    await deleteAllEncryptedContent(user.id);
  } catch (error) {
    const code = (error as { code?: string }).code === "cleanup" ? "cleanup" : "server";
    throw new RecoveryError(code, error instanceof Error ? error.message : undefined);
  }
  await clearPersistedAccountMasterKey().catch(() => undefined);
  clearLocalAccountData(user.id);
  const bundle = await createAccountKeyBundle(newPassword);
  const { error } = await supabase.from("user_key_bundles").upsert({
    user_id: user.id,
    wrapped_by_password: bundle.wrappedByPassword,
    wrapped_by_recovery: bundle.wrappedByRecovery,
    updated_at: new Date().toISOString(),
  }, { onConflict: "user_id" });
  if (error) throw new RecoveryError("server", error.message);
  await rememberMasterKey(user.id, bundle.masterKey, bundle.wrappedByPassword);
  markRecoveryCodeUnconfirmed(user.id);
  return { userId: user.id, recoveryCode: bundle.recoveryCode };
}
