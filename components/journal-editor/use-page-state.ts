"use client";

import { useMemo, useState, type SetStateAction } from "react";
import type { EditablePage } from "@/components/journal-editor/editor-defaults";

type FieldSetter<K extends keyof EditablePage> = (value: SetStateAction<EditablePage[K]>) => void;
type Capitalized<K extends string> = `set${Capitalize<K>}`;
export type PageSetters = { [K in keyof EditablePage as Capitalized<K & string>]-?: FieldSetter<K> };

const FIELDS = [
  "pageName", "pageDate", "title", "note", "placed", "photos", "drawingData", "drawingAssetId", "joys", "joysVisible",
  "joyLocked", "joyPosition", "joyTitle", "joyColor", "joyTextColor", "template", "templateTitle", "templateBackground", "templateLocked",
  "templateBorderColor", "trackerChecks", "todoItems", "moodEntries", "weeklyNotes", "visionGoals", "templateLayout", "freeTexts",
  "pattern", "hideBorders", "paperColor", "font", "fontSize", "textColor",
] as const satisfies ReadonlyArray<keyof EditablePage>;

/**
 * Keeps the open page in one state object, so a snapshot of the page is free and
 * unchanged fields keep their identity for memoized children. Each field still gets
 * a stable `setX` that accepts a value or an updater, like `useState`.
 */
export function usePageState(initial: () => EditablePage) {
  const [page, setPage] = useState<EditablePage>(initial);
  const setters = useMemo(() => {
    const entries = FIELDS.map((key) => {
      const setter = (value: SetStateAction<EditablePage[typeof key]>) =>
        setPage((current) => {
          const next =
            typeof value === "function"
              ? (value as (previous: EditablePage[typeof key]) => EditablePage[typeof key])(current[key])
              : value;
          return Object.is(next, current[key]) ? current : { ...current, [key]: next };
        });
      return [`set${key[0].toUpperCase()}${key.slice(1)}`, setter] as const;
    });
    return Object.fromEntries(entries) as unknown as PageSetters;
  }, []);
  return { page, setPage, setters, ...setters };
}
