"use client";
/* eslint-disable @next/next/no-img-element -- Journal images are local data URLs; Next Image cannot optimize them. */
import { showUserText } from "@/lib/default-content";
import { memo, type CSSProperties, type ReactNode } from "react";
import { Images, Plus } from "lucide-react";
import { JournalTemplateLayer } from "@/components/journal-template";
import { useLanguage } from "@/components/language-switcher";
import { PagePicture } from "@/components/journal-editor/page-picture";
import type { PageData } from "@/lib/journal-model";
import { loosePhotos, pageInk, pagePicture, paperClasses } from "@/lib/page-picture";
import { pageScaledPixels, photoSizePercent } from "@/lib/journal-layout";
import {
  DARK_PAPER,
  DEFAULT_TEMPLATE_BORDER,
  DEFAULT_TEMPLATE_LAYOUT,
  displayPageName,
  formatPageDate,
  journalLineHeight,
} from "@/components/journal-editor/editor-defaults";

type Props = {
  page: PageData | undefined;
  index: number;
  readingMode: boolean;
  onSelect: (index: number) => void;
  onAddPage: () => void;
  /** Lifted corner that turns the page, when there is a page to turn to. */
  corner?: ReactNode;
};

/** Classes shared by every read-only picture of a page. */
export function savedPageClass(page: PageData, index: number) {
  return (
    "companion-page " +
    paperClasses(page, page.paperColor === DARK_PAPER) +
    (page.hideBorders ? "borderless " : "") +
    "side-" +
    (index % 2 ? "right" : "left")
  );
}

export function savedPageStyle(page: PageData) {
  return {
    backgroundColor: page.paperColor || "#fffdf7",
    "--page-text-color": pageInk(page),
  } as CSSProperties;
}

/** The other leaf of a desktop spread: a read-only picture of a saved page, or a blank leaf. */
export const CompanionPage = memo(function CompanionPage({
  page,
  index,
  readingMode,
  onSelect,
  onAddPage,
  corner,
}: Props) {
  const { t } = useLanguage();
  const side = "side-" + (index % 2 ? "right" : "left");
  if (!page)
    return readingMode ? (
      <div className={"companion-page blank-companion " + side} aria-hidden="true" />
    ) : (
      <button className={"companion-page blank-companion " + side} onClick={onAddPage}>
        <Plus />
        <span>
          {t("Add page")} {index + 1}
        </span>
      </button>
    );
  return (
    <div
      role="button"
      tabIndex={0}
      aria-label={t(readingMode ? "View page {number}" : "Edit page {number}", { number: index + 1 })}
      className={savedPageClass(page, index)}
      style={savedPageStyle(page)}
      onClick={() => onSelect(index)}
      onKeyDown={(e) => {
        if (e.key === "Enter" || e.key === " ") {
          e.preventDefault();
          onSelect(index);
        }
      }}
    >
      <SavedPageContent page={page} index={index} />
      {corner}
    </div>
  );
});

/** Everything written and placed on a saved page. */
export const SavedPageContent = memo(function SavedPageContent({ page, index }: { page: PageData; index: number }) {
  const { language, t } = useLanguage();
  const textColor = page.textColor || "#66564b";
  const joyTextColor = page.joyTextColor || "#66564b";
  const picture = pagePicture(page.photos);
  return (
    <>
      {picture && <PagePicture photo={picture} />}
      <span className="companion-number">{index + 1}</span>
      <div className="page-identity saved-identity">
        <label>
          <span>{t("Page name")}</span>
          <em>{displayPageName(page.pageName || `Page ${index + 1}`, t)}</em>
        </label>
        <label>
          <span>{t("Date")}</span>
          <em>{page.pageDate || t("No date")}</em>
        </label>
      </div>
      <div className="date-row">
        <span>{page.pageDate ? formatPageDate(page.pageDate, language) : t("Undated page")}</span>
      </div>
      <div className="journal-title saved-title">{showUserText(t, page.title)}</div>
      <div className="content-grid">
        <div className={"writing-area font-" + (page.font || "hand")}>
          <div
            className="saved-note"
            style={
              {
                fontSize: pageScaledPixels(page.fontSize || 18),
                color: textColor,
                lineHeight: pageScaledPixels(journalLineHeight(page.fontSize || 18)),
                "--journal-font-size": pageScaledPixels(page.fontSize || 18),
              } as React.CSSProperties
            }
          >
            {(page.note || t("Write freely…"))}
          </div>
        </div>
        {page.joysVisible !== false && (
          <div
            className="tiny-list saved-joys"
            style={{
              left: (page.joyPosition?.x ?? 53) + "%",
              top: (page.joyPosition?.y ?? 61) + "%",
              backgroundColor: page.joyColor || "#eee2a9",
              color: joyTextColor,
            }}
          >
            <b style={{ color: joyTextColor }}>{showUserText(t, page.joyTitle || "little joys")}</b>
            {(page.joys || []).map((j) => (
              <div className="saved-joy" key={j.id}>
                <span className={j.done ? "done" : ""}>{showUserText(t, j.text)}</span>
              </div>
            ))}
          </div>
        )}
      </div>
      <JournalTemplateLayer
        template={page.template}
        title={page.templateTitle}
        backgroundVisible={page.templateBackground !== false}
        borderColor={page.templateBorderColor || DEFAULT_TEMPLATE_BORDER}
        checks={page.trackerChecks}
        todoItems={page.todoItems}
        moodEntries={page.moodEntries}
        weeklyNotes={page.weeklyNotes}
        visionGoals={page.visionGoals}
        layout={page.templateLayout || DEFAULT_TEMPLATE_LAYOUT}
        readOnly
      />
      <blockquote>“{t("collect moments, not things")}”</blockquote>
      {page.drawingData && <img className="saved-drawing" src={page.drawingData} alt="" />}
      {loosePhotos(page.photos || []).map((p) => (
        <span
          key={p.id}
          className={"placed-photo saved-photo shape-" + (p.shape || "square") + (p.framed ? " framed" : "")}
          style={{
            left: p.x + "%",
            top: p.y + "%",
            width: photoSizePercent(p.size) + "%",
            zIndex: p.z,
            transform: `rotate(${p.rotation}deg)`,
          }}
        >
          {p.src ? (
            <img src={p.src} alt="" />
          ) : (
            <span className="photo-error-card">
              <Images />
              <small>{t("Photo unavailable")}</small>
            </span>
          )}
        </span>
      ))}
      {(page.placed || []).map((s) => (
        <span
          key={s.id}
          className={`placed-sticker saved-sticker kind-${s.kind || "sticker"} tape-${s.value} category-${(s.category || "").toLowerCase()}`}
          style={{
            left: s.x + "%",
            top: s.y + "%",
            width: (s.size || 52) + "px",
            fontSize: (s.kind === "tape" ? 0 : s.size || 52) + "px",
            zIndex: s.z || 0,
            opacity: s.opacity ?? (s.kind === "tape" ? 0.82 : 1),
            transform: `rotate(${s.rotation}deg)`,
          }}
        >
          {t(s.value)}
        </span>
      ))}
      {(page.freeTexts || []).map((text) => (
        <span
          key={text.id}
          className="free-text saved-free-text"
          style={{
            left: text.x + "%",
            top: text.y + "%",
            fontSize: text.size + "px",
            zIndex: text.z,
            transform: `rotate(${text.rotation}deg)`,
          }}
        >
          {showUserText(t, text.text)}
        </span>
      ))}
    </>
  );
});
