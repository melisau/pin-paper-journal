"use client";
/* eslint-disable @next/next/no-img-element -- Journal images are local data URLs; Next Image cannot optimize them. */
import { showUserText } from "@/lib/default-content";
import { memo, type Dispatch, type SetStateAction } from "react";
import { Images, LockKeyhole } from "lucide-react";
import { useLanguage } from "@/components/language-switcher";
import type { FreeText, Joy, Photo, Sticker } from "@/lib/journal-model";
import { photoSizePercent } from "@/lib/journal-layout";
import type { BeginDrag } from "@/components/journal-editor/use-object-drag";

const LockMarker = () => (
  <span className="object-lock-marker" aria-hidden="true">
    <LockKeyhole />
  </span>
);

type PhotoLayerProps = {
  photos: Photo[];
  selected: number | null;
  readingMode: boolean;
  repairingPhotos: Set<number>;
  onSelect: (id: number) => void;
  beginDrag: BeginDrag;
  onRepair: (photo: Photo) => void;
};

export const PhotoLayer = memo(function PhotoLayer({
  photos,
  selected,
  readingMode,
  repairingPhotos,
  onSelect,
  beginDrag,
  onRepair,
}: PhotoLayerProps) {
  const { t } = useLanguage();
  return photos.map((p) => (
    <div
      key={p.id}
      role="group"
      tabIndex={readingMode || p.locked ? -1 : 0}
      aria-label={t(p.locked ? "Locked journal photo" : "Journal photo")}
      className={
        "placed-photo shape-" +
        (p.shape || "square") +
        " " +
        (p.framed ? "framed " : "") +
        (selected === p.id ? "selected" : "") +
        (p.locked ? " locked" : "")
      }
      style={{
        left: p.x + "%",
        top: p.y + "%",
        width: photoSizePercent(p.size) + "%",
        transform: `rotate(${p.rotation}deg)`,
        zIndex: 10 + p.z,
      }}
      onClick={() => {
        if (!readingMode && !p.locked) onSelect(p.id);
      }}
      onKeyDown={(e) => {
        if (!readingMode && !p.locked && (e.key === "Enter" || e.key === " ")) {
          e.preventDefault();
          onSelect(p.id);
        }
      }}
      onPointerDown={(e) => {
        if (!readingMode && !p.locked) {
          onSelect(p.id);
          beginDrag(e, "photo", p.id);
        }
      }}
    >
      {p.src ? (
        <img
          src={p.src}
          alt={t("Journal memory")}
          onError={(e) => {
            if (e.currentTarget.dataset.repairing) return;
            e.currentTarget.dataset.repairing = "true";
            onRepair(p);
          }}
        />
      ) : (
        <div className="photo-error-card" role="alert">
          <Images />
          <small>{p.loadError ? t("Photo unavailable") : t("Opening photo…")}</small>
          {p.assetId && (
            <button
              type="button"
              onPointerDown={(e) => e.stopPropagation()}
              onClick={(e) => {
                e.stopPropagation();
                onRepair(p);
              }}
              disabled={repairingPhotos.has(p.id)}
            >
              {repairingPhotos.has(p.id) ? t("Retrying…") : t("Retry")}
            </button>
          )}
        </div>
      )}
      {p.locked && <LockMarker />}
    </div>
  ));
});

type StickerLayerProps = {
  stickers: Sticker[];
  selected: number | null;
  readingMode: boolean;
  /** `fromPointer` selects without clearing other selections, as a press does. */
  onSelect: (id: number, fromPointer: boolean) => void;
  beginDrag: BeginDrag;
};

export const StickerLayer = memo(function StickerLayer({
  stickers,
  selected,
  readingMode,
  onSelect,
  beginDrag,
}: StickerLayerProps) {
  const { t } = useLanguage();
  return stickers.map((s) => (
    <button
      key={s.id}
      disabled={readingMode || Boolean(s.locked)}
      aria-label={s.kind === "tape" ? `${t(s.value)} ${t("washi tape")}` : `${t(s.value)} ${t("sticker")}`}
      className={`placed-sticker kind-${s.kind || "sticker"} tape-${s.value} category-${(s.category || "").toLowerCase()} ${selected === s.id ? "selected" : ""} ${s.locked ? "locked" : ""}`}
      style={{
        left: s.x + "%",
        top: s.y + "%",
        width: (s.size || 52) + "px",
        fontSize: (s.kind === "tape" ? 0 : s.size || 52) + "px",
        zIndex: 40 + (s.z || 0),
        opacity: s.opacity ?? (s.kind === "tape" ? 0.82 : 1),
        transform: `rotate(${s.rotation}deg)`,
      }}
      onClick={() => {
        if (!readingMode && !s.locked) onSelect(s.id, false);
      }}
      onPointerDown={(e) => {
        if (!readingMode && !s.locked) {
          onSelect(s.id, true);
          beginDrag(e, "sticker", s.id);
        }
      }}
    >
      {t(s.value)}
      {s.locked && <LockMarker />}
    </button>
  ));
});

