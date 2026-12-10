import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";

const m = vi.hoisted(() => ({
  router: { replace: vi.fn(), push: vi.fn(), refresh: vi.fn() },
  signIn: vi.fn(), insert: vi.fn(), maybeSingle: vi.fn(),
}));

vi.mock("next/navigation", () => ({ useRouter: () => m.router }));
vi.mock("@/lib/supabase/client", () => ({ createClient: () => ({
  auth: { getSession: async () => ({ data: { session: null }, error: null }), signInWithPassword: m.signIn },
  from: () => ({ select: () => ({ eq: () => ({ maybeSingle: m.maybeSingle }) }), insert: m.insert }),
}) }));
vi.mock("@/lib/crypto", () => ({
  createAccountKeyBundle: async () => ({ masterKey: {}, recoveryCode: "abcdEFGHijklMNOP", wrappedByPassword: { p: 1 }, wrappedByRecovery: { r: 1 } }),
  unwrapKey: vi.fn(),
  formatRecoveryCode: (code: string) => code.match(/.{1,4}/g)?.join(" ") ?? "",
  normalizeRecoveryCode: (code: string) => code.replace(/\s+/g, ""),
}));
vi.mock("@/lib/key-vault", () => ({
  isHighSecurityMode: () => false, restoreAccountMasterKey: async () => false, setAccountMasterKey: vi.fn(), setHighSecurityMode: vi.fn(),
}));

import AuthForm from "@/components/auth-form";

describe("first sign-in recovery code", () => {
  beforeEach(() => {
    vi.clearAllMocks();
    localStorage.clear();
    m.signIn.mockResolvedValue({ data: { user: { id: "u1" } }, error: null });
    m.maybeSingle.mockResolvedValue({ data: null, error: null });
    m.insert.mockResolvedValue({ error: null });
  });

  it("replaces the form with the save step and remembers it until confirmed", async () => {
    render(<AuthForm/>);
    fireEvent.change(screen.getByLabelText("Email"), { target: { value: "person@example.com" } });
    fireEvent.change(screen.getByLabelText("Password"), { target: { value: "long-password" } });
    fireEvent.click(screen.getByRole("button", { name: "Open my journals" }));

    expect(await screen.findByTestId("recovery-code")).toHaveTextContent("abcd EFGH ijkl MNOP");
    expect(screen.queryByLabelText("Email")).toBeNull();
    expect(localStorage.getItem("pin-paper-recovery-unconfirmed:u1")).not.toBeNull();
    const next = screen.getByRole("button", { name: "I saved it — continue" });
    expect(next).toBeDisabled();

    vi.spyOn(window, "print").mockImplementation(() => undefined);
    fireEvent.click(screen.getByRole("button", { name: "Print" }));
    fireEvent.click(next);
    await waitFor(() => expect(m.router.push).toHaveBeenCalledWith("/journal"));
    expect(localStorage.getItem("pin-paper-recovery-unconfirmed:u1")).toBeNull();
  });

  it("lets the person skip the save step for now and keeps the reminder", async () => {
    render(<AuthForm/>);
    fireEvent.change(screen.getByLabelText("Email"), { target: { value: "person@example.com" } });
    fireEvent.change(screen.getByLabelText("Password"), { target: { value: "long-password" } });
    fireEvent.click(screen.getByRole("button", { name: "Open my journals" }));

    fireEvent.click(await screen.findByRole("button", { name: "Remind me later" }));
    await waitFor(() => expect(m.router.push).toHaveBeenCalledWith("/journal"));
    expect(localStorage.getItem("pin-paper-recovery-unconfirmed:u1")).not.toBeNull();
  });
});
