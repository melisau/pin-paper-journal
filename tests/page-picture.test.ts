import { describe, expect, it } from "vitest";
import type { Photo } from "@/lib/journal-model";
import {
  asLoosePhoto,
  fillPageWith,
  inkFor,
  loosePhotos,
  movePicture,
  pageInk,
  pagePicture,
  paperClasses,
  pictureStyle,
  replacePagePicture,
} from "@/lib/page-picture";

const photo = (id: number, changes: Partial<Photo> = {}): Photo => ({
  id, src: "data:image/webp;base64,a", x: 20, y: 22, rotation: -4, framed: true, z: id, size: 180, shape: "square", ...changes,
});

describe("a page that is one picture", () => {
  it("keeps at most one page picture and gives the previous one back as a photo", () => {
    const first = fillPageWith([photo(1), photo(2)], 1, "#111111");
    expect(pagePicture(first)).toMatchObject({ id: 1, fullPage: true, focusX: 50, focusY: 50, zoom: 1, caption: "none", captionColor: "#111111" });
    const second = fillPageWith(first, 2);
    expect(second.filter((item) => item.fullPage).map((item) => item.id)).toEqual([2]);
    expect(second[0]).toEqual({ ...photo(1), locked: false });
  });

  it("replaces the picture but keeps the loose photos and the chosen words", () => {
    const before = [photo(1, { fullPage: true, caption: "label" }), photo(2)];
    const after = replacePagePicture(before, 3, "data:image/webp;base64,b", "#222222");
    expect(after.map((item) => item.id)).toEqual([3, 2]);
    expect(pagePicture(after)).toMatchObject({ caption: "label", zoom: 1 });
    expect(loosePhotos(after)).toEqual([photo(2)]);
  });

  it("leaves no picture settings on a photo that lies on the page again", () => {
    expect(asLoosePhoto(fillPageWith([photo(1)], 1, "#111111")[0])).toEqual({ ...photo(1), locked: false });
  });

  it("does not make a new list when there is no picture, so the photo layer does not redraw", () => {
    const photos = [photo(1)];
    expect(loosePhotos(photos)).toBe(photos);
  });

  it("shows the paper of the page only without a picture", () => {
    expect(paperClasses({ photos: [], pattern: "dots" }, false)).toBe("paper-dots ");
    expect(paperClasses({ pattern: "lined" }, true)).toBe("paper-lined paper-dark ");
    expect(paperClasses({ photos: [photo(1, { fullPage: true, caption: "title" })], pattern: "retro" }, true)).toBe("picture-page caption-title ");
  });

  it("follows the finger and stops at the edges of the picture", () => {
    const page = { width: 400, height: 571 },
      wide = { width: 1600, height: 800 };
    const right = movePicture(photo(1), page, wide, 100, 40);
    // 1600 × 800 covers the page at 1142 × 571: 742 px are hidden sideways, none up and down.
    expect(right.focusX).toBeCloseTo(50 - (100 / 742) * 100, 1);
    expect(right.focusY).toBe(50);
    expect(movePicture(photo(1), page, wide, 4000, 0).focusX).toBe(0);
    expect(movePicture(photo(1), page, wide, -4000, 0).focusX).toBe(100);
    // Enlarged, it can also move up and down.
    expect(movePicture(photo(1, { zoom: 2 }), page, wide, 0, 57.1).focusY).toBeCloseTo(40, 1);
  });

  it("never lets a stored zoom or focus uncover the page", () => {
    expect(pictureStyle(photo(1, { zoom: 0.2, focusX: -40, focusY: 900 }))).toEqual({
      objectPosition: "0% 100%",
      transformOrigin: "0% 100%",
      transform: "scale(1)",
    });
  });

  it("picks words that can be read on the picture", () => {
    expect(inkFor([255, 255, 255, 255, 240, 240, 230, 255])).toBe("#2a211c");
    expect(inkFor([10, 20, 60, 255])).toBe("#fdf8ee");
    expect(pageInk({ textColor: "#123456" })).toBe("#123456");
    expect(pageInk({ photos: [photo(1, { fullPage: true, captionColor: "#fefefe" })], textColor: "#123456" })).toBe("#fefefe");
    expect(pageInk({ photos: [photo(1, { fullPage: true, caption: "label", captionColor: "#fefefe" })] })).toBe("#2a211c");
  });
});
