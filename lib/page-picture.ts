import type { Photo } from "@/lib/journal-model";

/**
 * A page can be one picture from edge to edge, like a cover. The picture is an
 * ordinary photo with `fullPage: true`, so it is encrypted, uploaded, repaired and
 * backed up like every other photo, and a client that does not know the field still
 * shows it as a large photo. What was written on the page is kept, only not shown.
 */

export type PictureCaption = NonNullable<Photo["caption"]>;
export const PICTURE_CAPTIONS: { id: PictureCaption; name: string }[] = [
  { id: "none", name: "No words" },
  { id: "title", name: "Large title" },
  { id: "label", name: "Label" },
];
export const MAX_PICTURE_ZOOM = 3;

const LIGHT_INK = "#fdf8ee",
  DARK_INK = "#2a211c";

/** Pictures that come with the app (drawn for it), in `public/pictures`. */
export const READY_PICTURES = [
  { id: "bay", name: "Bay", ink: "#1f3947" },
  { id: "night", name: "Night", ink: LIGHT_INK },
  { id: "marbled", name: "Marbled", ink: DARK_INK },
] as const;
export type ReadyPicture = (typeof READY_PICTURES)[number];

export const pagePicture = (photos: Photo[] | undefined) => photos?.find((photo) => photo.fullPage);
export const loosePhotos = (photos: Photo[]) => (photos.some((photo) => photo.fullPage) ? photos.filter((photo) => !photo.fullPage) : photos);

/** Class names for the leaf: a page with a picture has no paper of its own. */
export function paperClasses(page: { photos?: Photo[]; pattern?: string }, dark: boolean) {
  const picture = pagePicture(page.photos);
  return picture
    ? `picture-page caption-${picture.caption ?? "none"} `
    : `paper-${page.pattern || "lined"} ${dark ? "paper-dark " : ""}`;
}

/** Colour of the words on the page. On a picture they follow the picture. */
export function pageInk(page: { photos?: Photo[]; textColor?: string }) {
  const picture = pagePicture(page.photos);
  if (!picture) return page.textColor || "#66564b";
  return picture.caption === "label" ? DARK_INK : picture.captionColor || LIGHT_INK;
}

/** Turns a photo back into one that lies on the page. */
export function asLoosePhoto(photo: Photo): Photo {
  const loose = { ...photo };
  for (const key of ["fullPage", "focusX", "focusY", "zoom", "caption", "captionColor"] as const) delete loose[key];
  return loose;
}

/** Makes one photo the whole page. A page has one picture; the previous one goes back to lying on the page. */
export function fillPageWith(photos: Photo[], id: number, captionColor?: string): Photo[] {
  return photos.map((photo) =>
    photo.id === id
      ? { ...photo, locked: false, fullPage: true, focusX: 50, focusY: 50, zoom: 1, caption: photo.caption ?? "none", captionColor }
      : photo.fullPage
        ? asLoosePhoto(photo)
        : photo,
  );
}

/** A picture chosen for the whole page replaces the one that was there. */
export function replacePagePicture(photos: Photo[], id: number, src: string, captionColor?: string): Photo[] {
  const caption = pagePicture(photos)?.caption;
  // x, y and size are where it lies when it is turned back into a photo, and what older apps show.
  const photo: Photo = { id, src, x: 16, y: 14, rotation: 0, framed: false, z: 0, size: 380, shape: "square", caption };
  return fillPageWith([photo, ...loosePhotos(photos)], id, captionColor);
}

const clamp = (value: number, low: number, high: number) => Math.max(low, Math.min(high, value));

/** Style of the image inside the page: it always covers the page, whatever the zoom. */
export function pictureStyle(photo: Photo) {
  const focus = `${clamp(photo.focusX ?? 50, 0, 100)}% ${clamp(photo.focusY ?? 50, 0, 100)}%`;
  return { objectPosition: focus, transformOrigin: focus, transform: `scale(${clamp(photo.zoom ?? 1, 1, MAX_PICTURE_ZOOM)})` };
}

type Size = { width: number; height: number };

/** New focus after dragging the picture by `dx`, `dy` pixels: the picture follows the finger and stops at its edges. */
export function movePicture(photo: Photo, page: Size, image: Size, dx: number, dy: number) {
  const scale = Math.max(page.width / image.width, page.height / image.height) * clamp(photo.zoom ?? 1, 1, MAX_PICTURE_ZOOM);
  const along = (focus: number, moved: number, hidden: number) => (hidden < 1 ? focus : clamp(focus - (moved / hidden) * 100, 0, 100));
  return {
    focusX: along(photo.focusX ?? 50, dx, image.width * scale - page.width),
    focusY: along(photo.focusY ?? 50, dy, image.height * scale - page.height),
  };
}

/** Dark or light words, from RGBA pixels of the part of the picture behind them. */
export function inkFor(pixels: ArrayLike<number>) {
  let sum = 0;
  for (let index = 0; index < pixels.length; index += 4)
    sum += pixels[index] * 0.299 + pixels[index + 1] * 0.587 + pixels[index + 2] * 0.114;
  return pixels.length && sum / (pixels.length / 4) > 140 ? DARK_INK : LIGHT_INK;
}

/** Reads the upper part of a picture, where the title stands. Falls back to light words. */
export async function captionInk(src: string) {
  try {
    const image = new Image();
    image.src = src;
    await image.decode();
    const canvas = document.createElement("canvas");
    canvas.width = 12;
    canvas.height = 6;
    const context = canvas.getContext("2d");
    if (!context) return LIGHT_INK;
    context.drawImage(image, 0, 0, image.naturalWidth, image.naturalHeight * 0.4, 0, 0, 12, 6);
    return inkFor(context.getImageData(0, 0, 12, 6).data);
  } catch {
    return LIGHT_INK;
  }
}
