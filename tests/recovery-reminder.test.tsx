import { fireEvent, render, screen } from "@testing-library/react";
import { beforeEach, describe, expect, it, vi } from "vitest";
import { RecoveryReminder } from "@/components/recovery-reminder";
import { confirmRecoveryCodeSaved, markRecoveryCodeUnconfirmed } from "@/lib/recovery-reminder";

describe("recovery code reminder", () => {
  beforeEach(() => localStorage.clear());

  it("offers to create a new code while a shown code is unconfirmed", async () => {
    markRecoveryCodeUnconfirmed("u1");
    const onCreate = vi.fn();
    render(<RecoveryReminder onCreate={onCreate}/>);
    fireEvent.click(await screen.findByRole("button", { name: "Create recovery code" }));
    expect(onCreate).toHaveBeenCalled();
  });

  it("stays hidden once saving is confirmed", async () => {
    markRecoveryCodeUnconfirmed("u1");
    confirmRecoveryCodeSaved("u1");
    render(<RecoveryReminder onCreate={() => undefined}/>);
    await Promise.resolve();
    expect(screen.queryByRole("button")).toBeNull();
  });
});
