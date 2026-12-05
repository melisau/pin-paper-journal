import { fireEvent, render, screen, waitFor } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";

const m = vi.hoisted(() => ({ del: vi.fn(), refresh: vi.fn() }));
vi.mock("next/navigation", () => ({ useRouter: () => ({ refresh: m.refresh, replace: vi.fn() }) }));
vi.mock("@/lib/account-repository", () => ({
  deleteOwnAccount: m.del,
  AccountDeletionError: class extends Error { constructor(readonly code: string) { super(code); } },
}));

import { DeleteAccountForm } from "@/components/delete-account-form";
import { PrivacyPage } from "@/components/legal/privacy-page";

describe("delete account page", () => {
  beforeEach(() => { vi.clearAllMocks(); m.del.mockResolvedValue(undefined); });

  it("asks signed-out visitors to sign in", () => {
    render(<DeleteAccountForm signedIn={false} />);
    expect(screen.getByRole("link", { name: "Sign in" })).toHaveAttribute("href", "/login");
    expect(screen.queryByLabelText(/Password/)).toBeNull();
  });

  it("requires the confirmation box before deleting", async () => {
    render(<DeleteAccountForm signedIn />);
    fireEvent.change(screen.getByLabelText(/Password/), { target: { value: "pw" } });
    fireEvent.click(screen.getByRole("button", { name: /Delete my account/ }));
    expect(m.del).not.toHaveBeenCalled();
    fireEvent.click(screen.getByRole("checkbox"));
    fireEvent.click(screen.getByRole("button", { name: /Delete my account/ }));
    await waitFor(() => expect(m.del).toHaveBeenCalledWith("pw"));
    expect(await screen.findByText(/permanently deleted/)).toBeInTheDocument();
  });

  it("marks the privacy policy as a draft", () => {
    render(<PrivacyPage />);
    expect(screen.getByRole("note")).toHaveTextContent(/DRAFT/);
  });
});
