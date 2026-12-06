"use client";
import { useRef, type HTMLAttributes, type ReactNode } from "react";
import { useDialogFocus } from "@/lib/use-dialog-focus";

/** A modal dialog panel: focus moves in, Tab stays inside, Escape closes, focus returns to the opener. */
export function DialogSection({ onClose, children, ...rest }: { onClose?: () => void; children: ReactNode } & HTMLAttributes<HTMLElement>) {
  const ref = useRef<HTMLElement>(null);
  useDialogFocus(ref, onClose);
  return <section ref={ref} role="dialog" aria-modal="true" tabIndex={-1} {...rest}>{children}</section>;
}
