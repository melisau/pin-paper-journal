"use client";
/* eslint-disable @next/next/no-img-element -- Journal images are local data URLs; Next Image cannot optimize them. */
import { memo, useRef } from "react";
import { BookImage, ImagePlus, Images, Trash2 } from "lucide-react";
import { Button } from "@/components/ui/button";
import { useLanguage } from "@/components/language-switcher";
import type { Photo } from "@/lib/journal-model";
import { turnZone } from "@/lib/page-curl";
import {
  MAX_PICTURE_ZOOM,
  movePicture,
  PICTURE_CAPTIONS,
  pictureStyle,
  READY_PICTURES,
  type ReadyPicture,
} from "@/lib/page-picture";

type PagePictureProps = {
  photo: Photo;
  /** Set while the picture can be moved with a finger, the mouse or the arrow keys. */
  onMove?: (focus: { focusX: number; focusY: number }) => void;
  onRepair?: (photo: Photo) => void;
  repairing?: boolean;
};

const ARROWS: Record<string, [number, number]> = { ArrowLeft: [1, 0], ArrowRight: [-1, 0], ArrowUp: [0, 1], ArrowDown: [0, -1] };

/** The picture that fills a page. It lies under everything else on the page. */
export const PagePicture = memo(function PagePicture({ photo, onMove, onRepair, repairing }: PagePictureProps) {
  const { t } = useLanguage();
  const imageRef = useRef<HTMLImageElement>(null),
    drag = useRef<{ x: number; y: number; focus: { focusX: number; focusY: number } | null } | null>(null);

  const moved = (box: HTMLElement, dx: number, dy: number) => {
    const image = imageRef.current;
    if (!image?.naturalWidth) return null;
    return movePicture(
      photo,
      { width: box.clientWidth, height: box.clientHeight },
      { width: image.naturalWidth, height: image.naturalHeight },
      dx,
      dy,
    );
  };
  const press = (event: React.PointerEvent<HTMLElement>) => {
    const bounds = event.currentTarget.getBoundingClientRect(),
      zone = turnZone(bounds.width);
    // The outer edges turn the page, also while the picture can be moved.
    if (event.button !== 0 || event.clientX - bounds.left <= zone || bounds.right - event.clientX <= zone) return;
    drag.current = { x: event.clientX, y: event.clientY, focus: null };
    event.currentTarget.setPointerCapture(event.pointerId);
  };
  const pull = (event: React.PointerEvent<HTMLElement>) => {
    const start = drag.current;
    if (!start) return;
    const focus = moved(event.currentTarget, event.clientX - start.x, event.clientY - start.y);
    if (!focus || !imageRef.current) return;
    start.focus = focus;
    // Straight to the image: the page is not drawn again for every move.
    Object.assign(imageRef.current.style, pictureStyle({ ...photo, ...focus }));
  };
  const drop = () => {
    const focus = drag.current?.focus;
    drag.current = null;
    if (focus) onMove?.(focus);
  };
  const nudge = (event: React.KeyboardEvent<HTMLElement>) => {
    const step = ARROWS[event.key];
    if (!step) return;
    event.preventDefault();
    const focus = moved(event.currentTarget, step[0] * 12, step[1] * 12);
    if (focus) onMove?.(focus);
  };

  if (!photo.src)
    return (
      <div className="page-picture picture-missing" role="alert">
        <Images />
        <small>{photo.loadError ? t("Photo unavailable") : t("Opening photo…")}</small>
        {onRepair && photo.assetId && (
          <button type="button" onClick={() => onRepair(photo)} disabled={repairing}>
            {repairing ? t("Retrying…") : t("Retry")}
          </button>
        )}
      </div>
    );
  return (
    <div
      className={"page-picture" + (onMove ? " movable" : "")}
      role={onMove && "group"}
      tabIndex={onMove && 0}
      aria-label={onMove && t("Page picture. Move it with the arrow keys.")}
      onKeyDown={onMove && nudge}
      onPointerDown={onMove && press}
      onPointerMove={onMove && pull}
      onPointerUp={onMove && drop}
      onPointerCancel={onMove && drop}
    >
      <img
        ref={imageRef}
        src={photo.src}
        alt={t("Page picture")}
        draggable={false}
        style={pictureStyle(photo)}
        onError={(event) => {
          if (!onRepair || event.currentTarget.dataset.repairing) return;
          event.currentTarget.dataset.repairing = "true";
          onRepair(photo);
        }}
      />
    </div>
  );
});

