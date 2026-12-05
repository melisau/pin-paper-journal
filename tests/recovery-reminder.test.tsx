import { render, screen } from "@testing-library/react";
import { beforeEach, describe, expect, it } from "vitest";
import { RecoveryReminder } from "@/components/recovery-reminder";
import { confirmRecoveryCodeSaved, markRecoveryCodeUnconfirmed } from "@/lib/recovery-reminder";

describe("recovery code reminder", () => {
  beforeEach(() => localStorage.clear());

  it("shows a link to create a new code while a shown code is unconfirmed", async () => {
    markRecoveryCodeUnconfirmed("u1");
    render(<RecoveryReminder/>);
    expect(await screen.findByRole("link", { name: "Create recovery code" })).toHaveAttribute("href", "/account/recovery-code");
  });

  it("stays hidden once saving is confirmed", async () => {
    markRecoveryCodeUnconfirmed("u1");
    confirmRecoveryCodeSaved("u1");
    render(<RecoveryReminder/>);
    await Promise.resolve();
    expect(screen.queryByRole("link")).toBeNull();
  });
});
