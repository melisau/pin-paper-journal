import { fireEvent, render, screen, within } from "@testing-library/react";
import { describe, expect, it, vi } from "vitest";
import { JournalLibrary, type Book } from "@/components/journal-library";

const books: Book[] = [{ id: "one", title: "My Journal", tone: "rose", label: "notes" }];

function renderLibrary(overrides: Record<string, unknown> = {}) {
  const props = { books, onCreate: vi.fn(), onDelete: vi.fn(), onExport: vi.fn(), onImport: vi.fn(), onOpen: vi.fn(), onRename: vi.fn(), onToneChange: vi.fn(), onCoverChange: vi.fn(), ...overrides };
  render(<JournalLibrary {...props}/>);
  return props as typeof props & { onSignOut: ReturnType<typeof vi.fn> };
}

describe("JournalLibrary", () => {
  it("opens and creates journals", () => {
    const props = renderLibrary();
    fireEvent.click(screen.getByRole("button", { name: "Open My Journal" }));
    expect(props.onOpen).toHaveBeenCalledWith("one");
    expect(screen.getAllByRole("button", { name: "Create new journal" })).toHaveLength(1);
    fireEvent.click(screen.getByRole("button", { name: "New journal" }));
    expect(props.onCreate).not.toHaveBeenCalled();
    fireEvent.change(screen.getByRole("textbox", { name: "Journal name" }), { target: { value: "Trip notes" } });
    expect(screen.getByRole("button", { name: "Powder blue leather" })).toHaveAttribute("aria-pressed", "true");
    fireEvent.click(screen.getByRole("button", { name: "Create journal" }));
    expect(props.onCreate).toHaveBeenCalledWith({ title: "Trip notes", tone: "kraft", cover: "journal-11" });
  });
});

function openCardMenu(name = "Journal options: My Journal") {
  fireEvent.click(screen.getByRole("button", { name }));
  return screen.getByRole("menu", { name });
}

