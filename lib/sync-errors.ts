const NETWORK_ERROR_PATTERN = /failed to fetch|networkerror|network request failed|load failed|internet connection|offline/i;

/** True only when the browser itself reports no connection. */
export function isOfflineSyncError(error: unknown, online = typeof navigator === "undefined" ? true : navigator.onLine) {
  return !online;
}

/** Browser is online, but the request never reached the server (blocked, paused or misconfigured backend). */
export function isServerUnreachableError(error: unknown, online = typeof navigator === "undefined" ? true : navigator.onLine) {
  if (!online) return false;
  const message = error instanceof Error
    ? error.message
    : typeof error === "object" && error !== null && "message" in error
      ? String((error as { message: unknown }).message)
      : String(error ?? "");
  return NETWORK_ERROR_PATTERN.test(message);
}

export const OFFLINE_DRAFT_MESSAGE = "You are offline. Changes are saved on this device and will sync automatically when you reconnect.";

export const SERVER_UNREACHABLE_MESSAGE = "Could not reach the cloud server. Your changes are safe on this device; try again in a moment.";
