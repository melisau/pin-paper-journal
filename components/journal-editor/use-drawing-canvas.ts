"use client";

import { useEffect, useRef, type RefObject } from "react";
import { serializeDrawing } from "@/lib/drawing-storage";
import type { PenType } from "@/components/journal-editor/editor-defaults";

type Options = {
  pageRef: RefObject<HTMLDivElement | null>;
  /** Changing any of these re-measures the canvas and repaints the stored drawing. */
  active: boolean;
  bookId: string;
  pageIndex: number;
  drawingData: string;
  drawing: boolean;
  penColor: string;
  penType: PenType;
  fontSize: number;
  onDrawingChange: (data: string) => void;
  onError: (message: string) => void;
};

/** The page's drawing layer: canvas sizing, repainting saved strokes and pen input. */
export function useDrawingCanvas(options: Options) {
  const { pageRef, active, bookId, pageIndex, drawingData, drawing, penColor, penType, fontSize } = options;
  const canvasRef = useRef<HTMLCanvasElement>(null),
    painting = useRef(false),
    drawingPointer = useRef<number | null>(null),
    capturedDrawing = useRef<string | null>(null),
    lastDrawPoint = useRef<{ x: number; y: number } | null>(null),
    highlighterY = useRef<number | null>(null);

  useEffect(() => {
    if (!active) return;
    const c = canvasRef.current,
      p = pageRef.current;
    if (!c || !p) return;
    const resize = () => {
      const width = p.clientWidth,
        height = p.clientHeight,
        scale = window.devicePixelRatio || 1,
        pixelWidth = Math.round(width * scale),
        pixelHeight = Math.round(height * scale);
      if (c.width === pixelWidth && c.height === pixelHeight) return;
      const previous = document.createElement("canvas");
      previous.width = c.width;
      previous.height = c.height;
      previous.getContext("2d")?.drawImage(c, 0, 0);
      c.width = pixelWidth;
      c.height = pixelHeight;
      c.style.width = width + "px";
      c.style.height = height + "px";
      const ctx = c.getContext("2d");
      ctx?.setTransform(scale, 0, 0, scale, 0, 0);
      if (previous.width && previous.height)
        ctx?.drawImage(previous, 0, 0, previous.width, previous.height, 0, 0, width, height);
    };
    resize();
    window.addEventListener("resize", resize);
    return () => window.removeEventListener("resize", resize);
  }, [active, bookId, pageIndex, pageRef]);

  useEffect(() => {
    if (!active) return;
    const c = canvasRef.current,
      ctx = c?.getContext("2d");
    if (!c || !ctx) return;
    // The canvas already shows a drawing it just produced; repainting would flicker.
    if (capturedDrawing.current === drawingData) {
      capturedDrawing.current = null;
      return;
    }
    let cancelled = false;
    ctx.clearRect(0, 0, c.clientWidth, c.clientHeight);
    if (drawingData) {
      const image = new Image();
      image.onload = () => {
        if (!cancelled) {
          ctx.clearRect(0, 0, c.clientWidth, c.clientHeight);
          ctx.drawImage(image, 0, 0, c.clientWidth, c.clientHeight);
        }
      };
      image.src = drawingData;
    }
    return () => {
      cancelled = true;
    };
  }, [drawingData, active, bookId, pageIndex]);

  const configurePen = (ctx: CanvasRenderingContext2D) => {
    ctx.strokeStyle = penColor;
    ctx.lineWidth =
      penType === "fine"
        ? 2
        : penType === "pencil"
          ? 3
          : penType === "highlighter"
            ? Math.max(8, Math.min(13, fontSize * 0.65))
            : penType === "eraser"
              ? 22
              : 7;
    ctx.globalAlpha = penType === "highlighter" ? 0.12 : penType === "pencil" ? 0.62 : 1;
    ctx.globalCompositeOperation =
      penType === "eraser" ? "destination-out" : penType === "highlighter" ? "multiply" : "source-over";
    ctx.lineCap = penType === "highlighter" ? "butt" : "round";
    ctx.lineJoin = "round";
  };

  const draw = (e: React.PointerEvent<HTMLCanvasElement>) => {
    if (!painting.current || drawingPointer.current !== e.pointerId || !lastDrawPoint.current) return;
    const c = e.currentTarget,
      b = c.getBoundingClientRect(),
      ctx = c.getContext("2d");
    if (!ctx) return;
    const point = {
      x: e.clientX - b.left,
      y: penType === "highlighter" ? (highlighterY.current ?? e.clientY - b.top) : e.clientY - b.top,
    };
    configurePen(ctx);
    ctx.beginPath();
    ctx.moveTo(lastDrawPoint.current.x, lastDrawPoint.current.y);
    ctx.lineTo(point.x, point.y);
    ctx.stroke();
    lastDrawPoint.current = point;
  };

  const startDraw = (e: React.PointerEvent<HTMLCanvasElement>) => {
    if (!drawing || drawingPointer.current !== null || (e.pointerType === "mouse" && e.button !== 0)) return;
    const c = e.currentTarget,
      ctx = c.getContext("2d");
    if (!ctx) return;
    const b = c.getBoundingClientRect(),
      x = e.clientX - b.left,
      y = e.clientY - b.top;
    painting.current = true;
    drawingPointer.current = e.pointerId;
    highlighterY.current = penType === "highlighter" ? y : null;
    lastDrawPoint.current = { x, y };
    configurePen(ctx);
    ctx.beginPath();
    ctx.arc(x, y, Math.max(1, ctx.lineWidth / 2), 0, Math.PI * 2);
    ctx.fillStyle = penColor;
    ctx.fill();
    c.setPointerCapture(e.pointerId);
  };

  const finishDrawing = (e: React.PointerEvent<HTMLCanvasElement>) => {
    if (drawingPointer.current !== e.pointerId) return;
    drawingPointer.current = null;
    painting.current = false;
    lastDrawPoint.current = null;
    highlighterY.current = null;
    try {
      const data = serializeDrawing(e.currentTarget);
      capturedDrawing.current = data;
      options.onDrawingChange(data);
    } catch (error) {
      options.onError(error instanceof Error ? error.message : "The drawing could not be saved.");
    } finally {
      if (e.currentTarget.hasPointerCapture(e.pointerId)) e.currentTarget.releasePointerCapture(e.pointerId);
    }
  };

  const clearCanvas = () => {
    const c = canvasRef.current;
    c?.getContext("2d")?.clearRect(0, 0, c.width, c.height);
  };

  /** Call when another page is loaded so its drawing is always repainted. */
  const forgetCapturedDrawing = () => {
    capturedDrawing.current = null;
  };

  return { canvasRef, startDraw, draw, finishDrawing, clearCanvas, forgetCapturedDrawing };
}
