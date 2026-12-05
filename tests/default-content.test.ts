import { describe, expect, it } from "vitest";
import { showUserText } from "@/lib/default-content";
import { displayPageName } from "@/components/journal-editor/editor-defaults";
import { translate } from "@/lib/i18n";

const t = (source: string) => `TR:${source}`;

describe("user content and translation", () => {
  it("translates built-in starter text", () => {
    expect(showUserText(t, "little joys")).toBe("TR:little joys");
    expect(showUserText(t, "Today, I want to remember…")).toBe("TR:Today, I want to remember…");
  });

  it("never passes user-written text through the translation function", () => {
    expect(showUserText(t, "Save")).toBe("Save");
    expect(showUserText(t, "Delete")).toBe("Delete");
    expect(showUserText(t, "My trip to Rome")).toBe("My trip to Rome");
    expect(displayPageName("Delete", t)).toBe("Delete");
    expect(displayPageName("Page 3", t)).toBe("TR:Page 3");
  });

  it("keeps a title that happens to be a dictionary word intact in Turkish", () => {
    expect(translate("tr", "Save")).not.toBe("");
    expect(showUserText(source => translate("tr", source), "Save")).toBe("Save");
  });
});
