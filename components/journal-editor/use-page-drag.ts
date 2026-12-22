"use client";

import { useCallback, useInsertionEffect, useRef, type RefObject } from "react";
import type { TurnPointer } from "@/components/journal-editor/page-turn-layer";
import { turnZone, type TurnSide } from "@/lib/page-curl";

/** Things on the page that keep the pointer for themselves: moving items and writing come first. */
const BUSY_TARGETS =
  "input,textarea,select,a,label,summary,button:not(.companion-page),[contenteditable=true],.placed-photo,.placed-sticker,.free-text,.tiny-list,.journal-template";

type Press = {
  id: number;
  direction: TurnSide | null;
  touch: boolean;
  x: number;
  y: number;
  lastX: number;
  lastTime: number;
  velocity: number;
  turning: boolean;
};

type Options = {
  disabled: boolean;
  single: boolean;
  /** While reading, a finger may swipe anywhere on the page. */
  readingMode: boolean;
  pointer: RefObject<TurnPointer>;
  /** Starts a turn led by the pointer. Returns false when there is no page on that side. */
  onStart: (direction: TurnSide, grip: number) => boolean;
};

/** Turns pages by pulling their outer edge or corner. */
export function usePageDrag(options: Options) {
  const latest = useRef(options);
  useInsertionEffect(() => {
    latest.current = options;
  });
  const press = useRef<Press | null>(null),
    justTurned = useRef(0);

  const onPointerDown = useCallback((event: React.PointerEvent<HTMLElement>) => {
    const { disabled, single, readingMode } = latest.current;
    press.current = null;
    if (disabled || !event.isPrimary || event.button !== 0) return;
    const target = event.target as Element,
      bounds = event.currentTarget.getBoundingClientRect(),
      zone = turnZone(single ? bounds.width : bounds.width / 2),
      touch = event.pointerType !== "mouse",
      corner = target.closest(".page-corner");
    if (!corner && !readingMode && target.closest(BUSY_TARGETS)) return;
    const right = bounds.right - event.clientX,
      left = event.clientX - bounds.left;
    const direction = corner ? (right < left ? 1 : -1) : right <= zone ? 1 : left <= zone ? -1 : null;
    if (!direction && !(readingMode && touch)) return;
    press.current = {
      id: event.pointerId,
      direction,
      touch,
      x: event.clientX,
      y: event.clientY,
      lastX: event.clientX,
      lastTime: event.timeStamp,
      velocity: 0,
      turning: false,
    };
  }, []);

  const onPointerMove = useCallback((event: React.PointerEvent<HTMLElement>) => {
    const active = press.current;
    if (!active || active.id !== event.pointerId) return;
    const bounds = event.currentTarget.getBoundingClientRect(),
      { pointer, onStart } = latest.current;
    if (!active.turning) {
      const dx = event.clientX - active.x,
        dy = event.clientY - active.y;
      if (Math.hypot(dx, dy) < 6) return;
      const direction: TurnSide = dx < 0 ? 1 : -1;
      // Up and down is scrolling; pulling outward from an edge is not a turn.
      if ((active.touch && Math.abs(dx) < Math.abs(dy) * 0.7) || (active.direction && active.direction !== direction)) {
        press.current = null;
        return;
      }
      const height = (active.y - bounds.top) / bounds.height,
        grip = height > 0.66 ? 1 : height < 0.2 ? 0 : height;
      pointer.current = {
        x: event.clientX - bounds.left,
        y: event.clientY - bounds.top,
        startY: active.y - bounds.top,
        released: null,
        hurry: false,
      };
      if (!onStart(direction, grip)) {
        press.current = null;
        return;
      }
      active.turning = true;
      try {
        event.currentTarget.setPointerCapture(event.pointerId);
      } catch {
        /* The pointer may already be gone; the turn then ends with the next event. */
      }
    }
    const elapsed = event.timeStamp - active.lastTime;
    if (elapsed > 0) {
      active.velocity = active.velocity * 0.6 + ((event.clientX - active.lastX) / elapsed) * 0.4;
      active.lastX = event.clientX;
      active.lastTime = event.timeStamp;
    }
    pointer.current.x = event.clientX - bounds.left;
    pointer.current.y = event.clientY - bounds.top;
  }, []);

  const release = useCallback((event: React.PointerEvent<HTMLElement>) => {
    const active = press.current;
    if (!active || active.id !== event.pointerId) return;
    press.current = null;
    if (!active.turning) return;
    justTurned.current = event.timeStamp;
    latest.current.pointer.current.released = {
      // A finger that rested before letting go is not a flick.
      velocity: event.timeStamp - active.lastTime < 90 ? active.velocity : 0,
      cancelled: event.type !== "pointerup",
    };
  }, []);

  /** The click that follows a drag must not also open the page under the finger. */
  const onClickCapture = useCallback((event: React.MouseEvent<HTMLElement>) => {
    if (!justTurned.current || event.timeStamp - justTurned.current > 60) return;
    justTurned.current = 0;
    event.stopPropagation();
    event.preventDefault();
  }, []);

  // No lost-capture handler: a finger's first capture moves from the page to the book when a turn starts.
  return { onPointerDown, onPointerMove, onPointerUp: release, onPointerCancel: release, onClickCapture };
}
