"use client";

import { useCallback, useInsertionEffect, useRef } from "react";

/**
 * Returns a function whose identity never changes but which always runs the latest
 * `callback`. Use it for event handlers passed to memoized children. Do not call it
 * during render.
 */
// eslint-disable-next-line @typescript-eslint/no-explicit-any -- generic over any handler signature.
export function useStableCallback<T extends (...args: any[]) => any>(callback: T): T {
  const latest = useRef(callback);
  useInsertionEffect(() => {
    latest.current = callback;
  });
  return useCallback((...args: Parameters<T>) => latest.current(...args), []) as T;
}
