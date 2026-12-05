import { fireEvent, render, screen } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { RecoveryCodeSaver, recoveryCodeFileText } from "@/components/recovery-code-saver";

describe("recovery code saver", () => {
  it("keeps continue disabled until the box is ticked and the last four characters match", () => {
    const done = vi.fn();
    render(<RecoveryCodeSaver code="abcdEFGH-_xyz9" onDone={done}/>);
    const next = screen.getByRole("button", { name: "I saved it — continue" });
    expect(next).toBeDisabled();
    fireEvent.click(screen.getByLabelText(/somewhere safe/));
    expect(next).toBeDisabled();
    fireEvent.change(screen.getByLabelText("Type the last 4 characters of the code"), { target: { value: "XYZ9" } });
    expect(screen.getByRole("alert")).toHaveTextContent("do not match");
    expect(next).toBeDisabled();
    fireEvent.change(screen.getByLabelText("Type the last 4 characters of the code"), { target: { value: "xyz9" } });
    expect(next).toBeEnabled();
    fireEvent.click(next);
    expect(done).toHaveBeenCalled();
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
