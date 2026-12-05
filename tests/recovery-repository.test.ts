import { beforeEach, describe, expect, it, vi } from "vitest";

const m = vi.hoisted(() => ({
  getUser: vi.fn(), signIn: vi.fn(), updateUser: vi.fn(), single: vi.fn(), updateEq: vi.fn(), upsert: vi.fn(), limit: vi.fn(),
  deleteAll: vi.fn(), clearLocal: vi.fn(), clearKey: vi.fn(), setMaster: vi.fn(),
  bundle: vi.fn(), recoveryWrap: vi.fn(), unwrapKey: vi.fn(), wrapKey: vi.fn(), unwrapJournal: vi.fn(),
  updates: [] as unknown[],
}));

vi.mock("@/lib/supabase/client", () => ({ createClient: () => ({
  auth: { getUser: m.getUser, signInWithPassword: m.signIn, updateUser: m.updateUser },
  from: () => ({
    select: () => ({ eq: () => ({ single: m.single }), limit: m.limit }),
    update: (value: unknown) => { m.updates.push(value); return { eq: m.updateEq }; },
    upsert: m.upsert,
  }),
}) }));
vi.mock("@/lib/crypto", () => ({
  createAccountKeyBundle: m.bundle, createRecoveryWrap: m.recoveryWrap, unwrapKey: m.unwrapKey,
  wrapKey: m.wrapKey, unwrapJournalKey: m.unwrapJournal,
}));
vi.mock("@/lib/account-repository", () => ({ deleteAllEncryptedContent: m.deleteAll, clearLocalAccountData: m.clearLocal }));
vi.mock("@/lib/key-vault", () => ({ clearPersistedAccountMasterKey: m.clearKey, isHighSecurityMode: () => false, setAccountMasterKey: m.setMaster }));

import { hasUnconfirmedRecoveryCode, resetPasswordWithDeviceKey, rotateRecoveryCode, startFreshVault } from "@/lib/recovery-repository";

describe("recovery without the old code", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    m.updates.length = 0;
    localStorage.clear();
    m.getUser.mockResolvedValue({ data: { user: { id: "u1", email: "a@b.c" } }, error: null });
    m.signIn.mockResolvedValue({ error: null });
    m.updateUser.mockResolvedValue({ error: null });
    m.single.mockResolvedValue({ data: { wrapped_by_password: { w: "pw" } }, error: null });
    m.updateEq.mockResolvedValue({ error: null });
    m.upsert.mockResolvedValue({ error: null });
    m.limit.mockResolvedValue({ data: [{ wrapped_key_by_master: { j: 1 } }], error: null });
    m.deleteAll.mockResolvedValue(undefined);
    m.clearKey.mockResolvedValue(undefined);
    m.bundle.mockResolvedValue({ masterKey: { k: "new" }, recoveryCode: "NEWCODE", wrappedByPassword: { w: "new-pw" }, wrappedByRecovery: { w: "new-rc" } });
    m.recoveryWrap.mockResolvedValue({ recoveryCode: "ROTATED", wrappedByRecovery: { w: "rc2" } });
    m.unwrapKey.mockResolvedValue({ k: "master" });
    m.wrapKey.mockResolvedValue({ w: "pw2" });
    m.unwrapJournal.mockResolvedValue({ k: "journal" });
  });

  it("rotates the recovery code after checking the password, using the server's master key", async () => {
    const result = await rotateRecoveryCode("my-password");
    expect(m.signIn).toHaveBeenCalledWith({ email: "a@b.c", password: "my-password" });
    expect(m.unwrapKey).toHaveBeenCalledWith({ w: "pw" }, "my-password");
    expect(m.recoveryWrap).toHaveBeenCalledWith({ k: "master" });
    expect(m.updates).toEqual([expect.objectContaining({ wrapped_by_recovery: { w: "rc2" } })]);
    expect(m.updates[0]).not.toHaveProperty("wrapped_by_password");
    expect(result).toEqual({ userId: "u1", recoveryCode: "ROTATED" });
    expect(hasUnconfirmedRecoveryCode()).toBe(true);
  });

  it("does not rotate with a wrong password", async () => {
    m.signIn.mockResolvedValue({ error: { message: "Invalid login" } });
    await expect(rotateRecoveryCode("nope")).rejects.toMatchObject({ code: "wrong-password" });
    expect(m.updateEq).not.toHaveBeenCalled();
  });

  it("device key: refuses a key that opens none of the journals", async () => {
    m.unwrapJournal.mockRejectedValue(new Error("decrypt"));
    await expect(resetPasswordWithDeviceKey({} as CryptoKey, "new-password-1")).rejects.toMatchObject({ code: "key-mismatch" });
    expect(m.updateUser).not.toHaveBeenCalled();
    expect(m.updateEq).not.toHaveBeenCalled();
  });

  it("device key: sets the password and replaces both wraps together", async () => {
    const result = await resetPasswordWithDeviceKey({ k: "device" } as unknown as CryptoKey, "new-password-1");
    expect(m.updateUser).toHaveBeenCalledWith({ password: "new-password-1" });
    expect(m.updates).toEqual([expect.objectContaining({ wrapped_by_password: { w: "pw2" }, wrapped_by_recovery: { w: "rc2" } })]);
    expect(m.setMaster).toHaveBeenCalledWith({ k: "device" }, "u1", true);
    expect(result.recoveryCode).toBe("ROTATED");
  });

  it("fresh vault: password first, then content deletion, then a brand-new key bundle", async () => {
    const result = await startFreshVault("new-password-1");
    expect(m.updateUser.mock.invocationCallOrder[0]).toBeLessThan(m.deleteAll.mock.invocationCallOrder[0]);
    expect(m.deleteAll).toHaveBeenCalledWith("u1");
    expect(m.deleteAll.mock.invocationCallOrder[0]).toBeLessThan(m.upsert.mock.invocationCallOrder[0]);
    expect(m.clearLocal).toHaveBeenCalledWith("u1");
    expect(m.upsert).toHaveBeenCalledWith(expect.objectContaining({ user_id: "u1", wrapped_by_password: { w: "new-pw" }, wrapped_by_recovery: { w: "new-rc" } }), { onConflict: "user_id" });
    expect(m.setMaster).toHaveBeenCalledWith({ k: "new" }, "u1", true);
    expect(result).toEqual({ userId: "u1", recoveryCode: "NEWCODE" });
  });

  it("fresh vault: a retry with the same password is not blocked by Supabase's same-password error", async () => {
    m.updateUser.mockResolvedValue({ error: { code: "same_password", message: "New password should be different from the old password." } });
    await expect(startFreshVault("new-password-1")).resolves.toMatchObject({ recoveryCode: "NEWCODE" });
  });

  it("fresh vault: keeps the old bundle when content deletion fails", async () => {
    m.deleteAll.mockRejectedValue(Object.assign(new Error("photos"), { code: "cleanup" }));
    await expect(startFreshVault("new-password-1")).rejects.toMatchObject({ code: "cleanup" });
    expect(m.upsert).not.toHaveBeenCalled();
  });
});