type FreeTextLayerProps = {
  texts: FreeText[];
  selected: number | null;
  readingMode: boolean;
  setTexts: Dispatch<SetStateAction<FreeText[]>>;
  onSelect: (id: number, fromPointer: boolean) => void;
  beginDrag: BeginDrag;
};

export const FreeTextLayer = memo(function FreeTextLayer({
  texts,
  selected,
  readingMode,
  setTexts,
  onSelect,
  beginDrag,
}: FreeTextLayerProps) {
  const { t } = useLanguage();
  return texts.map((text) => (
    <textarea
      key={text.id}
      aria-label={t("Free text box")}
      className={`free-text ${selected === text.id ? "selected" : ""} ${text.locked ? "locked" : ""}`}
      value={showUserText(t, text.text)}
      readOnly={readingMode}
      tabIndex={readingMode ? -1 : 0}
      onChange={(e) =>
        setTexts((items) => items.map((item) => (item.id === text.id ? { ...item, text: e.target.value } : item)))
      }
      onClick={() => {
        if (!readingMode && !text.locked) onSelect(text.id, false);
      }}
      onPointerDown={(e) => {
        if (readingMode || text.locked || e.currentTarget === document.activeElement) return;
        onSelect(text.id, true);
        beginDrag(e, "text", text.id);
      }}
      style={{
        left: text.x + "%",
        top: text.y + "%",
        fontSize: text.size + "px",
        zIndex: 45 + text.z,
        transform: `rotate(${text.rotation}deg)`,
      }}
    />
  ));
});

type JoyCardProps = {
  joys: Joy[];
  locked: boolean;
  position: { x: number; y: number };
  title: string;
  color: string;
  textColor: string;
  readingMode: boolean;
  setJoys: Dispatch<SetStateAction<Joy[]>>;
  onHide: () => void;
  beginDrag: BeginDrag;
};

/** The movable "little joys" list card on the open page. */
export const JoyCard = memo(function JoyCard({
  joys,
  locked,
  position,
  title,
  color,
  textColor,
  readingMode,
  setJoys,
  onHide,
  beginDrag,
}: JoyCardProps) {
  const { t } = useLanguage();
  return (
    <div
      className={"tiny-list" + (locked ? " locked" : "")}
      style={{ left: position.x + "%", top: position.y + "%", backgroundColor: color, color: textColor }}
    >
      {locked && <LockMarker />}
      <button className="remove-joys" onClick={onHide} title={t("Remove list card")}>
        ×
      </button>
      <b
        className="joy-drag-handle"
        style={{ color: textColor }}
        title={t(locked ? "List card is locked" : "Drag list card")}
        onPointerDown={(e) => {
          if (!readingMode) beginDrag(e, "joy", 0);
        }}
      >
        {showUserText(t, title || "notes")}
      </b>
      {joys.map((j) => (
        <div className="joy-row" key={j.id}>
          <input
            value={showUserText(t, j.text)}
            title={showUserText(t, j.text)}
            style={{ color: textColor }}
            className={j.done ? "done" : ""}
            readOnly={readingMode}
            tabIndex={readingMode ? -1 : 0}
            aria-label={`${t(j.done ? "Remove strikethrough from" : "Strikethrough")} ${j.text}`}
            onClick={() => {
              if (!readingMode) setJoys((a) => a.map((x) => (x.id === j.id ? { ...x, done: !x.done } : x)));
            }}
            onChange={(e) => setJoys((a) => a.map((x) => (x.id === j.id ? { ...x, text: e.target.value } : x)))}
          />
          <button
            className="remove-joy"
            aria-label={`${t("Delete")} ${showUserText(t, j.text)}`}
            onClick={() => setJoys((a) => a.filter((x) => x.id !== j.id))}
          >
            ×
          </button>
        </div>
      ))}
      <button
        className="add-joy"
        style={{ color: textColor }}
        onClick={() => setJoys((a) => [...a, { id: Date.now(), text: "new item", done: false }])}
      >
        + {t("add item")}
      </button>
    </div>
  );
});
