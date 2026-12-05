import { beforeEach, describe, expect, it, vi } from "vitest";

const m = vi.hoisted(() => ({
  getUser: vi.fn(), signIn: vi.fn(), signOut: vi.fn(), rpc: vi.fn(), remove: vi.fn(), list: vi.fn(),
  deleteJournal: vi.fn(), pending: vi.fn(), retry: vi.fn(), clearKey: vi.fn(async () => undefined),
}));

vi.mock("@/lib/supabase/client", () => ({ createClient: () => ({
  auth: { getUser: m.getUser, signInWithPassword: m.signIn, signOut: m.signOut },
  from: () => ({ select: async () => ({ data: [{ id: "j1" }, { id: "j2" }], error: null }) }),
  rpc: m.rpc,
  storage: { from: () => ({ remove: m.remove, list: m.list }) },
}) }));
vi.mock("@/lib/journal-repository", () => ({
  deleteEncryptedJournal: m.deleteJournal,
  listPendingAssetDeletions: m.pending,
  retryPendingAssetDeletion: m.retry,
  JournalDeletionCleanupError: class extends Error {},
}));
vi.mock("@/lib/key-vault", () => ({ clearPersistedAccountMasterKey: m.clearKey }));

import { AccountDeletionError, deleteOwnAccount } from "@/lib/account-repository";

describe("deleteOwnAccount", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    m.clearKey.mockResolvedValue(undefined);
    localStorage.clear();
    m.getUser.mockResolvedValue({ data: { user: { id: "u1", email: "a@b.c" } }, error: null });
    m.signIn.mockResolvedValue({ error: null });
    m.signOut.mockResolvedValue({});
    m.rpc.mockResolvedValue({ error: null });
    m.remove.mockResolvedValue({ error: null });
    m.pending.mockResolvedValue([{ id: "p1", journal_id: "j", storage_paths: ["x"], created_at: "" }]);
    m.list.mockImplementation(async (path: string) => ({ data: path === "u1" ? [{ name: "j9" }] : [{ name: "a.bin" }], error: null }));
    m.deleteJournal.mockResolvedValue(undefined);
    localStorage.setItem("pin-paper-cloud-draft-v2:j1", "{}");
    localStorage.setItem("pin-paper-wrapped-key:u1", "{}");
    localStorage.setItem("other", "keep");
  });

  it("deletes journals, leftovers and the account, then clears local data", async () => {
    await deleteOwnAccount("secret-password");
    expect(m.signIn).toHaveBeenCalledWith({ email: "a@b.c", password: "secret-password" });
    expect(m.deleteJournal).toHaveBeenCalledTimes(2);
    expect(m.retry).toHaveBeenCalledWith(expect.objectContaining({ id: "p1" }));
    expect(m.remove).toHaveBeenCalledWith(["u1/j9/a.bin"]);
    expect(m.rpc).toHaveBeenCalledWith("delete_own_account");
    expect(m.clearKey).toHaveBeenCalled();
    expect(localStorage.getItem("pin-paper-cloud-draft-v2:j1")).toBeNull();
    expect(localStorage.getItem("pin-paper-wrapped-key:u1")).toBeNull();
    expect(localStorage.getItem("other")).toBe("keep");
  });

  it("deletes nothing when the password is wrong", async () => {
    m.signIn.mockResolvedValue({ error: { message: "Invalid login" } });
    await expect(deleteOwnAccount("nope")).rejects.toMatchObject({ code: "wrong-password" });
    expect(m.deleteJournal).not.toHaveBeenCalled();
    expect(m.rpc).not.toHaveBeenCalled();
  });

  it("reports a cleanup error without signing out when the server refuses", async () => {
    m.rpc.mockResolvedValue({ error: { message: "account_media_remaining" } });
    const error = await deleteOwnAccount("pw").catch(e => e);
    expect(error).toBeInstanceOf(AccountDeletionError);
    expect(error.code).toBe("cleanup");
    expect(m.signOut).not.toHaveBeenCalled();
  });
});
