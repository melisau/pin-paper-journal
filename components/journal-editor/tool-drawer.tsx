"use client";
import { showUserText } from "@/lib/default-content";
import { memo, type Dispatch, type SetStateAction } from "react";
import {
  Brush,
  Frame,
  ImagePlus,
  LayoutGrid,
  Layers,
  LockKeyhole,
  LockKeyholeOpen,
  Palette,
  Sparkles,
  Trash2,
  Type,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { useLanguage } from "@/components/language-switcher";
import { StickerCatalog, type CatalogSticker } from "@/components/sticker-catalog";
import type { FreeText, JournalTemplate, Photo, Sticker } from "@/lib/journal-model";
import {
  DEFAULT_TEMPLATE_LAYOUT,
  paperModes,
  penPalette,
  themes,
  type EditorTheme,
  type PenType,
} from "@/components/journal-editor/editor-defaults";
import type { PageSetters } from "@/components/journal-editor/use-page-state";
import { CORK_PAPER, VISION_TEMPLATE_LAYOUT, type CollageLayout } from "@/lib/vision-board";

const updateById = <T extends { id: number }>(items: T[], id: number, changes: Partial<T> | ((item: T) => Partial<T>)) =>
  items.map((item) => (item.id === id ? { ...item, ...(typeof changes === "function" ? changes(item) : changes) } : item));

export const StickerTools = memo(function StickerTools({
  activeSticker,
  setPlaced,
  onAdd,
  onDeselect,
}: {
  activeSticker: Sticker | undefined;
  setPlaced: PageSetters["setPlaced"];
  onAdd: (item: CatalogSticker) => void;
  onDeselect: () => void;
}) {
  const { t } = useLanguage();
  return (
    <section className="tool-stickers">
      <h2>
        <Sparkles size={16} /> {t("Sticker library")}
      </h2>
      <p>{t("Drag onto the page, or tap to add.")}</p>
      <StickerCatalog onAdd={onAdd} />
      {activeSticker && (
        <div className="object-tools">
          <strong>{t("Edit selected")}</strong>
          <label>
            {t("Size")}{" "}
            <input
              type="range"
              min="24"
              max="260"
              value={activeSticker.size || 52}
              onChange={(e) => setPlaced((items) => updateById(items, activeSticker.id, { size: +e.target.value }))}
            />
          </label>
          <label>
            {t("Rotate")}{" "}
            <input
              type="range"
              min="-180"
              max="180"
              value={activeSticker.rotation}
              onChange={(e) =>
                setPlaced((items) => updateById(items, activeSticker.id, { rotation: +e.target.value }))
              }
            />
          </label>
          {activeSticker.kind === "tape" && (
            <label>
              {t("Opacity")}{" "}
              <span className="range-with-value">
                <input
                  type="range"
                  min="10"
                  max="100"
                  value={Math.round((activeSticker.opacity ?? 0.82) * 100)}
                  onChange={(e) =>
                    setPlaced((items) => updateById(items, activeSticker.id, { opacity: +e.target.value / 100 }))
                  }
                />
                <b>{Math.round((activeSticker.opacity ?? 0.82) * 100)}%</b>
              </span>
            </label>
          )}
          <div>
            <Button
              size="sm"
              variant="outline"
              onClick={() =>
                setPlaced((items) =>
                  updateById(items, activeSticker.id, { z: Math.max(...items.map((entry) => entry.z || 0)) + 1 }),
                )
              }
            >
              {t("Bring front")}
            </Button>
            <Button
              size="sm"
              variant="outline"
              onClick={() =>
                setPlaced((items) =>
                  updateById(items, activeSticker.id, { z: Math.min(...items.map((entry) => entry.z || 0)) - 1 }),
                )
              }
            >
              {t("Send back")}
            </Button>
            <Button
              size="sm"
              variant="ghost"
              onClick={() => {
                setPlaced((items) => items.filter((item) => item.id !== activeSticker.id));
                onDeselect();
              }}
            >
              <Trash2 /> {t("Delete")}
            </Button>
          </div>
        </div>
      )}
    </section>
  );
});

const TEMPLATE_CHOICES: [JournalTemplate, string][] = [
  ["free", "Free writing"],
  ["habit", "Habit tracker"],
  ["mood", "Mood tracker"],
  ["weekly", "Weekly planner"],
  ["todo", "To-do checklist"],
  ["vision", "Vision board"],
];

const COLLAGE_CHOICES: [CollageLayout, string][] = [
  ["grid", "Tidy grid"],
  ["scatter", "Scattered"],
  ["focus", "One big dream"],
];

export const PaperTools = memo(function PaperTools({
  template,
  templateLayout,
  templateBorderColor,
  templateBackground,
  templateLocked,
  theme,
  paperScope,
  paperColor,
  pattern,
  setters,
  onTemplateChange,
  photoCount,
  onArrangePhotos,
  onAddAffirmation,
  onAddPhotos,
  onThemeChange,
  onPaperScopeChange,
  onPaperColor,
  onPaperPattern,
  hideBorders,
  onHideBorders,
}: {
  template: JournalTemplate;
  templateLayout: { x: number; y: number; width: number; height: number };
  templateBorderColor: string;
  templateBackground: boolean;
  templateLocked: boolean;
  theme: EditorTheme;
  paperScope: "page" | "journal";
  paperColor: string;
  pattern: string;
  setters: Pick<PageSetters, "setTemplateLayout" | "setTemplateBorderColor" | "setTemplateBackground" | "setTemplateLocked">;
  onTemplateChange: (template: JournalTemplate) => void;
  photoCount: number;
  onArrangePhotos: (layout: CollageLayout) => void;
  onAddAffirmation: () => void;
  onAddPhotos: (files: FileList | null) => void;
  onThemeChange: (theme: EditorTheme) => void;
  onPaperScopeChange: (scope: "page" | "journal") => void;
  onPaperColor: (color: string) => void;
  onPaperPattern: (pattern: string) => void;
  hideBorders: boolean;
  onHideBorders: (hide: boolean) => void;
}) {
  const { t } = useLanguage();
  const { setTemplateLayout, setTemplateBorderColor, setTemplateBackground, setTemplateLocked } = setters;
  return (
    <section className="tool-paper">
      <h2>
        <Palette size={16} /> {t("Page design")}
      </h2>
      <div className="template-picker">
        {TEMPLATE_CHOICES.map(([id, label]) => (
          <button key={id} className={template === id ? "active" : ""} onClick={() => onTemplateChange(id)}>
            {t(label)}
          </button>
        ))}
      </div>
      {template === "vision" && (
        <div className="object-tools vision-tools">
          <strong>
            <LayoutGrid size={16} /> {t("Vision board")}
          </strong>
          <p>
            {t(
              photoCount
                ? "Pick a collage layout for your photos. Locked photos stay where they are."
                : "Add photos of what you want, then pick a collage layout.",
            )}
          </p>
          <label className="upload">
            <input multiple type="file" accept="image/*" onChange={(e) => onAddPhotos(e.target.files)} />
            <ImagePlus size={18} /> {t("Add pictures")}
          </label>
          <div className="collage-picker" role="group" aria-label={t("Collage layout")}>
            {COLLAGE_CHOICES.map(([id, label]) => (
              <button key={id} type="button" disabled={!photoCount} onClick={() => onArrangePhotos(id)}>
                <span className={"collage-icon collage-" + id} aria-hidden="true">
                  <i />
                  <i />
                  <i />
                  <i />
                </span>
                {t(label)}
              </button>
            ))}
          </div>
          <div className="vision-actions">
            <Button size="sm" variant="outline" onClick={onAddAffirmation}>
              <Type /> {t("Add affirmation")}
            </Button>
            {pattern !== CORK_PAPER.pattern && (
              <Button size="sm" variant="ghost" onClick={() => onPaperPattern(CORK_PAPER.pattern)}>
                {t("Use cork board paper")}
              </Button>
            )}
          </div>
        </div>
      )}
      {template !== "free" && (
        <div className="object-tools template-controls">
          <strong>{t("Template style")}</strong>
          <label>
            {t("Width")}{" "}
            <span className="range-with-value">
              <input
                type="range"
                min="40"
                max="92"
                value={templateLayout.width}
                onChange={(e) => setTemplateLayout((layout) => ({ ...layout, width: +e.target.value }))}
              />
              <b>{templateLayout.width}%</b>
            </span>
          </label>
          <label>
            {t("Height")}{" "}
            <span className="range-with-value">
              <input
                type="range"
                min="25"
                max="65"
                value={templateLayout.height}
                onChange={(e) => setTemplateLayout((layout) => ({ ...layout, height: +e.target.value }))}
              />
              <b>{templateLayout.height}%</b>
            </span>
          </label>
          <label>
            {t("Border colour")}{" "}
            <input
              type="color"
              value={templateBorderColor}
              onChange={(e) => setTemplateBorderColor(e.target.value)}
              aria-label={t("Template border colour")}
            />
          </label>
          <Button size="sm" variant="outline" aria-pressed={templateLocked} onClick={() => setTemplateLocked((value) => !value)}>
            {templateLocked ? <LockKeyholeOpen size={16} /> : <LockKeyhole size={16} />} {t(templateLocked ? "Unlock template" : "Lock template")}
          </Button>
          <Button size="sm" variant="outline" onClick={() => setTemplateBackground((value) => !value)}>
            {t(templateBackground ? "Remove background" : "Show background")}
          </Button>
          <Button
            size="sm"
            variant="ghost"
            onClick={() => setTemplateLayout(template === "vision" ? VISION_TEMPLATE_LAYOUT : DEFAULT_TEMPLATE_LAYOUT)}
          >
            {t("Reset position & size")}
          </Button>
        </div>
      )}
      <h2 className="subhead">{t("Colour mood")}</h2>
      <div className="swatches">
        {themes.map((item) => (
          <button
            key={item.name}
            onClick={() => onThemeChange(item)}
            className={theme.name === item.name ? "active" : ""}
            style={{ background: item.color }}
            aria-label={item.name}
          />
        ))}
      </div>
      <h2 className="subhead">{t("Paper surface")}</h2>
      <div className="paper-scope" role="group" aria-label={t("Apply paper colour to")}>
        <button className={paperScope === "page" ? "active" : ""} onClick={() => onPaperScopeChange("page")}>
          {t("This page")}
        </button>
        <button className={paperScope === "journal" ? "active" : ""} onClick={() => onPaperScopeChange("journal")}>
          {t("All pages")}
        </button>
      </div>
      <div className="paper-modes">
        {paperModes.map((mode) => (
          <button
            key={mode.name}
            className={paperColor === mode.color ? "active" : ""}
            style={{ background: mode.color }}
            onClick={() => onPaperColor(mode.color)}
            aria-label={`${t(mode.name)} ${t("paper")}`}
          />
        ))}
        <label className="custom-paper" title={t("Custom paper colour")}>
          <Brush />
          <input
            type="color"
            value={paperColor}
            onChange={(e) => onPaperColor(e.target.value)}
            aria-label={t("Custom paper colour")}
          />
        </label>
      </div>
      <div className="compact-controls">
        <select value={pattern} onChange={(e) => onPaperPattern(e.target.value)}>
          <option value="lined">{t("Lined")}</option>
          <option value="dots">{t("Dotted")}</option>
          <option value="grid">{t("Grid")}</option>
          <option value="plain">{t("Plain")}</option>
          <option value="retro">{t("Aged parchment")}</option>
          <option value={CORK_PAPER.pattern}>{t("Cork board")}</option>
        </select>
        <label className="check-row">
          <input type="checkbox" checked={hideBorders} onChange={(e) => onHideBorders(e.target.checked)} />{" "}
          {t("Hide page borders")}
        </label>
      </div>
    </section>
  );
});

export const WriteTools = memo(function WriteTools({
  font,
  fontSize,
  textColor,
  joysVisible,
  joyTitle,
  joyColor,
  joyTextColor,
  joyLocked,
  setters,
}: {
  font: string;
  fontSize: number;
  textColor: string;
  joysVisible: boolean;
  joyTitle: string;
  joyColor: string;
  joyTextColor: string;
  joyLocked: boolean;
  setters: Pick<
    PageSetters,
    | "setFont"
    | "setFontSize"
    | "setTextColor"
    | "setJoyTitle"
    | "setJoyColor"
    | "setJoyTextColor"
    | "setJoyLocked"
    | "setJoysVisible"
  >;
}) {
  const { t } = useLanguage();
  const { setFont, setFontSize, setTextColor, setJoyTitle, setJoyColor, setJoyTextColor, setJoyLocked, setJoysVisible } =
    setters;
  return (
    <section className="tool-write">
      <h2>𝑨 {t("Writing style")}</h2>
      <div className="compact-controls">
        <select value={font} onChange={(e) => setFont(e.target.value)}>
          <option value="hand">{t("Handwritten")}</option>
          <option value="ink">{t("Artistic ink")}</option>
          <option value="serif">{t("Classic serif")}</option>
          <option value="sans">{t("Clean sans")}</option>
          <option value="mono">{t("Typewriter")}</option>
        </select>
        <label>
          {t("Size")}{" "}
          <input type="range" min="12" max="34" value={fontSize} onChange={(e) => setFontSize(+e.target.value)} />
          <b>{fontSize}</b>
        </label>
        <label>
          {t("Text colour")}{" "}
          <input
            type="color"
            value={textColor}
            onChange={(e) => setTextColor(e.target.value)}
            aria-label={t("Page text colour")}
          />
        </label>
        {joysVisible ? (
          <div className="card-style-controls">
            <strong>{t("List card")}</strong>
            <label>
              {t("Heading")}{" "}
              <input value={showUserText(t, joyTitle)} maxLength={32} onChange={(e) => setJoyTitle(e.target.value)} />
            </label>
            <label>
              {t("Card colour")} <input type="color" value={joyColor} onChange={(e) => setJoyColor(e.target.value)} />
            </label>
            <label>
              {t("Text colour")}{" "}
              <input type="color" value={joyTextColor} onChange={(e) => setJoyTextColor(e.target.value)} />
            </label>
            <button
              type="button"
              className="lock-selected-action"
              onClick={() => setJoyLocked((value) => !value)}
              aria-label={t(joyLocked ? "Unlock list card" : "Lock list card")}
            >
              {joyLocked ? <LockKeyholeOpen size={16} /> : <LockKeyhole size={16} />}{" "}
              {t(joyLocked ? "Unlock list card" : "Lock list card")}{" "}
              <span>{t(joyLocked ? "Allow moving again" : "Keep the card in place while writing")}</span>
            </button>
          </div>
        ) : (
          <Button variant="outline" size="sm" onClick={() => setJoysVisible(true)}>
            ＋ {t("Add list card")}
          </Button>
        )}
      </div>
    </section>
  );
});

export const PhotoTools = memo(function PhotoTools({
  assetProgress,
  brokenPhotoCount,
  showRetryUploads,
  active,
  onUpload,
  onRepairAll,
  onRetryUploads,
  onEdit,
  onBringFront,
  onDelete,
}: {
  assetProgress: { completed: number; total: number } | null;
  brokenPhotoCount: number;
  showRetryUploads: boolean;
  active: Photo | undefined;
  onUpload: (files: FileList | null) => void;
  onRepairAll: () => void;
  onRetryUploads: () => void;
  onEdit: (fn: (photo: Photo) => Photo) => void;
  onBringFront: () => void;
  onDelete: (photo: Photo) => void;
}) {
  const { t } = useLanguage();
  return (
    <section className="tool-photos">
      <h2>
        <ImagePlus size={16} /> {t("Photos")}
      </h2>
      <p>
        {assetProgress
          ? t("Processing {completed}/{total}…", { completed: assetProgress.completed, total: assetProgress.total })
          : t("Add several, then arrange them freely.")}
      </p>
      <label className="upload">
        <input multiple type="file" accept="image/*" onChange={(e) => onUpload(e.target.files)} />
        <ImagePlus size={18} /> {t("Add pictures")}
      </label>
      {brokenPhotoCount > 0 && (
        <Button variant="outline" size="sm" onClick={onRepairAll} disabled={Boolean(assetProgress)}>
          {t("Repair {count} broken {kind}", {
            count: brokenPhotoCount,
            kind: t(brokenPhotoCount === 1 ? "photo" : "photos"),
          })}
        </Button>
      )}
      {showRetryUploads && (
        <Button variant="outline" size="sm" onClick={onRetryUploads}>
          {t("Retry pending uploads")}
        </Button>
      )}
      {active && (
        <div className="photo-tools">
          <label className="size-control">
            {t("Size")}{" "}
            <input
              type="range"
              min="80"
              max="420"
              value={active.size || 180}
              onChange={(e) => onEdit((p) => ({ ...p, size: +e.target.value }))}
            />
          </label>
          <label className="size-control rotate-control">
            {t("Rotate")}{" "}
            <input
              type="range"
              min="-180"
              max="180"
              value={active.rotation}
              onChange={(e) => onEdit((p) => ({ ...p, rotation: +e.target.value }))}
            />
            <input
              className="rotation-number"
              type="number"
              min="-180"
              max="180"
              value={active.rotation}
              onChange={(e) =>
                onEdit((p) => ({ ...p, rotation: Math.max(-180, Math.min(180, +e.target.value || 0)) }))
              }
              aria-label={t("Photo rotation degrees")}
            />
            <b>°</b>
          </label>
          <label className="shape-control">
            {t("Shape")}{" "}
            <select
              value={active.shape || "square"}
              onChange={(e) => onEdit((p) => ({ ...p, shape: e.target.value as Photo["shape"] }))}
            >
              <option value="square">{t("Square")}</option>
              <option value="round">{t("Circle")}</option>
              <option value="soft">{t("Soft corners")}</option>
              <option value="wavy">{t("Wavy")}</option>
            </select>
          </label>
          <Button variant="outline" size="sm" onClick={() => onEdit((p) => ({ ...p, framed: !p.framed }))}>
            <Frame /> {t(active.framed ? "Remove frame" : "Add frame")}
          </Button>
          <Button variant="outline" size="sm" onClick={onBringFront}>
            <Layers /> {t("Bring front")}
          </Button>
          <Button variant="outline" size="sm" onClick={() => onDelete(active)}>
            <Trash2 /> {t("Delete")}
          </Button>
        </div>
      )}
    </section>
  );
});

function LockSelectedButton({ label, onClick }: { label: string; onClick: () => void }) {
  const { t } = useLanguage();
  return (
    <button type="button" className="lock-selected-action" onClick={onClick}>
      <LockKeyhole size={16} /> {t(label)} <span>{t("Keep it in place while writing")}</span>
    </button>
  );
}

function LockedList<T extends { id: number }>({
  heading,
  items,
  unlockLabel,
  name,
  nameClassName,
  onUnlock,
}: {
  heading: string;
  items: T[];
  unlockLabel: string;
  name: (item: T, index: number) => string;
  nameClassName?: string;
  onUnlock: (id: number) => void;
}) {
  const { t } = useLanguage();
  return (
    <div className="locked-decoration-list">
      <strong>
        <LockKeyhole size={14} /> {t(heading)}
      </strong>
      {items.map((item, index) => (
        <button
          type="button"
          key={item.id}
          onClick={() => onUnlock(item.id)}
          aria-label={`${t(unlockLabel)} ${index + 1}`}
        >
          <span className={nameClassName}>{name(item, index)}</span>
          <span>
            <LockKeyholeOpen size={14} /> {t("Unlock")}
          </span>
        </button>
      ))}
    </div>
  );
}

export const LockPanel = memo(function LockPanel({
  tool,
  activePhoto,
  activeSticker,
  activeText,
  lockedPhotos,
  lockedStickers,
  lockedTexts,
  onPhotoLock,
  onStickerLock,
  onTextLock,
}: {
  tool: string;
  activePhoto: Photo | undefined;
  activeSticker: Sticker | undefined;
  activeText: FreeText | undefined;
  lockedPhotos: Photo[];
  lockedStickers: Sticker[];
  lockedTexts: FreeText[];
  onPhotoLock: (id: number, locked: boolean) => void;
  onStickerLock: (id: number, locked: boolean) => void;
  onTextLock: (id: number, locked: boolean) => void;
}) {
  const { t } = useLanguage();
  const visible =
    (tool === "photos" && (activePhoto || lockedPhotos.length > 0)) ||
    (tool === "stickers" && (activeSticker || lockedStickers.length > 0)) ||
    (tool === "draw" && (activeText || lockedTexts.length > 0));
  if (!visible) return null;
  return (
    <section className={`decoration-lock-panel tool-${tool}`} aria-label={t("Decoration locks")}>
      {tool === "photos" && activePhoto && (
        <LockSelectedButton label="Lock selected photo" onClick={() => onPhotoLock(activePhoto.id, true)} />
      )}
      {tool === "stickers" && activeSticker && (
        <LockSelectedButton label="Lock selected sticker" onClick={() => onStickerLock(activeSticker.id, true)} />
      )}
      {tool === "photos" && lockedPhotos.length > 0 && (
        <LockedList
          heading="Locked photos"
          items={lockedPhotos}
          unlockLabel="Unlock photo"
          name={(_, index) => `${t("Photo")} ${index + 1}`}
          onUnlock={(id) => onPhotoLock(id, false)}
        />
      )}
      {tool === "stickers" && lockedStickers.length > 0 && (
        <LockedList
          heading="Locked stickers"
          items={lockedStickers}
          unlockLabel="Unlock sticker"
          nameClassName="locked-sticker-name"
          name={(sticker) => (sticker.kind === "tape" ? t("Washi tape") : t(sticker.value))}
          onUnlock={(id) => onStickerLock(id, false)}
        />
      )}
      {tool === "draw" && activeText && (
        <LockSelectedButton label="Lock selected text box" onClick={() => onTextLock(activeText.id, true)} />
      )}
      {tool === "draw" && lockedTexts.length > 0 && (
        <LockedList
          heading="Locked text boxes"
          items={lockedTexts}
          unlockLabel="Unlock text box"
          nameClassName="locked-sticker-name"
          name={(text, index) => showUserText(t, text.text) || `${t("Text box")} ${index + 1}`}
          onUnlock={(id) => onTextLock(id, false)}
        />
      )}
    </section>
  );
});

const PEN_CHOICES: [PenType, string][] = [
  ["fine", "Fine liner"],
  ["pencil", "Pencil"],
  ["highlighter", "Highlighter"],
  ["brush", "Brush"],
  ["eraser", "Eraser"],
];

export const DrawTools = memo(function DrawTools({
  penType,
  penColor,
  drawing,
  activeText,
  setPenType,
  setPenColor,
  setDrawing,
  setFreeTexts,
  onAddFreeText,
  onClearDrawing,
  onDeselectText,
}: {
  penType: PenType;
  penColor: string;
  drawing: boolean;
  activeText: FreeText | undefined;
  setPenType: (pen: PenType) => void;
  setPenColor: (color: string) => void;
  setDrawing: Dispatch<SetStateAction<boolean>>;
  setFreeTexts: PageSetters["setFreeTexts"];
  onAddFreeText: () => void;
  onClearDrawing: () => void;
  onDeselectText: () => void;
}) {
  const { t } = useLanguage();
  return (
    <section className="tool-draw">
      <h2>
        <Brush size={16} /> {t("Drawing studio")}
      </h2>
      <div className="pen-types">
        {PEN_CHOICES.map(([id, label]) => (
          <button
            key={id}
            className={penType === id ? "active" : ""}
            onClick={() => {
              setPenType(id);
              setDrawing(true);
            }}
          >
            {t(label)}
          </button>
        ))}
      </div>
      <div className="pen-palette">
        {penPalette.map((color) => (
          <button
            key={color}
            className={penColor === color ? "active" : ""}
            style={{ background: color }}
            onClick={() => {
              setPenColor(color);
              setDrawing(true);
            }}
            aria-label={`${t("Ink")} ${color}`}
          />
        ))}
      </div>
      <div className="draw-tools">
        <Button size="sm" variant={drawing ? "default" : "outline"} onClick={() => setDrawing((v) => !v)}>
          {t(drawing ? "Drawing on" : "Start drawing")}
        </Button>
        <Button size="sm" variant="outline" onClick={onAddFreeText}>
          <Type /> {t("Free text")}
        </Button>
        <Button size="sm" variant="ghost" onClick={onClearDrawing}>
          {t("Erase all")}
        </Button>
      </div>
      {activeText && (
        <div className="object-tools">
          <label>
            {t("Text size")}{" "}
            <input
              type="range"
              min="12"
              max="48"
              value={activeText.size}
              onChange={(e) => setFreeTexts((items) => updateById(items, activeText.id, { size: +e.target.value }))}
            />
          </label>
          <label>
            {t("Rotate")}{" "}
            <input
              type="range"
              min="-30"
              max="30"
              value={activeText.rotation}
              onChange={(e) =>
                setFreeTexts((items) => updateById(items, activeText.id, { rotation: +e.target.value }))
              }
            />
          </label>
          <Button
            size="sm"
            variant="ghost"
            onClick={() => {
              setFreeTexts((items) => items.filter((item) => item.id !== activeText.id));
              onDeselectText();
            }}
          >
            <Trash2 /> {t("Delete text")}
          </Button>
        </div>
      )}
    </section>
  );
});