describe("JournalLibrary menus and states", () => {
  const pages = { one: { createdAt: "2026-12-01T10:00:00Z", updatedAt: new Date().toISOString(), pageCount: 142 } };

  it("renames a journal from the card menu", () => {
    const props = renderLibrary();
    fireEvent.click(within(openCardMenu()).getByRole("menuitem", { name: "Rename" }));
    const input = screen.getByRole("textbox", { name: "Journal name" });
    fireEvent.change(input, { target: { value: "Travel Notes" } });
    fireEvent.submit(input.closest("form")!);
    expect(props.onRename).toHaveBeenCalledWith("one", "Travel Notes");
  });

  it("requests deletion through the parent (which asks for confirmation)", () => {
    const props = renderLibrary();
    fireEvent.click(within(openCardMenu()).getByRole("menuitem", { name: "Delete" }));
    expect(props.onDelete).toHaveBeenCalledWith(books[0]);
  });

  it("closes the card menu with Escape and returns focus to its button", () => {
    renderLibrary();
    const button = screen.getByRole("button", { name: "Journal options: My Journal" });
    openCardMenu();
    fireEvent.keyDown(screen.getByRole("menu"), { key: "Escape" });
    expect(screen.queryByRole("menu")).not.toBeInTheDocument();
    expect(button).toHaveFocus();
  });

  it("changes a journal cover colour", () => {
    const props = renderLibrary();
    fireEvent.click(within(openCardMenu()).getByRole("menuitem", { name: "Change cover and colour" }));
    fireEvent.click(screen.getByRole("tab", { name: "Cover colours" }));
    fireEvent.click(screen.getByRole("button", { name: "Dusty lilac" }));
    expect(props.onToneChange).toHaveBeenCalledWith("one", "lilac");
  });

  it("offers thirteen equally framed ready-made journals", () => {
    const props = renderLibrary();
    fireEvent.click(within(openCardMenu()).getByRole("menuitem", { name: "Change cover and colour" }));
    expect(document.querySelectorAll(".appearance-cover-frame")).toHaveLength(13);
    fireEvent.click(screen.getByRole("button", { name: "Pastel pink linen" }));
    expect(props.onCoverChange).toHaveBeenCalledWith("one", "journal-10");
  });

  it("keeps import, export and account actions in the account menu", () => {
    const props = renderLibrary({ onSignOut: vi.fn(), storageUsage: { usedBytes: 1, quotaBytes: 100 } });
    const menu = openCardMenu("My account");
    expect(within(menu).getAllByRole("menuitem").map(item => item.textContent)).toEqual(["Import backup", "Export backup", "Encrypted storage", "Recovery code", "Privacy & security", "Delete your account", "Sign out"]);
    fireEvent.click(within(menu).getByRole("menuitem", { name: "Export backup" }));
    expect(props.onExport).toHaveBeenCalled();
    fireEvent.click(within(openCardMenu("My account")).getByRole("menuitem", { name: "Sign out" }));
    expect(props.onSignOut).toHaveBeenCalled();
  });

  it("shows page count and last update under the shelf", () => {
    renderLibrary({ journalStats: pages });
    expect(screen.getByText("142 pages · today")).toBeInTheDocument();
  });

  it("filters by name and offers a way out of an empty search", () => {
    renderLibrary();
    const search = screen.getByRole("searchbox", { name: "Search journals" });
    fireEvent.change(search, { target: { value: "zzz" } });
    expect(screen.getByText("No results found for “zzz”")).toBeInTheDocument();
    expect(screen.queryByRole("button", { name: "New journal" })).not.toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Clear search" }));
    expect(screen.getByRole("button", { name: "Open My Journal" })).toBeInTheDocument();
  });

  it("sorts alphabetically", () => {
    renderLibrary({ books: [{ id: "b", title: "Zebra", tone: "rose", label: "" }, { id: "a", title: "Apple", tone: "rose", label: "" }] });
    fireEvent.change(screen.getByRole("combobox", { name: "Sort journals" }), { target: { value: "alphabetical" } });
    expect(screen.getAllByRole("button", { name: /^Open / }).map(b => b.getAttribute("aria-label"))).toEqual(["Open Apple", "Open Zebra"]);
  });

  it("shows an inspiration card on an empty shelf", () => {
    const props = renderLibrary({ books: [] });
    expect(screen.getByRole("heading", { name: "Ready to write your first moment?" })).toBeInTheDocument();
    fireEvent.click(screen.getByRole("button", { name: "Create your first journal" }));
    expect(screen.getByRole("dialog", { name: "Set up your journal" })).toBeInTheDocument();
    expect(props.onCreate).not.toHaveBeenCalled();
  });

  it("starts creating with a quick cover colour", () => {
    renderLibrary();
    fireEvent.click(screen.getByRole("button", { name: "Start with Sage" }));
    expect(screen.getByRole("tab", { name: "Cover colours" })).toHaveAttribute("aria-selected", "true");
  });

  it("shows skeleton covers while loading, and a retry on error", () => {
    const { unmount } = render(<JournalLibrary books={[]} busy onCreate={vi.fn()} onDelete={vi.fn()} onExport={vi.fn()} onImport={vi.fn()} onOpen={vi.fn()} onRename={vi.fn()} onToneChange={vi.fn()} onCoverChange={vi.fn()}/>);
    expect(document.querySelectorAll(".lib-skeleton")).toHaveLength(4);
    unmount();
    const retry = vi.fn();
    renderLibrary({ books: [], loadError: "boom", onRetryLoad: retry });
    expect(screen.getByRole("alert")).toHaveTextContent("Your journals could not be loaded");
    fireEvent.click(screen.getByRole("button", { name: "Try again" }));
    expect(retry).toHaveBeenCalled();
  });

  it("shows notices even when the shelf is empty", () => {
    renderLibrary({ books: [], message: "Your encryption key is locked." });
    expect(screen.getByText("Your encryption key is locked.")).toBeInTheDocument();
  });
});
