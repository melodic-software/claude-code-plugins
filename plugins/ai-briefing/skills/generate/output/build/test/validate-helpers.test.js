import assert from "node:assert/strict";
import fs from "node:fs/promises";
import os from "node:os";
import path from "node:path";
import { describe, it } from "node:test";
import JSZip from "jszip";
import {
  checkHtmlLinks,
  checkUrlReachability,
  extractHtmlLinks,
} from "../lib/link-check.js";
import { countPptxSlides } from "../lib/validate-pptx.js";

describe("countPptxSlides", () => {
  it("counts only ppt/slides/slideN.xml entries in a PPTX archive", async () => {
    const dir = await fs.mkdtemp(path.join(os.tmpdir(), "pptx-count-"));
    try {
      const zip = new JSZip();
      zip.file("ppt/slides/slide1.xml", "<p:sld/>");
      zip.file("ppt/slides/slide2.xml", "<p:sld/>");
      zip.file("ppt/slides/slide10.xml", "<p:sld/>");
      zip.file("ppt/slides/_rels/slide1.xml.rels", "<Relationships/>");
      zip.file("ppt/slideLayouts/slideLayout1.xml", "<p:sldLayout/>");
      zip.file("ppt/slideMasters/slideMaster1.xml", "<p:sldMaster/>");
      const outPath = path.join(dir, "deck.pptx");
      await fs.writeFile(outPath, await zip.generateAsync({ type: "nodebuffer" }));

      assert.equal(await countPptxSlides(outPath), 3);
    } finally {
      await fs.rm(dir, { recursive: true, force: true });
    }
  });

  it("rejects corrupt archives", async () => {
    const dir = await fs.mkdtemp(path.join(os.tmpdir(), "pptx-bad-"));
    try {
      const badPath = path.join(dir, "corrupt.pptx");
      await fs.writeFile(badPath, Buffer.from("not a zip"));
      await assert.rejects(() => countPptxSlides(badPath));
    } finally {
      await fs.rm(dir, { recursive: true, force: true });
    }
  });
});

describe("extractHtmlLinks", () => {
  it("extracts unique href values from double- and single-quoted attributes", () => {
    const html = `
      <a href="https://example.com/a">A</a>
      <a href='https://example.com/b'>B</a>
      <a href="https://example.com/a">A dup</a>
      <a href="#section-1">Jump</a>
    `;
    assert.deepEqual(extractHtmlLinks(html), [
      "https://example.com/a",
      "https://example.com/b",
      "#section-1",
    ]);
  });

  it("decodes HTML character references before deduplicating", () => {
    const html = `
      <a href="https://example.com/item?id=1&amp;lang=en">Escaped</a>
      <a href="https://example.com/item?id=1&lang=en">Raw dup</a>
      <a href="https://example.com/q?a=1&#38;b=2&#x26;c=3">Numeric</a>
      <a href="https://example.com/ref?q=&amp;lt;">Single pass</a>
    `;
    assert.deepEqual(extractHtmlLinks(html), [
      "https://example.com/item?id=1&lang=en",
      "https://example.com/q?a=1&b=2&c=3",
      "https://example.com/ref?q=&lt;",
    ]);
  });
});

describe("checkUrlReachability", () => {
  it("reports OK, broken, HEAD->GET fallback, network failures, and skipped URLs", async () => {
    const calls = [];
    const fetchImpl = async (url, init) => {
      calls.push([init.method, url]);
      if (url === "https://ok.example/page") {
        return new Response(null, { status: 200 });
      }
      if (url === "https://get-only.example/page") {
        if (init.method === "HEAD") return new Response(null, { status: 405 });
        return new Response("ok", { status: 200 });
      }
      if (url === "https://broken.example/missing") {
        return new Response(null, { status: 404 });
      }
      throw new Error("network timeout");
    };

    const result = await checkUrlReachability(
      [
        "https://ok.example/page",
        "https://get-only.example/page",
        "https://broken.example/missing",
        "https://timeout.example/down",
        "https://x.com/example/status/1",
        "#local-anchor",
      ],
      {
        fetchImpl,
        shouldSkip: async (u) => new URL(u).hostname === "x.com",
        timeoutMs: 1000,
      },
    );

    assert.deepEqual(result.broken.sort(), [
      "https://broken.example/missing [404]",
      "https://timeout.example/down [0]",
    ]);
    assert.ok(!calls.some(([, u]) => new URL(u).hostname === "x.com"));
    assert.ok(
      calls.some(
        ([m, u]) => m === "HEAD" && u === "https://get-only.example/page",
      ),
    );
    assert.ok(
      calls.some(
        ([m, u]) => m === "GET" && u === "https://get-only.example/page",
      ),
    );
  });

  it("follows public redirects and skips redirects targeting blocked hosts", async () => {
    const visited = [];
    const fetchImpl = async (url) => {
      visited.push(url);
      if (url === "https://pub.example/go") {
        return new Response(null, {
          status: 302,
          headers: { location: "https://pub.example/final" },
        });
      }
      if (url === "https://pub.example/ssrf") {
        return new Response(null, {
          status: 302,
          headers: { location: "http://127.0.0.1/secret" },
        });
      }
      return new Response(null, { status: 200 });
    };

    const result = await checkUrlReachability(
      ["https://pub.example/go", "https://pub.example/ssrf"],
      {
        fetchImpl,
        shouldSkip: async (u) => new URL(u).hostname === "127.0.0.1",
        timeoutMs: 1000,
      },
    );

    assert.deepEqual(result.broken, []);
    const visitedSet = new Set(visited);
    assert.ok(visitedSet.has("https://pub.example/final"));
    assert.ok(!visitedSet.has("http://127.0.0.1/secret"));
  });

  it("checks links extracted from an HTML file via checkHtmlLinks", async () => {
    const dir = await fs.mkdtemp(path.join(os.tmpdir(), "html-links-"));
    try {
      const htmlPath = path.join(dir, "deck.html");
      await fs.writeFile(
        htmlPath,
        '<a href="https://good.example/?id=1&amp;lang=en">Good</a><a href="https://bad.example/">Bad</a>',
      );
      const fetched = [];
      const res = await checkHtmlLinks(htmlPath, {
        fetchImpl: async (url) => {
          fetched.push(url);
          return new Response(null, {
            status: url === "https://good.example/?id=1&lang=en" ? 200 : 500,
          });
        },
        shouldSkip: async () => false,
      });
      assert.deepEqual(res.broken, ["https://bad.example/ [500]"]);
      assert.ok(new Set(fetched).has("https://good.example/?id=1&lang=en"));
    } finally {
      await fs.rm(dir, { recursive: true, force: true });
    }
  });
});
