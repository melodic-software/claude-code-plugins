import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";

import { describe, expect, it } from "vitest";

import { adapter as youtubeAdapter } from "../adapters/youtube.js";
import { parseVideoMetadata } from "../acquisition/video-metadata.js";
import {
  deduplicateHarvestedLinks,
  extractUrlsFromText,
  mergeHarvestedLinks,
  summarizeHeatmap,
} from "./harvest-links.js";

const FIXTURES_DIR = path.join(path.dirname(fileURLToPath(import.meta.url)), "fixtures");

/**
 * @param {string} name
 */
function loadFixture(name) {
  const raw = fs.readFileSync(path.join(FIXTURES_DIR, name), "utf8");
  return parseVideoMetadata(JSON.parse(raw));
}

describe("metadata harvest through the owning adapter", () => {
  it("tolerates null heatmap and harvests description + chapter links", () => {
    const metadata = loadFixture("null-heatmap.json");
    const heatmap = summarizeHeatmap(metadata.heatmap);
    expect(heatmap.present).toBe(false);

    const links = youtubeAdapter.harvestLinks(metadata);
    const urls = links.map((link) => link.url);
    expect(urls).toContain("https://example.com/docs");
    expect(urls).toContain("https://chapter.example.com");
    expect(links.find((l) => l.source === "chapter")?.timestampSec).toBe(0);
  });

  it("handles missing pinned comment without error", () => {
    const metadata = loadFixture("no-pinned-comment.json");
    const heatmap = summarizeHeatmap(metadata.heatmap);
    expect(heatmap.present).toBe(true);
    expect(heatmap.peakCount).toBe(3);

    const links = youtubeAdapter.harvestLinks(metadata);
    expect(links.some((l) => l.source === "pinned-comment")).toBe(false);
    expect(links.some((l) => l.url === "https://docs.example.com/guide")).toBe(true);
  });

  it("harvests pinned comment links when present", () => {
    const metadata = loadFixture("pinned-present.json");
    const links = youtubeAdapter.harvestLinks(metadata);

    const pinned = links.filter((l) => l.source === "pinned-comment");
    expect(pinned).toHaveLength(1);
    expect(pinned[0].url).toBe("https://pinned.example.com/resources");
    expect(links.some((l) => l.url === "https://main.example.com/repo")).toBe(true);
  });
});

describe("summarizeHeatmap", () => {
  it("counts the points of yt-dlp's heatmap list", () => {
    const heatmap = [
      { start_time: 0, end_time: 5, value: 1 },
      { start_time: 5, end_time: 10, value: 0.4 },
    ];
    expect(summarizeHeatmap(heatmap)).toEqual({ present: true, peakCount: 2 });
  });
});

describe("extractUrlsFromText", () => {
  it("strips trailing punctuation from URLs", () => {
    expect(extractUrlsFromText("Visit https://example.com/page).")).toEqual([
      "https://example.com/page",
    ]);
  });
});

describe("deduplicateHarvestedLinks", () => {
  it("keeps first occurrence per URL", () => {
    const unique = deduplicateHarvestedLinks([
      { url: "https://Example.com/A", source: "description" },
      { url: "https://example.com/A", source: "chapter" },
      { url: "https://example.com/a", source: "chapter" },
    ]);
    expect(unique.map((link) => link.url)).toEqual(["https://Example.com/A", "https://example.com/a"]);
    expect(unique[0].source).toBe("description");
  });
});

describe("mergeHarvestedLinks", () => {
  it("merges on-screen links with metadata links", () => {
    const merged = mergeHarvestedLinks(
      [{ url: "https://a.com", source: "description" }],
      [{ url: "https://b.com", source: "on-screen", timestampSec: 42 }],
    );
    expect(merged).toHaveLength(2);
    expect(merged.find((l) => l.source === "on-screen")?.timestampSec).toBe(42);
  });
});
