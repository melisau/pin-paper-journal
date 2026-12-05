"use client";

import { useCallback, useEffect, useRef, useState } from "react";
import type { PageData } from "@/lib/journal-model";

const HISTORY_LIMIT = 50;
const HISTORY_DELAY = 450;

type History = { pageId: PageData["id"] | null; past: PageData[]; present: PageData | null; future: PageData[] };
const emptyHistory = (): History => ({ pageId: null, past: [], present: null, future: [] });

/**
 * Page states are immutable, so two snapshots are equal when every field holds the
 * same value or the same reference. This replaces serializing the whole page.
 */
export function samePageContent(a: PageData, b: PageData) {
  const keys = new Set([...Object.keys(a), ...Object.keys(b)]) as Set<keyof PageData>;
  for (const key of keys) if (!Object.is(a[key], b[key])) return false;
  return true;
}

/**
 * Undo/redo for the open page. Each step keeps a reference to an immutable page
 * snapshot, so unchanged parts such as drawings and photo lists are shared between
 * steps instead of being copied into a new string on every change.
 */
export function usePageHistory(current: PageData, enabled: boolean, restore: (page: PageData) => void) {
  const history = useRef<History>(emptyHistory());
  const [canUndo, setCanUndo] = useState(false);
  const [canRedo, setCanRedo] = useState(false);

  useEffect(() => {
    if (!enabled) return;
    if (history.current.pageId !== current.id) {
      history.current = { pageId: current.id, past: [], present: current, future: [] };
      queueMicrotask(() => {
        setCanUndo(false);
        setCanRedo(false);
      });
      return;
    }
    const timer = window.setTimeout(() => {
      const state = history.current;
      if (state.present && !samePageContent(state.present, current)) {
        state.past = [...state.past.slice(-(HISTORY_LIMIT - 1)), state.present];
        state.present = current;
        state.future = [];
        setCanUndo(true);
        setCanRedo(false);
      }
    }, HISTORY_DELAY);
    return () => window.clearTimeout(timer);
  }, [enabled, current]);

  const reset = useCallback(() => {
    history.current = emptyHistory();
    setCanUndo(false);
    setCanRedo(false);
  }, []);

  /** Forgets the steps but keeps tracking the page, as after deleting the last page. */
  const clear = useCallback(() => {
    history.current = emptyHistory();
  }, []);

  const undo = () => {
    const state = history.current,
      previous = state.past.at(-1);
    if (!previous || !state.present) return;
    state.future = [state.present, ...state.future];
    state.past = state.past.slice(0, -1);
    state.present = previous;
    restore(previous);
    setCanUndo(state.past.length > 0);
    setCanRedo(true);
  };

  const redo = () => {
    const state = history.current,
      next = state.future[0];
    if (!next || !state.present) return;
    state.past = [...state.past, state.present];
    state.future = state.future.slice(1);
    state.present = next;
    restore(next);
    setCanUndo(true);
    setCanRedo(state.future.length > 0);
  };

  return { canUndo, canRedo, undo, redo, reset, clear };
}
