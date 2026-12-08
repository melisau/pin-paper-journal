"use client";

import { useEffect, useId, useLayoutEffect, useRef, useState, type ReactNode } from "react";
import Link from "next/link";

export type MenuItem = { key: string; label: string; icon?: ReactNode; href?: string; danger?: boolean; separatorBefore?: boolean; onSelect?: () => void };

/**
 * A small dropdown menu: the trigger has aria-haspopup, arrow keys move between items,
 * Escape closes and returns focus, and clicking elsewhere closes it.
 */
export function MenuButton({ label, trigger, items, className = "", align = "right", triggerClassName = "" }: {
  label: string; trigger: ReactNode; items: MenuItem[]; className?: string; align?: "left" | "right"; triggerClassName?: string;
}) {
  const [open, setOpen] = useState(false);
  const root = useRef<HTMLDivElement>(null);
  const button = useRef<HTMLButtonElement>(null);
  const menuId = useId();
  const list = useRef<HTMLDivElement>(null);
  const [side, setSide] = useState(align);
  const flipped = useRef(false);
  const close = (restoreFocus: boolean) => { setOpen(false); if (restoreFocus) button.current?.focus(); };

  // Keep the menu on screen: if it spills over one viewport edge, open it towards the other side once.
  useLayoutEffect(() => {
    if (!open || flipped.current || !list.current) return;
    const rect = list.current.getBoundingClientRect();
    if (rect.left < 8 && side === "right") { flipped.current = true; setSide("left"); }
    else if (rect.right > window.innerWidth - 8 && side === "left") { flipped.current = true; setSide("right"); }
  }, [open, side]);

  useEffect(() => {
    if (!open) return;
    const outside = (event: PointerEvent) => { if (!root.current?.contains(event.target as Node)) setOpen(false); };
    document.addEventListener("pointerdown", outside);
    root.current?.querySelector<HTMLElement>('[role="menuitem"]')?.focus();
    return () => document.removeEventListener("pointerdown", outside);
  }, [open]);

  const onKeyDown = (event: React.KeyboardEvent) => {
    if (event.key === "Escape") { event.stopPropagation(); close(true); return; }
    if (event.key === "Tab") { setOpen(false); return; }
    if (!["ArrowDown", "ArrowUp", "Home", "End"].includes(event.key)) return;
    const entries = [...(root.current?.querySelectorAll<HTMLElement>('[role="menuitem"]') ?? [])];
    if (!entries.length) return;
    event.preventDefault();
    const index = entries.indexOf(document.activeElement as HTMLElement);
    const next = event.key === "Home" ? 0 : event.key === "End" ? entries.length - 1 : (index + (event.key === "ArrowDown" ? 1 : -1) + entries.length) % entries.length;
    entries[next].focus();
  };

  return <div className={`lib-menu ${className}`} ref={root} onKeyDown={onKeyDown}>
    <button ref={button} type="button" className={triggerClassName} aria-label={label} aria-haspopup="menu" aria-expanded={open} aria-controls={open ? menuId : undefined} onClick={() => { flipped.current = false; setSide(align); setOpen(current => !current); }}>{trigger}</button>
    {open && <div id={menuId} ref={list} role="menu" aria-label={label} className={`lib-menu-list lib-menu-${side}`}>
      {items.map(item => {
        const body = <>{item.icon}<span>{item.label}</span></>;
        const common = { role: "menuitem", tabIndex: -1, className: `lib-menu-item${item.danger ? " is-danger" : ""}${item.separatorBefore ? " has-separator" : ""}` };
        return item.href
          ? <Link key={item.key} href={item.href} {...common} onClick={() => setOpen(false)}>{body}</Link>
          : <button key={item.key} type="button" {...common} onClick={() => { setOpen(false); item.onSelect?.(); }}>{body}</button>;
      })}
    </div>}
  </div>;
}
