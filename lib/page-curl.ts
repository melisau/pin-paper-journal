/**
 * Geometry of a paper page being turned by hand. Pure maths, no DOM, so web tests
 * cover it and the phone app (mobile/lib/features/journal/page_curl.dart) can follow
 * the same rules.
 *
 * Leaf space: x runs from the spine (0) to the free edge (w), y runs down (0…h).
 * `grip` is the point of the free edge being held, `point` is where it is now.
 */
export type Point = { x: number; y: number };
/** 1 turns the right leaf to the left (next), -1 turns the left leaf to the right (previous). */
export type TurnSide = 1 | -1;

export type Fold = {
  /** Unit vector across the crease, pointing at the lifted part. */
  normal: Point;
  /** A point on the crease. */
  middle: Point;
  /** How far the lifted part reaches from the crease. */
  depth: number;
  /** The part of the sheet that has left its place. */
  lifted: Point[];
  /** The part of the sheet that still lies flat. */
  flat: Point[];
  /** Where the lifted part lies now, showing the back of the sheet. */
  flap: Point[];
  mirror: (point: Point) => Point;
};

export const PAGE_CORNER_RADIUS = 10;

const distance = (a: Point, b: Point) => Math.hypot(a.x - b.x, a.y - b.y);

/** Paper does not stretch: the held point stays as close to both ends of the spine as it was. */
export function holdOnPaper(point: Point, grip: Point, h: number): Point {
  let held = { ...point };
  for (let step = 0; step < 24; step += 1) {
    let moved = 0;
    for (const y of [0, h]) {
      const end = { x: 0, y },
        reach = distance(grip, end),
        now = distance(held, end);
      if (now <= reach) continue;
      moved = Math.max(moved, now - reach);
      held = { x: (held.x * reach) / now, y: y + ((held.y - y) * reach) / now };
    }
    if (moved < 0.05) break;
  }
  return held;
}

/** The part of a convex polygon on one side of the crease. */
function cut(polygon: Point[], middle: Point, normal: Point, sign: 1 | -1) {
  const side = (p: Point) => ((p.x - middle.x) * normal.x + (p.y - middle.y) * normal.y) * sign;
  const out: Point[] = [];
  polygon.forEach((a, index) => {
    const b = polygon[(index + 1) % polygon.length],
      sa = side(a),
      sb = side(b);
    if (sa >= 0) out.push(a);
    if (sa * sb < 0) {
      const t = sa / (sa - sb);
      out.push({ x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t });
    }
  });
  return out;
}

/** Outline of the sheet; the two outer corners are round. */
function sheet(w: number, h: number, radius: number) {
  const outline: Point[] = [{ x: 0, y: 0 }];
  for (const [y, start] of [
    [radius, -Math.PI / 2],
    [h - radius, 0],
  ])
    for (let step = 0; step <= 6; step += 1) {
      const angle = start + (step * Math.PI) / 12;
      outline.push({ x: w - radius + radius * Math.cos(angle), y: y + radius * Math.sin(angle) });
    }
  outline.push({ x: 0, y: h });
  return outline;
}

/** The fold that brings `grip` to `point`, or null while the page lies flat. */
export function foldPage(point: Point, grip: Point, w: number, h: number, radius = PAGE_CORNER_RADIUS): Fold | null {
  const pulled = distance(grip, point);
  if (pulled < 0.5) return null;
  const normal = { x: (grip.x - point.x) / pulled, y: (grip.y - point.y) / pulled },
    middle = { x: (grip.x + point.x) / 2, y: (grip.y + point.y) / 2 };
  const mirror = (p: Point) => {
    const k = 2 * ((p.x - middle.x) * normal.x + (p.y - middle.y) * normal.y);
    return { x: p.x - k * normal.x, y: p.y - k * normal.y };
  };
  const outline = sheet(w, h, radius),
    lifted = cut(outline, middle, normal, 1);
  return { normal, middle, depth: pulled / 2, lifted, flat: cut(outline, middle, normal, -1), flap: lifted.map(mirror), mirror };
}

