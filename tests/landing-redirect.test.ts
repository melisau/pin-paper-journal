import { NextRequest } from "next/server";
import { describe, expect, it } from "vitest";
import { proxy } from "@/proxy";

const get = (path: string, headers: Record<string, string> = {}) => proxy(new NextRequest(`https://scraply.test${path}`, { headers }));

describe("landing language redirect", () => {
  it("sends first-time Turkish browsers from / to /tr", () => {
    const res = get("/", { "accept-language": "tr-TR,tr;q=0.9,en;q=0.8" });
    expect(res.status).toBe(307);
    expect(new URL(res.headers.get("location")!).pathname).toBe("/tr");
  });

  it("leaves crawlers, other languages and in-site links alone", () => {
    expect(get("/").headers.get("location")).toBeNull();
    expect(get("/", { "accept-language": "en-US,en;q=0.9,tr;q=0.5" }).headers.get("location")).toBeNull();
    expect(get("/", { "accept-language": "tr", "sec-fetch-site": "same-origin" }).headers.get("location")).toBeNull();
    expect(get("/tr", { "accept-language": "tr" }).headers.get("location")).toBeNull();
  });
});
