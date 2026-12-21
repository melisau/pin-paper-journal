import { VISION_CATEGORIES, type Photo, type VisionCategory, type VisionGoal } from "@/lib/journal-model";
import { JOURNAL_DESIGN_WIDTH, photoSizePercent } from "@/lib/journal-layout";

/** Most goal notes one board keeps; the encrypted page has a size limit. */
export const MAX_VISION_GOALS = 40;
export const MAX_VISION_GOAL_LENGTH = 80;

/** Kept for old pages and the mobile contract; goal notes now sit anywhere on the whole page. */
export const VISION_TEMPLATE_LAYOUT = { x: 6, y: 62, width: 88, height: 32 };
/** The part of the page the collage layouts fill, in page percent. Above the goal strip. */
const COLLAGE_AREA = { x: 6, y: 5, width: 88, height: 54 };
/** Pages are 7 wide by 10 tall, so a square photo's height in page-height percent is 0.7 × its width percent. */
const PAGE_ASPECT = 7 / 10;

export const CORK_PAPER = { pattern: "cork", paperColor: "#c99f73", textColor: "#3f2c20" } as const;

export const VISION_CATEGORY_DETAILS: Record<VisionCategory, { label: string; icon: string; color: string }> = {
  health: { label: "Health", icon: "🌿", color: "#cfe3c8" },
  career: { label: "Career", icon: "💼", color: "#d6e0ee" },
  travel: { label: "Travel", icon: "✈️", color: "#cfe7ea" },
  love: { label: "Love", icon: "💗", color: "#f4d3d6" },
  growth: { label: "Growth", icon: "🌱", color: "#e6ecc4" },
  home: { label: "Home", icon: "🏡", color: "#f1e1c8" },
  money: { label: "Money", icon: "🪙", color: "#f3e6b3" },
  fun: { label: "Fun", icon: "🎈", color: "#e4d8ef" },
};

/** Colours a goal note can take besides its life area's own colour. */
export const VISION_GOAL_COLORS = ["#cfe3c8", "#d6e0ee", "#cfe7ea", "#f4d3d6", "#e6ecc4", "#f1e1c8", "#f3e6b3", "#e4d8ef", "#ffffff", "#f7b7a3", "#b8d8f0", "#d9c2a3"];
export const DEFAULT_GOAL_WIDTH = 42;
const HEX_COLOR = /^#[0-9a-fA-F]{6}$/;

/** Where the index-th goal note sits until it is moved: two columns under the page title, then a shifted second lap. */
export function visionAutoSpot(index: number): { x: number; y: number } {
  const lap = Math.floor(index / 16);
  const slot = index % 16;
  return { x: 6 + (slot % 2) * 48 + lap * 3, y: 20 + Math.floor(slot / 2) * 9.5 + lap * 3 };
}

export function visionGoalSpot(goal: VisionGoal, index: number): { x: number; y: number } {
  return typeof goal.x === "number" && typeof goal.y === "number" ? { x: goal.x, y: goal.y } : visionAutoSpot(index);
}

export function visionGoalWidth(goal: VisionGoal): number {
  return typeof goal.width === "number" ? Math.min(90, Math.max(20, goal.width)) : DEFAULT_GOAL_WIDTH;
}

export function visionGoalColor(goal: VisionGoal): string {
  return goal.color && HEX_COLOR.test(goal.color) ? goal.color : (VISION_CATEGORY_DETAILS[goal.category] ?? VISION_CATEGORY_DETAILS.growth).color;
}

/** Pins every note where it shows now, so removing or editing one never shifts the others. */
export function pinVisionGoals(goals: VisionGoal[]): VisionGoal[] {
  return goals.map((goal, index) => ({ ...goal, ...visionGoalSpot(goal, index) }));
}

export const VISION_AFFIRMATIONS = ["dream big", "becoming me", "this is my year", "slow & steady", "say yes", "make it happen"];

export type CollageLayout = "grid" | "scatter" | "focus";

function isCategory(value: unknown): value is VisionCategory {
  return typeof value === "string" && (VISION_CATEGORIES as readonly string[]).includes(value);
}

/** Reads goal cards from stored, imported or migrated JSON and drops anything malformed. */
export function normalizeVisionGoals(value: unknown): VisionGoal[] {
  if (!Array.isArray(value)) return [];
  const goals: VisionGoal[] = [];
  for (const item of value) {
    if (!item || typeof item !== "object") continue;
    const goal = item as Partial<VisionGoal>;
    if (typeof goal.id !== "number" || !Number.isFinite(goal.id)) continue;
    goals.push({
      id: goal.id,
      category: isCategory(goal.category) ? goal.category : "growth",
      text: typeof goal.text === "string" ? goal.text.slice(0, MAX_VISION_GOAL_LENGTH) : "",
      done: goal.done === true,
      ...(typeof goal.x === "number" && typeof goal.y === "number" && Number.isFinite(goal.x) && Number.isFinite(goal.y) ? { x: goal.x, y: goal.y } : {}),
      ...(typeof goal.width === "number" && Number.isFinite(goal.width) ? { width: Math.min(90, Math.max(20, goal.width)) } : {}),
      ...(typeof goal.color === "string" && HEX_COLOR.test(goal.color) ? { color: goal.color } : {}),
    });
    if (goals.length === MAX_VISION_GOALS) break;
  }
  return goals;
}

