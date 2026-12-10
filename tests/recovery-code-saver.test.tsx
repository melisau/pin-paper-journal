import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { RecoveryCodeSaver, recoveryCodeFileText } from "@/components/recovery-code-saver";

describe("recovery code saver", () => {
  it("enables continue after one save action, with no typing", () => {
    const done = vi.fn();
    vi.spyOn(window, "print").mockImplementation(() => undefined);
    render(<RecoveryCodeSaver code="abcdEFGH-_xyz9" onDone={done}/>);
    const next = screen.getByRole("button", { name: "I saved it — continue" });
    expect(next).toBeDisabled();
    expect(screen.queryByRole("textbox")).toBeNull();
    expect(screen.queryByRole("checkbox")).toBeNull();
    fireEvent.click(screen.getByRole("button", { name: "Print" }));
    expect(next).toBeEnabled();
    fireEvent.click(next);
    expect(done).toHaveBeenCalled();
  });

  it("offers \"Remind me later\" only when the caller allows skipping", () => {
    const later = vi.fn();
    const { rerender } = render(<RecoveryCodeSaver code="abcd" onDone={() => undefined}/>);
    expect(screen.queryByRole("button", { name: "Remind me later" })).toBeNull();
    rerender(<RecoveryCodeSaver code="abcd" onDone={() => undefined} onLater={later}/>);
    fireEvent.click(screen.getByRole("button", { name: "Remind me later" }));
    expect(later).toHaveBeenCalled();
  });

  it("copies the raw code without the display spaces", async () => {
    const writeText = vi.fn(async () => undefined);
    Object.assign(navigator, { clipboard: { writeText } });
    render(<RecoveryCodeSaver code="abcdEFGHijkl" onDone={() => undefined}/>);
    expect(screen.getByTestId("recovery-code")).toHaveTextContent("abcd EFGH ijkl");
    fireEvent.click(screen.getByRole("button", { name: "Copy code" }));
    expect(writeText).toHaveBeenCalledWith("abcdEFGHijkl");
    expect(await screen.findByRole("button", { name: "Copied" })).toBeInTheDocument();
  });

  it("writes a download file that explains what the code is", () => {
    const text = recoveryCodeFileText("abcdEFGH", "me@example.com");
    expect(text).toContain("abcd EFGH");
    expect(text).toContain("Account: me@example.com");
    expect(text).toContain("never stores it");
  });
});
