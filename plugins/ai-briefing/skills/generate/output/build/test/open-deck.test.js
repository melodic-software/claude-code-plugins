import assert from "node:assert/strict";
import test from "node:test";

import { openDeck } from "../lib/open-deck.js";

function fakePage() {
  const calls = [];
  return {
    calls,
    async route(pattern, handler) {
      calls.push("route");
      this.pattern = pattern;
      this.handler = handler;
    },
    async goto(url, options) {
      calls.push(["goto", url, options]);
    },
    async waitForSelector(selector) {
      calls.push(["wait", selector]);
    },
    async evaluate(_fn, arg) {
      calls.push(["evaluate", arg]);
    },
  };
}

test("openDeck blocks the network before loading, then settles the render", async () => {
  const page = fakePage();
  const seen = [];
  await openDeck(page, "file:///deck.html?print=1", { onExternalRequest: (u) => seen.push(u) });

  assert.deepEqual(page.calls, [
    "route",
    ["goto", "file:///deck.html?print=1", { waitUntil: "load" }],
    ["wait", "main#deck"],
    ["evaluate", undefined],
  ]);
  assert.match("https://cdn.example/x", page.pattern);
  assert.doesNotMatch("file:///deck.html", page.pattern);

  const aborted = [];
  await page.handler({
    request: () => ({ url: () => "https://cdn.example/x" }),
    abort: async (reason) => {
      aborted.push(reason);
    },
  });
  assert.deepEqual(seen, ["https://cdn.example/x"]);
  assert.deepEqual(aborted, ["blockedbyclient"]);
});

test("openDeck applies zoom before settling", async () => {
  const page = fakePage();
  await openDeck(page, "file:///deck.html", { zoom: 1.5 });
  assert.deepEqual(page.calls.slice(3), [
    ["evaluate", 1.5],
    ["evaluate", undefined],
  ]);
});
