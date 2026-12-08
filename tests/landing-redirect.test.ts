import { NextRequest } from "next/server";
import { describe, expect, it } from "vitest";
import { proxy } from "@/proxy";

const get = (path: string, headers: Record<string, string> = {}) => proxy(new NextRequest(`https://scraply.test${path}`, { headers }));

describe("landing country redirect", () => {
  it("sends visitors from Turkey from / to /tr", () => {
    const res = get("/", { "x-vercel-ip-country": "TR" });
    expect(res.status).toBe(307);
    expect(new URL(res.headers.get("location")!).pathname).toBe("/tr");
  });

  it("leaves other countries, missing geo data and in-site links alone", () => {
    expect(get("/").headers.get("location")).toBeNull();
    expect(get("/", { "x-vercel-ip-country": "US", "accept-language": "tr" }).headers.get("location")).toBeNull();
    expect(get("/", { "x-vercel-ip-country": "TR", "sec-fetch-site": "same-origin" }).headers.get("location")).toBeNull();
    expect(get("/tr", { "x-vercel-ip-country": "TR" }).headers.get("location")).toBeNull();
  });
});
