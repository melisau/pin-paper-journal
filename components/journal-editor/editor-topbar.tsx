"use client";
import { memo } from "react";
import {
  ArrowLeft,
  ArrowRight,
  BookOpen,
  ChevronDown,
  ChevronLeft,
  ChevronRight,
  Eye,
  FileText,
  Pencil,
  Plus,
  Redo2,
  Share2,
  Trash2,
  Undo2,
} from "lucide-react";
import { Button } from "@/components/ui/button";
import { useLanguage } from "@/components/language-switcher";
import { displayPageName } from "@/components/journal-editor/editor-defaults";
import { EditorSettings } from "@/components/journal-editor/editor-settings";

export type SaveState = "idle" | "saving" | "saved" | "offline" | "error";

type Props = {
  canUndo: boolean;
  canRedo: boolean;
  pageIndex: number;
  pageCount: number;
  pageName: string;
  pageDate: string;
  singlePage: boolean;
  spreadStart: number;
  previousTarget: number;
  nextTarget: number;
  readingMode: boolean;
  pagePanelOpen: boolean;
  saveState: SaveState;
  onBack: () => void;
  onUndo: () => void;
  onRedo: () => void;
  onMovePage: (direction: -1 | 1) => void;
  onDeletePage: () => void;
  onGoPage: (index: number) => void;
  onAddPage: () => void;
  onTogglePagePanel: () => void;
  onToggleReading: () => void;
  onShare: () => void;
  onSave: () => void;
};

const SAVE_LABELS: Record<SaveState, string> = {
  idle: "Save",
  saving: "Saving…",
  saved: "Saved quietly ♡",
  offline: "Saved on this device ♡",
  error: "Try saving again",
};

function ReadingToggle({
  className,
  mobile = false,
  readingMode,
  onToggle,
}: {
  className: string;
  mobile?: boolean;
  readingMode: boolean;
  onToggle: () => void;
}) {
  const { t } = useLanguage();
  return (
    <Button
      variant="outline"
      size="sm"
      className={className}
      aria-pressed={readingMode}
      onClick={onToggle}
      title={t(readingMode ? "Exit preview" : "Preview journal")}
      aria-label={t(readingMode ? "Exit preview" : "Preview journal")}
    >
      <span aria-hidden="true">{readingMode ? <Pencil /> : <Eye />}</span>
      <span>{t(readingMode ? (mobile ? "Edit" : "Exit preview") : "Preview")}</span>
    </Button>
  );
}

/** The editor's header: library link, history, page navigation, preview, export and save. */
export const EditorTopbar = memo(function EditorTopbar(props: Props) {
  const { t } = useLanguage();
  const { pageIndex, pageCount, pageName, pageDate, singlePage, spreadStart, readingMode, saveState } = props;
  const currentName = displayPageName(pageName, t) || `${t("Page")} ${pageIndex + 1}`;
  return (
    <header className="topbar">
      <button className="back-library" aria-label={t("My journals")} onClick={props.onBack}>
        <BookOpen /> {t("My journals")}
      </button>
      <div className="page-history">
        <Button variant="ghost" size="icon" disabled={!props.canUndo} onClick={props.onUndo} title={t("Undo")}>
          <Undo2 />
        </Button>
        <Button variant="ghost" size="icon" disabled={!props.canRedo} onClick={props.onRedo} title={t("Redo")}>
          <Redo2 />
        </Button>
        <Button
          variant="ghost"
          size="icon"
          disabled={pageIndex === 0}
          onClick={() => props.onMovePage(-1)}
          title={t("Move page left")}
        >
          <ArrowLeft />
        </Button>
        <Button
          variant="ghost"
          size="icon"
          disabled={pageIndex >= pageCount - 1}
          onClick={() => props.onMovePage(1)}
          title={t("Move page right")}
        >
          <ArrowRight />
        </Button>
        <Button variant="ghost" size="icon" onClick={props.onDeletePage} title={t("Delete page")}>
          <Trash2 />
        </Button>
      </div>
      <div className="page-nav">
        <div className="page-turn-controls">
          <Button
            variant="ghost"
            size="icon"
            aria-label={t("Previous page")}
            disabled={props.previousTarget < 0}
            onClick={() => props.onGoPage(props.previousTarget)}
          >
            <ChevronLeft />
          </Button>
          <span className="page-nav-label">
            {singlePage
              ? currentName
              : `${t("Pages")} ${spreadStart + 1}–${Math.min(spreadStart + 2, Math.max(1, pageCount))}`}
          </span>
          <details className="page-label-details">
            <summary title={t("Show page details")}>
              <span>{currentName}</span>
              <ChevronDown aria-hidden="true" />
            </summary>
            <div className="page-label-popover">
              <strong>{currentName}</strong>
              <time dateTime={pageDate}>{pageDate || t("No date")}</time>
              <small>
                {t("Page")} {pageIndex + 1} {t("of")} {Math.max(1, pageCount)}
              </small>
            </div>
          </details>
          <Button
            variant="ghost"
            size="icon"
            aria-label={t("Next page")}
            disabled={props.nextTarget >= Math.max(1, pageCount)}
            onClick={() => props.onGoPage(props.nextTarget)}
          >
            <ChevronRight />
          </Button>
        </div>
        <Button variant="outline" size="sm" aria-label={t("New page")} onClick={props.onAddPage}>
          <Plus />
          <span className="page-action-label-desktop">{t("New page")}</span>
          <span className="page-action-label-mobile">{t("New")}</span>
        </Button>
        <Button
          variant="ghost"
          size="sm"
          className="page-panel-toggle"
          aria-label={t("Pages")}
          aria-expanded={props.pagePanelOpen}
          onClick={props.onTogglePagePanel}
        >
          <FileText />
          <span>{t("Pages")}</span>
        </Button>
        <ReadingToggle
          className="reading-toggle mobile-reading-toggle"
          mobile
          readingMode={readingMode}
          onToggle={props.onToggleReading}
        />
      </div>
      <EditorSettings />
      <ReadingToggle
        className="reading-toggle desktop-reading-toggle"
        readingMode={readingMode}
        onToggle={props.onToggleReading}
      />
      <Button variant="outline" className="export-page-button" onClick={props.onShare} aria-label={t("Export page")}>
        <Share2 /> <span>{t("Export page")}</span>
      </Button>
      <Button
        onClick={props.onSave}
        className="save-button"
        aria-live="polite"
        aria-label={`${t("Save journal")}, ${t(saveState)}`}
      >
        <span className="save-label-desktop">{t(SAVE_LABELS[saveState])}</span>
        <span className="save-label-mobile">{t("Save")}</span>
      </Button>
    </header>
  );
});
