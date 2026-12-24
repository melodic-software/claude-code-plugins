import { mkdtempSync, readFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

import { afterEach, beforeEach, describe, expect, it, vi } from "vitest";

import {
  clearCapturedData,
  DEFAULT_VIDEO_PLAYER_SELECTOR,
  extractFrames,
  getCapturedData,
  getHlsUrl,
  getTranscript,
  hasHotmartPlayer,
  installInterceptors,
  isInterceptorsInstalled,
  preparePage,
  resetState,
} from "./hotmart.js";

function makeMockPage(url = "https://example.com") {
  const listeners = [];
  return {
    listeners,
    url: () => url,
    on: (event, handler) => {
      listeners.push({ event, handler });
    },
    async emit(event, payload) {
      for (const l of listeners.filter((x) => x.event === event)) {
        await l.handler(payload);
      }
    },
    evaluate: async () => false,
    frames: () => [],
  };
}

/**
 * Runs the evaluate callback the way Playwright does — serialized, with the
 * argument handed across the boundary — against a fake `document` whose only
 * matching selector is `presentSelector`.
 */
function makeDomPage(presentSelector) {
  return {
    evaluate: async (fn, arg) => {
      const detached = new Function("document", "arg", `return (${fn.toString()})(arg);`);
      const document = {
        querySelector: (s) => (s === presentSelector ? { tag: "div" } : null),
      };
      return detached(document, structuredClone(arg));
    },
  };
}

function makeDetectionPage(presentSelector, url = "https://example.com/lesson/1") {
  return { ...makeDomPage(presentSelector), url: () => url, frames: () => [] };
}

describe("hotmart player module", () => {
  beforeEach(() => {
    resetState();
  });

  describe("clearCapturedData", () => {
    it("should remove entry for a specific Page", () => {
      const page = makeMockPage("https://example.com/lesson/1");
      const data = getCapturedData();
      data.set(page, {
        hlsMasterUrl: "https://cdn.hotmart.com/master.m3u8",
        subtitleManifestBody: null,
      });
      expect(data.has(page)).toBe(true);

      clearCapturedData(page);
      expect(data.has(page)).toBe(false);
    });

    it("should not throw when the Page has no entry", () => {
      expect(() => clearCapturedData(makeMockPage("https://nonexistent.com"))).not.toThrow();
    });

    it("should not clear another Page on the same URL", () => {
      const lessonUrl = "https://example.com/lesson/1";
      const firstPage = makeMockPage(lessonUrl);
      const secondPage = makeMockPage(lessonUrl);
      const data = getCapturedData();
      data.set(firstPage, { hlsMasterUrl: "first", subtitleManifestBody: null });
      data.set(secondPage, { hlsMasterUrl: "second", subtitleManifestBody: null });

      clearCapturedData(secondPage);

      expect(data.has(firstPage)).toBe(true);
      expect(data.has(secondPage)).toBe(false);
      expect(getHlsUrl(firstPage)).toBe("first");
    });
  });

  describe("isInterceptorsInstalled", () => {
    it("should return false for a page that has not been set up", () => {
      expect(isInterceptorsInstalled(makeMockPage())).toBe(false);
    });

    it("should throw when no page is supplied", () => {
      expect(() => isInterceptorsInstalled()).toThrow(TypeError);
    });
  });

  describe("installInterceptors", () => {
    it("should mark the page as installed after first call", () => {
      const mockPage = makeMockPage();

      installInterceptors(mockPage, "eng");
      expect(isInterceptorsInstalled(mockPage)).toBe(true);
    });

    it("should not install twice on the same page (idempotent)", () => {
      const mockPage = makeMockPage();

      installInterceptors(mockPage, "eng");
      const firstCount = mockPage.listeners.length;
      installInterceptors(mockPage, "eng");
      expect(mockPage.listeners.length).toBe(firstCount);
    });

    it("should install on a second page in the same process", () => {
      const firstPage = makeMockPage("https://example.com/lesson/1");
      const secondPage = makeMockPage("https://example.com/lesson/2");

      installInterceptors(firstPage, "eng");
      installInterceptors(secondPage, "eng");

      expect(isInterceptorsInstalled(secondPage)).toBe(true);
      expect(secondPage.listeners.map((l) => l.event).sort()).toEqual(["request", "response"]);
      expect(secondPage.listeners.length).toBe(firstPage.listeners.length);
    });

    it("should capture the HLS master URL for a second page", async () => {
      const firstPage = makeMockPage("https://example.com/lesson/1");
      const secondPage = makeMockPage("https://example.com/lesson/2");
      const masterUrl = "https://cdn.hotmart.com/master-pkg-t-xyz.m3u8?token=abc";

      installInterceptors(firstPage, "eng");
      installInterceptors(secondPage, "eng");

      await secondPage.emit("request", { url: () => masterUrl });

      expect(getHlsUrl(secondPage)).toBe(masterUrl);
    });

    it("should keep each Page's HLS capture when both sit on the same URL", async () => {
      const lessonUrl = "https://example.com/lesson/1";
      const firstPage = makeMockPage(lessonUrl);
      const secondPage = makeMockPage(lessonUrl);
      const firstMaster = "https://cdn.hotmart.com/master-pkg-t-first.m3u8";
      const secondMaster = "https://cdn.hotmart.com/master-pkg-t-second.m3u8";

      installInterceptors(firstPage, "eng");
      installInterceptors(secondPage, "eng");

      await firstPage.emit("request", { url: () => firstMaster });
      await secondPage.emit("request", { url: () => secondMaster });

      expect(getHlsUrl(firstPage)).toBe(firstMaster);
      expect(getHlsUrl(secondPage)).toBe(secondMaster);
    });

    it("should not let a same-URL Page read another Page's HLS capture", async () => {
      const lessonUrl = "https://example.com/lesson/1";
      const firstPage = makeMockPage(lessonUrl);
      const secondPage = makeMockPage(lessonUrl);
      const firstMaster = "https://cdn.hotmart.com/master-pkg-t-first.m3u8";

      installInterceptors(firstPage, "eng");
      installInterceptors(secondPage, "eng");

      await firstPage.emit("request", { url: () => firstMaster });

      expect(getHlsUrl(firstPage)).toBe(firstMaster);
      expect(() => getHlsUrl(secondPage)).toThrow("No HLS master URL captured");
    });

    it("should keep each Page's subtitle capture when both sit on the same URL", async () => {
      const lessonUrl = "https://example.com/lesson/1";
      const firstPage = makeMockPage(lessonUrl);
      const secondPage = makeMockPage(lessonUrl);

      installInterceptors(firstPage, "eng");
      installInterceptors(secondPage, "eng");

      await firstPage.emit("response", {
        url: () => "https://cdn.hotmart.com/textstream_eng.m3u8",
        status: () => 200,
        text: async () => "manifest-first",
      });
      await secondPage.emit("response", {
        url: () => "https://cdn.hotmart.com/textstream_eng.m3u8",
        status: () => 200,
        text: async () => "manifest-second",
      });

      expect(getCapturedData().get(firstPage).subtitleManifestBody).toBe("manifest-first");
      expect(getCapturedData().get(secondPage).subtitleManifestBody).toBe("manifest-second");
    });
  });

  describe("resetState", () => {
    it("should clear captured data and forget installed pages", () => {
      const mockPage = makeMockPage("");
      getCapturedData().set(mockPage, { hlsMasterUrl: "x", subtitleManifestBody: null });
      installInterceptors(mockPage, "eng");

      expect(getCapturedData().has(mockPage)).toBe(true);
      expect(isInterceptorsInstalled(mockPage)).toBe(true);

      resetState();

      expect(getCapturedData().has(mockPage)).toBe(false);
      expect(isInterceptorsInstalled(mockPage)).toBe(false);
    });
  });

  describe("getHlsUrl", () => {
    it("should return the captured HLS master URL", () => {
      const testUrl = "https://example.com/lesson/1";
      const cdnBase = "https://cdn.hotmart.com/";
      const masterPath = "master-pkg-t-xyz.m3u8";
      const tokenQuery = "?token=abc";
      const hlsMasterUrl = `${cdnBase}${masterPath}${tokenQuery}`;
      const mockPage = { url: () => testUrl };
      getCapturedData().set(mockPage, {
        hlsMasterUrl,
        subtitleManifestBody: null,
      });

      expect(getHlsUrl(mockPage)).toBe(hlsMasterUrl);
    });

    it("should throw when no HLS URL captured", () => {
      const mockPage = { url: () => "https://example.com/no-data" };
      expect(() => getHlsUrl(mockPage)).toThrow("No HLS master URL captured");
    });
  });

  describe("getTranscript", () => {
    it("should not let a same-URL Page read another Page's subtitle capture", async () => {
      const lessonUrl = "https://example.com/lesson/1";
      const firstPage = makeMockPage(lessonUrl);
      const secondPage = makeMockPage(lessonUrl);
      getCapturedData().set(firstPage, {
        hlsMasterUrl: "https://cdn.hotmart.com/master-pkg-t-first.m3u8",
        subtitleManifestBody: "WEBVTT\n\n00:00:00.000 --> 00:00:01.000\nHello",
      });

      await expect(getTranscript(secondPage)).rejects.toThrow("No subtitle manifest captured");
    });

    it("should fetch segments only in the frame whose hostname is the Hotmart player host", async () => {
      const calls = [];
      const frame = (url) => ({
        url: () => url,
        evaluate: async (_fn, urls) => {
          calls.push(url);
          return urls.map(() => ({ ok: true, text: "WEBVTT\n\n00:00:00.000 --> 00:00:01.000\nHello\n" }));
        },
      });
      const lookalikes = [
        "https://example.com/embed?u=player.hotmart.com",
        "https://player.hotmart.com.example.com/embed",
        "https://example.com/player.hotmart.com/embed",
        "not a url",
      ];
      const page = { ...makeMockPage(), frames: () => lookalikes.map(frame) };
      getCapturedData().set(page, {
        hlsMasterUrl: null,
        subtitleManifestBody: "#EXTM3U\n#EXTINF:1.0,\nhttps://cdn.hotmart.com/seg0.webvtt\n#EXT-X-ENDLIST\n",
      });

      await expect(getTranscript(page)).rejects.toThrow("Hotmart iframe not found");
      expect(calls).toEqual([]);

      const player = "https://player.hotmart.com/embed/abc";
      const withPlayer = { ...makeMockPage(), frames: () => [...lookalikes, player].map(frame) };
      getCapturedData().set(withPlayer, getCapturedData().get(page));
      expect(await getTranscript(withPlayer)).toContain("Hello");
      expect(calls).toEqual([player]);
    });
  });

  describe("hasHotmartPlayer", () => {
    it("should return true when the default selector matches", async () => {
      expect(await hasHotmartPlayer(makeDomPage(DEFAULT_VIDEO_PLAYER_SELECTOR))).toBe(true);
    });

    it("should return false when the default selector does not match", async () => {
      expect(await hasHotmartPlayer(makeDomPage(".something-else"))).toBe(false);
    });

    it("should query the configured selector inside the browser context", async () => {
      const customSelector = ".custom-player-shell";

      expect(await hasHotmartPlayer(makeDomPage(customSelector), customSelector)).toBe(true);
    });

    it("should not fall back to the hardcoded literal when a selector is configured", async () => {
      expect(
        await hasHotmartPlayer(makeDomPage(DEFAULT_VIDEO_PLAYER_SELECTOR), ".custom-player-shell"),
      ).toBe(false);
    });

    it("should pass the selector as an evaluate argument, not a closure", async () => {
      let receivedArg;
      const mockPage = {
        evaluate: async (fn, arg) => {
          receivedArg = arg;
          expect(fn.toString()).not.toContain("custom-player-shell");
          return true;
        },
      };

      await hasHotmartPlayer(mockPage, ".custom-player-shell");

      expect(receivedArg).toBe(".custom-player-shell");
    });

    it("should return false on evaluate error", async () => {
      const mockPage = {
        evaluate: async () => {
          throw new Error("page crashed");
        },
      };
      expect(await hasHotmartPlayer(mockPage)).toBe(false);
    });
  });

  describe("preparePage selector threading", () => {
    it("should detect no video when the configured selector is absent", async () => {
      const page = makeDetectionPage(DEFAULT_VIDEO_PLAYER_SELECTOR);

      const result = await preparePage(page, "eng", 15000, ".skin-v2-player");

      expect(result).toEqual({ hasVideo: false, hotmartFrame: null });
    });

    it("should fail past detection when the configured selector matches", async () => {
      const page = makeDetectionPage(".skin-v2-player");

      await expect(preparePage(page, "eng", 15000, ".skin-v2-player")).rejects.toThrow(
        "iframe not accessible",
      );
    });

    it("should not clear another Page's capture when preparing a same-URL Page", async () => {
      const lessonUrl = "https://example.com/lesson/1";
      const firstPage = makeMockPage(lessonUrl);
      const firstMaster = "https://cdn.hotmart.com/master-pkg-t-first.m3u8";
      installInterceptors(firstPage, "eng");
      await firstPage.emit("request", { url: () => firstMaster });

      const secondPage = makeDetectionPage(DEFAULT_VIDEO_PLAYER_SELECTOR, lessonUrl);
      const result = await preparePage(secondPage, "eng", 15000, ".skin-v2-player");

      expect(result).toEqual({ hasVideo: false, hotmartFrame: null });
      expect(getHlsUrl(firstPage)).toBe(firstMaster);
    });

    it("should clear only this Page's capture at the start of preparePage", async () => {
      const lessonUrl = "https://example.com/lesson/1";
      const page = makeMockPage(lessonUrl);
      const otherPage = makeMockPage(lessonUrl);
      const pageMaster = "https://cdn.hotmart.com/master-pkg-t-page.m3u8";
      const otherMaster = "https://cdn.hotmart.com/master-pkg-t-other.m3u8";

      installInterceptors(page, "eng");
      installInterceptors(otherPage, "eng");
      await page.emit("request", { url: () => pageMaster });
      await otherPage.emit("request", { url: () => otherMaster });

      const result = await preparePage(page, "eng", 15000, ".skin-v2-player");

      expect(result).toEqual({ hasVideo: false, hotmartFrame: null });
      expect(() => getHlsUrl(page)).toThrow("No HLS master URL captured");
      expect(getHlsUrl(otherPage)).toBe(otherMaster);
    });
  });

  describe("extractFrames", () => {
    it("should seek at the configured intervalFps and record each frame's time", async () => {
      vi.spyOn(process.stdout, "write").mockReturnValue(true);
      const outputDir = mkdtempSync(join(tmpdir(), "hotmart-frames-"));
      const frame = {
        url: () => "https://player.hotmart.com/embed/abc",
        evaluate: async () => "data:image/png;base64,AAAA",
      };
      try {
        const page = { ...makeMockPage(), frames: () => [frame] };
        const result = await extractFrames(page, 100, outputDir, { intervalFps: "1/30" });

        expect(result.count).toBe(3);
        const times = JSON.parse(readFileSync(join(outputDir, "frame-times.json"), "utf8"));
        expect(Object.values(times).map((time) => time.timestampSec)).toEqual([30, 60, 90]);
      } finally {
        rmSync(outputDir, { recursive: true, force: true });
        vi.restoreAllMocks();
      }
    });
  });

  describe("preparePage HLS readers", () => {
    const master = "https://cdn.hotmart.com/master.m3u8?token=abc";
    const subtitles = "https://cdn.hotmart.com/textstream_eng.m3u8?token=abc";
    const manifest = "#EXTM3U\n#EXTINF:1.0,\nseg0.webvtt\n#EXT-X-ENDLIST\n";

    function makePlayerPage({ video, win = {} }) {
      const document = { querySelector: (s) => (s === "video" ? video : null) };
      const fetch = async () => ({ ok: true, text: async () => manifest });
      const frame = {
        url: () => "https://player.hotmart.com/embed/abc",
        waitForTimeout: async () => {},
        evaluate: async (fn, arg) =>
          new Function("document", "window", "fetch", "arg", `return (${fn.toString()})(arg);`)(
            document,
            win,
            fetch,
            arg,
          ),
      };
      return { ...makeMockPage(), evaluate: async () => true, frames: () => [frame] };
    }

    const vjsPlayer = {
      tech: () => ({
        vhs: {
          playlists: {
            master: {
              uri: master,
              mediaGroups: { SUBTITLES: { subs: { English: { language: "eng", uri: subtitles } } } },
            },
          },
        },
      }),
    };
    const hls = { url: master, subtitleTracks: [{ lang: "eng", url: subtitles }] };

    afterEach(() => vi.restoreAllMocks());

    it.each([
      ["video src", { video: { src: master } }, "sub=none, vjs=false", 0],
      ["Video.js", { video: { closest: () => ({ player: vjsPlayer }) } }, "sub=found, vjs=true", 1],
      ["hls.js", { video: { _hls: hls } }, "sub=found, vjs=false", 1],
      ["window scan", { video: {}, win: { p: { ...hls, destroy() {} } } }, "sub=found, vjs=false", 1],
    ])("should report and return the full URLs read from %s", async (_name, setup, log, segments) => {
      const write = vi.spyOn(process.stdout, "write").mockReturnValue(true);
      const video = { closest: () => null, ...setup.video };
      const page = makePlayerPage({ ...setup, video });

      const result = await preparePage(page, "eng", 15000);

      expect(write.mock.calls.join("")).toContain(`    HLS data: master=found, ${log}`);
      expect(result).toMatchObject({ hlsMasterUrl: master, subtitleSegments: segments });
      expect(getHlsUrl(page)).toBe(master);
    });

    it("should wait up to manifestTimeoutMs for the player to expose its HLS data", async () => {
      vi.spyOn(process.stdout, "write").mockReturnValue(true);
      const video = { closest: () => null };
      const page = makePlayerPage({ video });
      const [frame] = page.frames();
      let waitedMs = 0;
      frame.waitForTimeout = async (ms) => {
        waitedMs += ms;
        if (waitedMs > 4000) video._hls = hls;
      };

      expect(await preparePage(page, "eng", 1000)).toMatchObject({ hlsMasterUrl: null });
      expect(waitedMs).toBe(3000);
      waitedMs = 0;
      expect(await preparePage(page, "eng", 15000)).toMatchObject({ subtitleSegments: 1 });
    });

    it("should report none when no reader finds a URL", async () => {
      const write = vi.spyOn(process.stdout, "write").mockReturnValue(true);

      const result = await preparePage(makePlayerPage({ video: { closest: () => null } }), "eng", 15000);

      expect(write.mock.calls.join("")).toContain("HLS data: master=none, sub=none, vjs=false");
      expect(result).toMatchObject({ hlsMasterUrl: null, subtitleSegments: 0 });
    });
  });
});