/** CSS `matrix()` values that lay the back page (measured from its own top left) on the flap. */
export function backPageMatrix(fold: Fold, w: number, side: TurnSide, spineX: number) {
  const at = (u: number, v: number) => {
    const p = fold.mirror({ x: side > 0 ? w - u : u, y: v });
    return { x: spineX + side * p.x, y: p.y };
  };
  const origin = at(0, 0),
    across = at(1, 0),
    down = at(0, 1);
  return [across.x - origin.x, across.y - origin.y, down.x - origin.x, down.y - origin.y, origin.x, origin.y] as const;
}

/** Where the held point is after a share (0…1) of a turn the app makes by itself. */
export function turnPath(share: number, grip: Point, w: number, h: number, lift = h * 0.16): Point {
  const angle = Math.PI * share;
  return { x: w * Math.cos(angle), y: grip.y + (grip.y > h / 2 ? -1 : 1) * lift * Math.sin(angle) };
}

/** A press this close to the outer edge may turn the page. */
export function turnZone(pageWidth: number) {
  return Math.min(56, Math.max(28, pageWidth * 0.085));
}

type Shade = Pick<
  CanvasRenderingContext2D,
  "save" | "restore" | "beginPath" | "moveTo" | "lineTo" | "closePath" | "clip" | "fill" | "stroke" | "createLinearGradient"
> & { fillStyle: unknown; strokeStyle: unknown; lineWidth: number; lineJoin: CanvasLineJoin };

/** Light and shadow of the curl: `under` lies below the flap, `over` on top of it. */
export function paintCurl(under: Shade, over: Shade, fold: Fold, w: number, side: TurnSide, spineX: number) {
  const trace = (context: Shade, polygon: Point[]) => {
    context.beginPath();
    polygon.forEach((p, index) =>
      index ? context.lineTo(spineX + side * p.x, p.y) : context.moveTo(spineX + side * p.x, p.y),
    );
    context.closePath();
  };
  const reach = Math.min(fold.depth * 1.05, w * 0.26),
    // The shadow fades while the page comes to rest on the other side.
    strength = Math.max(0.12, Math.min(1, (w - fold.depth) / (w * 0.35)));
  const across = (context: Shade, length: number, stops: [number, string, number][]) => {
    const x = spineX + side * fold.middle.x,
      gradient = context.createLinearGradient(
        x,
        fold.middle.y,
        x + side * fold.normal.x * length,
        fold.middle.y + fold.normal.y * length,
      );
    for (const [offset, rgb, alpha] of stops) gradient.addColorStop(offset, `rgba(${rgb},${(alpha * strength).toFixed(3)})`);
    return gradient;
  };
  const shadow = "38,24,16",
    light = "255,252,244";

  // The page that comes into view lies in the shade of the curl.
  under.save();
  trace(under, fold.lifted);
  under.fillStyle = across(under, reach * 1.35, [
    [0, shadow, 0.5],
    [0.25, shadow, 0.24],
    [0.6, shadow, 0.08],
    [1, shadow, 0],
  ]);
  under.fill();
  // A soft shadow around the flap: a few wide, faint strokes are cheaper than a blur on phones.
  under.lineJoin = "round";
  under.strokeStyle = `rgba(${shadow},${(0.026 * strength).toFixed(3)})`;
  const spread = Math.min(26, 6 + fold.depth * 0.12);
  trace(under, fold.flap);
  for (let step = 12; step >= 1; step -= 1) {
    under.lineWidth = (spread * step) / 6;
    under.stroke();
  }
  under.restore();

  // The roll itself: dark at the bend, a band of light where the paper faces the lamp, then flat.
  over.save();
  trace(over, fold.flap);
  over.fillStyle = across(over, -reach, [
    [0, shadow, 0.42],
    [0.07, shadow, 0.2],
    [0.22, shadow, 0.03],
    [0.38, light, 0.32],
    [0.52, light, 0.13],
    [0.72, shadow, 0.07],
    [1, shadow, 0.035],
  ]);
  over.fill();
  over.lineWidth = 0.8;
  over.strokeStyle = `rgba(${light},${(0.55 * strength).toFixed(3)})`;
  over.stroke();
  over.restore();
}
