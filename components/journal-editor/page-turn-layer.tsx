"use client";

import { memo, useLayoutEffect, useRef, type RefObject } from "react";
import { SavedPageContent, savedPageClass, savedPageStyle } from "@/components/journal-editor/companion-page";
import type { PageData } from "@/lib/journal-model";
import {
  backPageMatrix,
  foldPage,
  holdOnPaper,
  paintCurl,
  turnPath,
  type Fold,
  type Point,
  type TurnSide,
} from "@/lib/page-curl";

/** A whole turn made by the app. */
export const PAGE_TURN_MS = 900;
const HURRIED_TURN_MS = 160;
/** Room around the book for the flap's shadow. */
const PAD = 40;

export type PageTurn = {
  direction: TurnSide;
  /** Page index to open when the turn completes. */
  target: number;
  /** Where the outer edge is held: 0 is the top corner, 1 the bottom corner. */
  grip: number;
  /** True while a finger or the mouse leads the page. */
  held: boolean;
  /** The page open when the turn began, and all pages as they were then. */
  from: number;
  pages: PageData[];
};

/** Shared between the pointer handlers and the animation, so moves never re-render the editor. */
export type TurnPointer = {
  /** Position on the open book, in CSS pixels. */
  x: number;
  y: number;
  startY: number;
  released: null | { velocity: number; cancelled: boolean };
  hurry: boolean;
};

type Leaf = { page: PageData | undefined; index: number };

/** Which pages lie where during a turn. `null` is the blank back of a single page. */
export function turnLeaves(turn: Pick<PageTurn, "direction" | "target" | "from" | "pages">, single: boolean) {
  const leaf = (index: number): Leaf => ({ page: turn.pages[index], index });
  if (single) {
    // Going back is the same leaf coming down again, so the earlier page is always the one that turns.
    const [front, under] = turn.direction > 0 ? [turn.from, turn.target] : [turn.target, turn.from];
    return { still: null, front: leaf(front), back: null, under: leaf(under) };
  }
  const from = Math.floor(turn.from / 2) * 2,
    to = Math.floor(turn.target / 2) * 2;
  return turn.direction > 0
    ? { still: leaf(from), front: leaf(from + 1), back: leaf(to), under: leaf(to + 1) }
    : { still: leaf(from + 1), front: leaf(from), back: leaf(to + 1), under: leaf(to) };
}

const clipTo = (polygon: Point[], x: (p: Point) => number) =>
  polygon.length < 3
    ? "polygon(0 0,0 0,0 0)"
    : `polygon(${polygon.map((p) => `${x(p).toFixed(1)}px ${p.y.toFixed(1)}px`).join(",")})`;

const TurnLeaf = memo(function TurnLeaf({
  leaf,
  place,
  single,
  paper,
  leafRef,
}: {
  leaf: Leaf | null;
  place: "left" | "right" | "flap";
  single: boolean;
  /** Colour of a leaf without a page: the blank back of a single page. */
  paper?: string;
  leafRef?: RefObject<HTMLDivElement | null>;
}) {
  const layout = " turn-leaf turn-" + place + (single ? " turn-single" : "");
  if (!leaf?.page)
    return (
      <div
        ref={leafRef}
        className={"companion-page " + (leaf ? "blank-companion side-" + (leaf.index % 2 ? "right" : "left") : "side-left") + layout}
        style={leaf ? undefined : { backgroundColor: paper, backgroundImage: "none" }}
      />
    );
  return (
    <div
      ref={leafRef}
      className={"journal-page " + savedPageClass(leaf.page, leaf.index) + layout}
      style={savedPageStyle(leaf.page)}
    >
      <SavedPageContent page={leaf.page} index={leaf.index} />
    </div>
  );
});

/**
 * Pictures of the pages involved in a turn, laid over the open book while one of them
 * curls over. The editor below is untouched until the turn ends.
 */
