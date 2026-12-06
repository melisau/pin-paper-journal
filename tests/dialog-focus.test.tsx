import { fireEvent, render, screen } from "@testing-library/react";
import { useState } from "react";
import { describe, expect, it } from "vitest";
import { DialogSection } from "@/components/dialog-section";

function Harness() {
  const [open, setOpen] = useState(false);
  return <>
    <button onClick={() => setOpen(true)}>open</button>
    {open && <DialogSection aria-label="demo" onClose={() => setOpen(false)}>
      <button>first</button><button>last</button>
    </DialogSection>}
  </>;
}

describe("modal dialog keyboard behaviour", () => {
  it("moves focus in, keeps Tab inside, closes on Escape and returns focus", () => {
    render(<Harness/>);
    const opener = screen.getByRole("button", { name: "open" });
    opener.focus();
    fireEvent.click(opener);
    const first = screen.getByRole("button", { name: "first" });
    const last = screen.getByRole("button", { name: "last" });
    expect(first).toHaveFocus();
    last.focus();
    fireEvent.keyDown(document, { key: "Tab" });
    expect(first).toHaveFocus();
    fireEvent.keyDown(document, { key: "Tab", shiftKey: true });
    expect(last).toHaveFocus();
    fireEvent.keyDown(document, { key: "Escape" });
    expect(screen.queryByRole("dialog")).toBeNull();
    expect(opener).toHaveFocus();
  });

  it("does not close on Escape when no close handler is given", () => {
    render(<DialogSection aria-label="locked"><button>only</button></DialogSection>);
    fireEvent.keyDown(document, { key: "Escape" });
    expect(screen.getByRole("dialog")).toBeInTheDocument();
  });
});