/** Photo drawer: fill the page with a picture, and shape it. */
export const PagePictureTools = memo(function PagePictureTools({
  picture,
  selectedPhoto,
  pageName,
  pageDate,
  onPageName,
  onPageDate,
  onReady,
  onFile,
  onFill,
  onEdit,
  onLoosen,
  onRemove,
}: {
  picture: Photo | undefined;
  selectedPhoto: Photo | undefined;
  pageName: string;
  pageDate: string;
  onPageName: (value: string) => void;
  onPageDate: (value: string) => void;
  onReady: (picture: ReadyPicture) => void;
  onFile: (file: File) => void;
  onFill: (photo: Photo) => void;
  onEdit: (changes: Partial<Photo>) => void;
  onLoosen: () => void;
  onRemove: () => void;
}) {
  const { t } = useLanguage();
  return (
    <section className="picture-tools">
      <h2 className="subhead">
        <BookImage size={16} /> {t("Full-page picture")}
      </h2>
      <p>
        {t(
          picture
            ? "Drag the picture to move it. Your writing is kept and returns when you remove it."
            : "One picture from edge to edge, like a cover.",
        )}
      </p>
      <div className="collage-picker">
        {READY_PICTURES.map((item) => (
          <button key={item.id} type="button" onClick={() => onReady(item)}>
            <img src={`/pictures/${item.id}-small.webp`} alt="" width="56" height="80" loading="lazy" />
            {t(item.name)}
          </button>
        ))}
      </div>
      <label className="upload">
        <input
          type="file"
          accept="image/*"
          onChange={(event) => {
            const file = event.target.files?.[0];
            event.target.value = "";
            if (file) onFile(file);
          }}
        />
        <ImagePlus size={18} /> {t("Fill the page with my picture")}
      </label>
      {selectedPhoto && (
        <Button variant="outline" size="sm" onClick={() => onFill(selectedPhoto)}>
          <BookImage /> {t("Fill the page with this photo")}
        </Button>
      )}
      {picture && (
        <>
          <div className="collage-picker" role="group" aria-label={t("Words on the picture")}>
            {PICTURE_CAPTIONS.map((item) => (
              <button
                key={item.id}
                type="button"
                aria-pressed={(picture.caption ?? "none") === item.id}
                onClick={() => onEdit({ caption: item.id })}
              >
                {t(item.name)}
              </button>
            ))}
          </div>
          <label className="size-control">
            {t("Zoom")}{" "}
            <input
              type="range"
              min="1"
              max={MAX_PICTURE_ZOOM}
              step="0.05"
              value={picture.zoom ?? 1}
              onChange={(event) => onEdit({ zoom: +event.target.value })}
            />
          </label>
          <label className="size-control">
            {t("Page name")} <input value={pageName} onChange={(event) => onPageName(event.target.value)} />
          </label>
          <label className="size-control">
            {t("Date")} <input type="date" value={pageDate} onChange={(event) => onPageDate(event.target.value)} />
          </label>
          <Button variant="outline" size="sm" onClick={onLoosen}>
            <Images /> {t("Turn back into a photo")}
          </Button>
          <Button variant="outline" size="sm" onClick={onRemove}>
            <Trash2 /> {t("Remove picture")}
          </Button>
        </>
      )}
    </section>
  );
});
