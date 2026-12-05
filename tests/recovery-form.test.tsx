import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";

const mocks = vi.hoisted(() => ({
  replace: vi.fn(), getUser: vi.fn(), updateUser: vi.fn(), single: vi.fn(), updateEq: vi.fn(), highSecurity: vi.fn(),
  rewrap: vi.fn(), setMaster: vi.fn(), restore: vi.fn(), getMaster: vi.fn(), deviceReset: vi.fn(), freshVault: vi.fn(), confirmSaved: vi.fn(),
}));

vi.mock("next/navigation", () => ({ useRouter: () => ({ replace: mocks.replace }) }));
vi.mock("@/lib/crypto", () => ({
  rewrapAccountKeyWithRecovery: mocks.rewrap,
  normalizeRecoveryCode: (code: string) => code.replace(/\s+/g, ""),
  formatRecoveryCode: (code: string) => code.match(/.{1,4}/g)?.join(" ") ?? "",
}));
vi.mock("@/lib/key-vault", () => ({
  setAccountMasterKey: mocks.setMaster, isHighSecurityMode: mocks.highSecurity,
  restoreAccountMasterKey: mocks.restore, getAccountMasterKey: mocks.getMaster,
}));
vi.mock("@/lib/recovery-repository", () => ({
  RecoveryError: class extends Error { constructor(readonly code: string) { super(code); } },
  resetPasswordWithDeviceKey: mocks.deviceReset,
  startFreshVault: mocks.freshVault,
  confirmRecoveryCodeSaved: mocks.confirmSaved,
}));
vi.mock("@/lib/supabase/client", () => ({ createClient: () => ({
  auth: { getUser: mocks.getUser, updateUser: mocks.updateUser },
  from: () => ({
    select: () => ({ eq: () => ({ single: mocks.single }) }),
    update: () => ({ eq: mocks.updateEq }),
  }),
}) }));

import { RecoveryForm } from "@/components/recovery-form";

function fillPasswords(value = "new-long-password") {
  fireEvent.change(screen.getByLabelText("New password"), { target: { value } });
  fireEvent.change(screen.getByLabelText("Confirm new password"), { target: { value } });
}

describe("password recovery form", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    localStorage.clear();
    mocks.highSecurity.mockReturnValue(true);
    mocks.restore.mockResolvedValue(false);
    mocks.getUser.mockResolvedValue({ data: { user: { id: "user-1", email: "a@b.c" } }, error: null });
    mocks.single.mockResolvedValue({ data: { wrapped_by_recovery: { ciphertext: "wrapped" } }, error: null });
    mocks.rewrap.mockResolvedValue({ masterKey: { type: "secret" }, wrappedByPassword: { ciphertext: "new-wrap" } });
    mocks.updateUser.mockResolvedValue({ error: null });
    mocks.updateEq.mockResolvedValue({ error: null });
    mocks.freshVault.mockResolvedValue({ userId: "user-1", recoveryCode: "ABCDEFGHIJKLWXYZ" });
    mocks.deviceReset.mockResolvedValue({ userId: "user-1", recoveryCode: "QRSTUVWX1234" });
    mocks.getMaster.mockReturnValue({ type: "device-key" });
  });

  it("updates auth, stores the new key wrap, and unlocks the journals", async () => {
    render(<RecoveryForm/>);
    fireEvent.change(screen.getByLabelText("Recovery code"), { target: { value: "recovery-secret" } });
    fillPasswords();
    fireEvent.click(screen.getByRole("button", { name: "Update password & unlock" }));

    await waitFor(() => expect(mocks.replace).toHaveBeenCalledWith("/journal"));
    expect(mocks.rewrap).toHaveBeenCalledWith({ ciphertext: "wrapped" }, "recovery-secret", "new-long-password");
    expect(mocks.updateUser).toHaveBeenCalledWith({ password: "new-long-password" });
    expect(mocks.updateEq).toHaveBeenCalledWith("user_id", "user-1");
    expect(mocks.setMaster).toHaveBeenCalledWith({ type: "secret" }, "user-1", false);
    expect(mocks.updateUser.mock.invocationCallOrder[0]).toBeLessThan(mocks.updateEq.mock.invocationCallOrder[0]);
  });

  it("does not contact Supabase when password confirmation differs", () => {
    render(<RecoveryForm/>);
    fireEvent.change(screen.getByLabelText("Recovery code"), { target: { value: "recovery-secret" } });
    fireEvent.change(screen.getByLabelText("New password"), { target: { value: "new-long-password" } });
    fireEvent.change(screen.getByLabelText("Confirm new password"), { target: { value: "different-password" } });
    fireEvent.click(screen.getByRole("button", { name: "Update password & unlock" }));
    expect(screen.getByRole("status")).toHaveTextContent("do not match");
    expect(mocks.single).not.toHaveBeenCalled();
  });

  it("allows persistence after recovery only when high security mode is off", async () => {
    mocks.highSecurity.mockReturnValue(false);
    render(<RecoveryForm/>);
    fireEvent.change(screen.getByLabelText("Recovery code"), { target: { value: "recovery-secret" } });
    fillPasswords();
    fireEvent.click(screen.getByRole("button", { name: "Update password & unlock" }));
    await waitFor(() => expect(mocks.setMaster).toHaveBeenCalledWith({ type: "secret" }, "user-1", true));
  });

  it("explains where the recovery code came from", () => {
    render(<RecoveryForm/>);
    expect(screen.getByText("Where is my recovery code?")).toBeInTheDocument();
    expect(screen.getByText(/shown once/)).toBeInTheDocument();
    expect(screen.getByText(/never stores it/)).toBeInTheDocument();
  });

  it("lost code: warns, requires explicit confirmation, then starts a fresh vault and shows the new code", async () => {
    render(<RecoveryForm/>);
    fireEvent.click(screen.getByRole("button", { name: "I don't have my recovery code" }));
    expect(screen.getByRole("alert")).toHaveTextContent("cannot be opened by anyone");
    expect(screen.queryByLabelText("Recovery code")).toBeNull();
    fillPasswords();
    const submit = screen.getByRole("button", { name: "Delete everything and start over" });
    expect(submit).toBeDisabled();
    fireEvent.click(screen.getByLabelText(/permanently deleted/));
    fireEvent.change(screen.getByLabelText("Type DELETE to confirm"), { target: { value: "delet" } });
    expect(submit).toBeDisabled();
    fireEvent.change(screen.getByLabelText("Type DELETE to confirm"), { target: { value: "delete" } });
    expect(submit).toBeEnabled();
    fireEvent.click(submit);

    await waitFor(() => expect(mocks.freshVault).toHaveBeenCalledWith("new-long-password"));
    expect(await screen.findByTestId("recovery-code")).toHaveTextContent("ABCD EFGH IJKL WXYZ");
    expect(mocks.replace).not.toHaveBeenCalled();
  });

  it("offers the key saved in this browser and sets a new password without the code", async () => {
    mocks.restore.mockResolvedValue(true);
    render(<RecoveryForm/>);
    expect(await screen.findByText(/this browser still holds your journal key/)).toBeInTheDocument();
    expect(screen.queryByLabelText("Recovery code")).toBeNull();
    fillPasswords();
    fireEvent.click(screen.getByRole("button", { name: "Set new password" }));
    await waitFor(() => expect(mocks.deviceReset).toHaveBeenCalledWith({ type: "device-key" }, "new-long-password"));
    expect(await screen.findByTestId("recovery-code")).toHaveTextContent("QRST UVWX 1234");
  });
});
