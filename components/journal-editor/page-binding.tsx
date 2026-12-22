import { memo } from "react";
import { foldPage, type Point } from "@/lib/page-curl";

/** Cover edge, stacked page edges and ribbon around the open pages. Decoration only. */
export const PageBinding = memo(function PageBinding({ before, after }: { before: number; after: number }) {
  // The stack grows on the side that holds more pages, within a few pixels.
  const thickness = (pages: number) => 3 + Math.min(8, pages * 0.8) + "px";
  return (
    <div
      className="book-binding"
      aria-hidden="true"
      style={{ "--stack-left": thickness(before), "--stack-right": thickness(after) } as React.CSSProperties}
    >
      <span className="book-cover-edge" />
      <span className="book-stack book-stack-left" />
      <span className="book-stack book-stack-right" />
      <span className="book-stack book-stack-bottom" />
      <svg className="book-ribbon" viewBox="0 0 42 62">
        <path d="M2 0h13c1 20 8 38 21 53l-9-1-4 9C10 44 2 24 2 0z" fill="#b0404a" />
        <path d="M9 0h6c1 20 8 38 21 53l-9-1C15 38 9 20 9 0z" fill="#8e2f38" />
      </svg>
    </div>
  );
});

// The small curl of a resting page: the same fold as a real turn, on a 100 × 100 page.
const curl = foldPage({ x: 92.6, y: 93.8 }, { x: 100, y: 100 }, 100, 100, 1.8)!;
const outline = (polygon: Point[]) => polygon.map((p) => `${p.x.toFixed(2)},${p.y.toFixed(2)}`).join(" ");
const LIFTED = outline(curl.lifted),
  FLAP = outline(curl.flap),
  BEND = {
    x1: curl.middle.x,
    y1: curl.middle.y,
    x2: curl.middle.x - curl.normal.x * curl.depth,
    y2: curl.middle.y - curl.normal.y * curl.depth,
  };

/** A lifted corner that shows the page can be turned. Buttons in the top bar do the same for keyboards. */
export const PageCorner = memo(function PageCorner({
  side,
  paper,
  under,
  onTurn,
}: {
  side: "left" | "right";
  paper: string;
  under: string;
  onTurn: () => void;
}) {
  const id = "corner-bend-" + side;
  return (
    <span
      className={"page-corner page-corner-" + side}
      aria-hidden="true"
      onClick={(event) => {
        event.stopPropagation();
        onTurn();
      }}
    >
      <svg viewBox="89 89 11 11">
        <defs>
          <linearGradient id={id} gradientUnits="userSpaceOnUse" {...BEND}>
            <stop offset="0" stopColor="#26180f" stopOpacity=".42" />
            <stop offset=".25" stopColor="#26180f" stopOpacity=".08" />
            <stop offset=".5" stopColor="#fffcf4" stopOpacity=".4" />
            <stop offset="1" stopColor="#26180f" stopOpacity=".05" />
          </linearGradient>
        </defs>
        <polygon points={LIFTED} fill={under} />
        <polygon points={LIFTED} fill="#26180f" opacity=".22" />
        <polygon points={FLAP} fill="none" stroke="#26180f" strokeOpacity=".1" strokeWidth=".9" strokeLinejoin="round" />
        <polygon points={FLAP} fill={paper} />
        <polygon points={FLAP} fill={`url(#${id})`} />
      </svg>
    </span>
  );
});
