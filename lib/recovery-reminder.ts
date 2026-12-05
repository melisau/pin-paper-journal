/** Per-browser note that a recovery code was shown but its saving was never confirmed. */

const unconfirmedKey = (userId: string) => `pin-paper-recovery-unconfirmed:${userId}`;
const UNCONFIRMED_PREFIX = "pin-paper-recovery-unconfirmed:";

/** Remembers that a recovery code was shown but its saving was not confirmed yet. */
export function markRecoveryCodeUnconfirmed(userId: string) {
  try { localStorage.setItem(unconfirmedKey(userId), new Date().toISOString()); } catch { /* storage may be unavailable */ }
}

export function confirmRecoveryCodeSaved(userId?: string) {
  try {
    if (userId) return localStorage.removeItem(unconfirmedKey(userId));
    for (let i = localStorage.length - 1; i >= 0; i--) {
      const key = localStorage.key(i);
      if (key?.startsWith(UNCONFIRMED_PREFIX)) localStorage.removeItem(key);
    }
  } catch { /* storage may be unavailable */ }
}

/** True when this browser showed a recovery code whose saving was never confirmed. */
export function hasUnconfirmedRecoveryCode() {
  try {
    for (let i = 0; i < localStorage.length; i++) if (localStorage.key(i)?.startsWith(UNCONFIRMED_PREFIX)) return true;
  } catch { /* storage may be unavailable */ }
  return false;
}