export function PageTurnLayer({
  turn,
  single,
  pointer,
  onDone,
}: {
  turn: PageTurn;
  single: boolean;
  pointer: RefObject<TurnPointer>;
  onDone: (completed: boolean) => void;
}) {
  const layerRef = useRef<HTMLDivElement>(null),
    frontRef = useRef<HTMLDivElement>(null),
    backRef = useRef<HTMLDivElement>(null),
    underRef = useRef<HTMLCanvasElement>(null),
    overRef = useRef<HTMLCanvasElement>(null);
  const done = useRef(onDone);
  useLayoutEffect(() => {
    done.current = onDone;
  });

  useLayoutEffect(() => {
    const layer = layerRef.current,
      front = frontRef.current,
      back = backRef.current,
      under = underRef.current?.getContext("2d"),
      over = overRef.current?.getContext("2d");
    if (!layer || !front || !back || !under || !over) {
      done.current(true);
      return;
    }
    const w = layer.clientWidth / (single ? 1 : 2),
      h = layer.clientHeight,
      side: TurnSide = single ? 1 : turn.direction,
      spine = single ? 0 : w,
      grip = { x: w, y: turn.grip * h },
      // On one page, going back plays the turn from its end to its start.
      backwards = single && turn.direction < 0;
    const scale = Math.min(single ? 1.5 : 2, window.devicePixelRatio || 1);
    for (const context of [under, over]) {
      const canvas = context.canvas;
      canvas.width = (layer.clientWidth + PAD * 2) * scale;
      canvas.height = (h + PAD * 2) * scale;
      context.setTransform(scale, 0, 0, scale, PAD * scale, PAD * scale);
    }

    let point: Point = backwards ? { x: -w, y: grip.y } : { ...grip },
      frame = 0;
    const show = (fold: Fold | null) => {
      for (const context of [under, over]) context.clearRect(-PAD, -PAD, layer.clientWidth + PAD * 2, h + PAD * 2);
      back.style.visibility = fold ? "visible" : "hidden";
      if (!fold) {
        front.style.clipPath = "";
        return;
      }
      front.style.clipPath = clipTo(fold.flat, (p) => (side > 0 ? p.x : w - p.x));
      back.style.clipPath = clipTo(fold.lifted, (p) => (side > 0 ? w - p.x : p.x));
      back.style.transform = `matrix(${backPageMatrix(fold, w, side, spine)
        .map((value) => value.toFixed(5))
        .join(",")})`;
      // A single page leaves the screen on the left; it fades instead of vanishing at the end.
      if (single) back.style.opacity = String(Math.max(0, Math.min(1, (point.x + w) / (w * 0.3))));
      paintCurl(under, over, fold, w, side, spine);
    };
    const move = (to: Point) => {
      point = holdOnPaper(to, grip, h);
      show(foldPage(point, grip, w, h));
    };
    const run = (duration: number, step: (share: number) => void, end: () => void) => {
      let last = performance.now(),
        share = 0;
      const tick = (now: number) => {
        share = Math.min(1, share + (now - last) / (pointer.current.hurry ? Math.min(duration, HURRIED_TURN_MS) : duration));
        last = now;
        step(share);
        if (share < 1) frame = requestAnimationFrame(tick);
        else end();
      };
      frame = requestAnimationFrame(tick);
    };
    /** Lets the page fall to one side from wherever it is. */
    const settle = (completed: boolean) => {
      const over = backwards ? !completed : completed,
        from = Math.acos(Math.max(-1, Math.min(1, point.x / w))),
        to = over ? Math.PI : 0,
        drop = point.y - grip.y,
        height = Math.sin(from);
      run(
        Math.max(180, (PAGE_TURN_MS * 0.8 * Math.abs(to - from)) / Math.PI),
        (share) => {
          const eased = 1 - (1 - share) ** 2.4,
            angle = from + (to - from) * eased;
          move({
            x: w * Math.cos(angle),
            y: grip.y + drop * (height > 0.25 ? Math.min(1, Math.sin(angle) / height) : 1 - eased),
          });
        },
        () => done.current(completed),
      );
    };
    let lastFollow = performance.now();
    const follow = (now: number) => {
      const { x, y, startY, released } = pointer.current,
        // Pulling a single page past the middle of the screen carries it all the way over.
        reach = backwards ? -w + 2 * Math.max(0, x) : !single ? (side > 0 ? x - w : w - x) : x > w / 2 ? x : w / 2 - (w / 2 - x) * 3,
        target = { x: Math.max(-w, Math.min(w - 1, reach)), y: grip.y + y - startY };
      if (released) {
        // The finger decides, not the paper trailing behind it: on a slow device it may lag.
        const flick = !released.cancelled && Math.abs(released.velocity) > 0.35,
          past = backwards ? target.x > -w * 0.3 : target.x < w * 0.2;
        settle(released.cancelled ? false : flick ? Math.sign(released.velocity) === -turn.direction : past);
        return;
      }
      // The page eases toward the finger, which gives the paper some weight.
      const share = 1 - 0.62 ** Math.max(0, (now - lastFollow) / 16.7);
      lastFollow = now;
      move({ x: point.x + (target.x - point.x) * share, y: point.y + (target.y - point.y) * share });
      frame = requestAnimationFrame(follow);
    };

    show(foldPage(point, grip, w, h));
    if (turn.held) frame = requestAnimationFrame(follow);
    else
      run(
        PAGE_TURN_MS,
        (share) => {
          const eased = share < 0.5 ? 2 * share * share : 1 - (2 - 2 * share) ** 2 / 2;
          move(turnPath(backwards ? 1 - eased : eased, grip, w, h));
        },
        () => done.current(true),
      );
    return () => cancelAnimationFrame(frame);
  }, [turn, single, pointer]);

  const leaves = turnLeaves(turn, single),
    next = turn.direction > 0;
  return (
    <div ref={layerRef} className="turn-layer" aria-hidden="true">
      {!single && <TurnLeaf leaf={leaves.still} place={next ? "left" : "right"} single={single} />}
      <TurnLeaf leaf={leaves.under} place={next || single ? "right" : "left"} single={single} />
      <TurnLeaf leafRef={frontRef} leaf={leaves.front} place={next || single ? "right" : "left"} single={single} />
      <canvas ref={underRef} className="turn-shade" />
      <TurnLeaf
        leafRef={backRef}
        leaf={leaves.back}
        place="flap"
        single={single}
        paper={leaves.front.page?.paperColor || "#fffdf7"}
      />
      <canvas ref={overRef} className="turn-shade" />
    </div>
  );
}
