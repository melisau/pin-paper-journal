"use client";

import { useCallback, useInsertionEffect, useRef, type RefObject } from "react";
import { clampJournalPosition } from "@/lib/journal-layout";

export type DragKind = "sticker" | "photo" | "joy" | "text" | "template";
export type BeginDrag = (event: React.PointerEvent<HTMLElement>, kind: DragKind, id: number) => void;

type ActiveDrag = {
  kind: DragKind;
  id: number;
  element: HTMLElement;
  dxPercent: number;
  dyPercent: number;
  widthPercent: number;
  heightPercent: number;
  position: { x: number; y: number } | null;
};

type Options = {
  pageRef: RefObject<HTMLDivElement | null>;
  /** Drawing mode turns dragging off. */
  disabled: boolean;
  isLocked: (kind: DragKind, id: number) => boolean;
  /** Saves the final position once, when the pointer is released. */
  commit: (kind: DragKind, id: number, position: { x: number; y: number }) => void;
};

/** The element whose `left`/`top` the item's state controls. */
function positionedElement(kind: DragKind, handle: HTMLElement) {
  if (kind === "template") return handle.closest<HTMLElement>(".journal-template");
  if (kind === "joy") return handle.closest<HTMLElement>(".tiny-list");
  return handle;
}

/**
 * Moves photos, stickers, text boxes, the list card and templates without
 * re-rendering the editor on every pointer move: the dragged element is moved
 * directly, and page state is updated once when the drag ends.
 */
export function useObjectDrag(options: Options) {
  const latest = useRef(options);
  useInsertionEffect(() => {
    latest.current = options;
  });
  const drag = useRef<ActiveDrag | null>(null);

  const beginDrag = useCallback<BeginDrag>((event, kind, id) => {
    const { pageRef, disabled, isLocked } = latest.current;
    if (disabled || !pageRef.current || isLocked(kind, id)) return;
    // Offsets are measured from the grabbed handle (the template's heading row), as before.
    const measured = kind === "template" ? event.currentTarget.parentElement : event.currentTarget;
    const element = positionedElement(kind, event.currentTarget);
    if (!measured || !element) return;
    const item = measured.getBoundingClientRect(),
      page = pageRef.current.getBoundingClientRect();
    drag.current = {
      kind,
      id,
      element,
      dxPercent: ((event.clientX - item.left) / page.width) * 100,
      dyPercent: ((event.clientY - item.top) / page.height) * 100,
      widthPercent: (item.width / page.width) * 100,
      heightPercent: (item.height / page.height) * 100,
      position: null,
    };
    event.currentTarget.setPointerCapture(event.pointerId);
  }, []);

  const endDrag = useCallback(() => {
    const active = drag.current;
    drag.current = null;
    if (active?.position) latest.current.commit(active.kind, active.id, active.position);
  }, []);

  const moveDrag = useCallback(
    (event: React.PointerEvent) => {
      const active = drag.current;
      const { pageRef, disabled, isLocked } = latest.current;
      if (!active || !pageRef.current || disabled) return;
      if (isLocked(active.kind, active.id)) {
        endDrag();
        return;
      }
      const bounds = pageRef.current.getBoundingClientRect(),
        x = clampJournalPosition(
          ((event.clientX - bounds.left) / bounds.width) * 100 - active.dxPercent,
          active.widthPercent,
        ),
        y = clampJournalPosition(
          ((event.clientY - bounds.top) / bounds.height) * 100 - active.dyPercent,
          active.heightPercent,
        );
      active.position = { x, y };
      active.element.style.left = x + "%";
      active.element.style.top = y + "%";
    },
    [endDrag],
  );

  return { beginDrag, moveDrag, endDrag };
}