export function addVisionGoal(goals: VisionGoal[], category: VisionCategory, id = Date.now()): VisionGoal[] {
  if (goals.length >= MAX_VISION_GOALS) return goals;
  const unique = goals.some((goal) => goal.id === id) ? Math.max(...goals.map((goal) => goal.id)) + 1 : id;
  return [...goals, { id: unique, category, text: "", done: false, ...visionAutoSpot(goals.length) }];
}

const round = (value: number) => Math.round(value * 10) / 10;
const sizeForPercent = (percent: number) => Math.round((percent / 100) * JOURNAL_DESIGN_WIDTH);

type Slot = { x: number; y: number; width: number; rotation: number };

function gridSlots(count: number): Slot[] {
  const columns = count <= 1 ? 1 : count <= 4 ? 2 : 3;
  const rows = Math.ceil(count / columns);
  const cellWidth = COLLAGE_AREA.width / columns;
  const cellHeight = COLLAGE_AREA.height / rows;
  // A square photo must fit its cell both ways, with a little air for the frame.
  const width = Math.min(cellWidth * 0.86, (cellHeight * 0.86) / PAGE_ASPECT);
  return Array.from({ length: count }, (_, index) => {
    const column = index % columns;
    const row = Math.floor(index / columns);
    return {
      x: COLLAGE_AREA.x + column * cellWidth + (cellWidth - width) / 2,
      y: COLLAGE_AREA.y + row * cellHeight + (cellHeight - width * PAGE_ASPECT) / 2,
      width,
      rotation: index % 2 ? 1.5 : -1.5,
    };
  });
}

const SCATTER: Slot[] = [
  { x: 7, y: 6, width: 32, rotation: -7 },
  { x: 54, y: 5, width: 34, rotation: 5 },
  { x: 32, y: 24, width: 30, rotation: -2 },
  { x: 6, y: 38, width: 28, rotation: 6 },
  { x: 63, y: 34, width: 28, rotation: -6 },
  { x: 36, y: 6, width: 22, rotation: 9 },
  { x: 30, y: 44, width: 24, rotation: 3 },
  { x: 74, y: 20, width: 20, rotation: 10 },
  { x: 4, y: 22, width: 20, rotation: -10 },
];

const FOCUS_RING: Slot[] = [
  { x: 6, y: 6, width: 24, rotation: -6 },
  { x: 70, y: 6, width: 24, rotation: 6 },
  { x: 6, y: 38, width: 24, rotation: 5 },
  { x: 70, y: 38, width: 24, rotation: -5 },
  { x: 38, y: 4, width: 20, rotation: 3 },
  { x: 40, y: 47, width: 20, rotation: -3 },
];

function slotsFor(layout: CollageLayout, count: number): Slot[] {
  if (layout === "grid") return gridSlots(count);
  const base = layout === "scatter" ? SCATTER : [{ x: 29, y: 13, width: 42, rotation: -2 }, ...FOCUS_RING];
  // More photos than slots: repeat the pattern with a small offset so nothing lands exactly on top of another.
  return Array.from({ length: count }, (_, index) => {
    const slot = base[index % base.length];
    const lap = Math.floor(index / base.length);
    return { ...slot, x: slot.x + lap * 3, y: slot.y + lap * 3, rotation: slot.rotation + lap * 4 };
  });
}

/**
 * Arranges the page's photos into a collage above the goal strip.
 * Locked photos stay exactly where they are; the rest keep their order and are stacked above them.
 */
export function arrangeCollage(photos: Photo[], layout: CollageLayout): Photo[] {
  const movable = photos.filter((photo) => !photo.locked);
  if (!movable.length) return photos;
  const slots = slotsFor(layout, movable.length);
  const lockedTop = Math.max(0, ...photos.filter((photo) => photo.locked).map((photo) => photo.z));
  const placed = new Map(
    movable.map((photo, index) => {
      const slot = slots[index];
      const size = sizeForPercent(slot.width);
      // Keep the whole photo on the page even after the size clamp in photoSizePercent.
      const width = photoSizePercent(size);
      const x = Math.max(0, Math.min(100 - width, slot.x));
      const y = Math.max(0, Math.min(100 - width * PAGE_ASPECT, slot.y));
      return [photo.id, { ...photo, x: round(x), y: round(y), size, rotation: slot.rotation, z: lockedTop + index + 1 }] as const;
    }),
  );
  return photos.map((photo) => placed.get(photo.id) ?? photo);
}
