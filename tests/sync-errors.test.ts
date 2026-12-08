import { describe, expect, it } from "vitest";
import { isOfflineSyncError, isServerUnreachableError, OFFLINE_DRAFT_MESSAGE } from "@/lib/sync-errors";

describe("cloud sync error handling", () => {
  it("reports offline only when the browser is offline", () => {
    expect(isOfflineSyncError(new TypeError("Failed to fetch"), true)).toBe(false);
    expect(isServerUnreachableError(new TypeError("Failed to fetch"), true)).toBe(true);
    expect(isServerUnreachableError({ message: "Network request failed" }, true)).toBe(true);
    expect(isServerUnreachableError(new Error("Failed to fetch"), false)).toBe(false);
    expect(isOfflineSyncError(new Error("Offline"), false)).toBe(true);
    expect(OFFLINE_DRAFT_MESSAGE).toMatch(/saved on this device/i);
  });

  it("keeps actual server errors distinct", () => {
    expect(isOfflineSyncError(new Error("permission denied"), true)).toBe(false);
    expect(isServerUnreachableError(new Error("permission denied"), true)).toBe(false);
  });
});
