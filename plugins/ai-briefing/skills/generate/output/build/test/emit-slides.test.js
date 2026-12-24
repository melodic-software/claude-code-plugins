import assert from "node:assert/strict";
import test from "node:test";

import { emitSlides } from "../lib/emit-slides.js";

const ctx = { meetingNumber: 7, date: "2026-05-08", window: "w", org: "Org" };
const item = (headline, date = null) => ({ headline, body: `${headline} body`, urls: [], date });
const emit = (buckets) => emitSlides({ buckets }, ctx);
const inSection = (slides, section) => slides.filter((s) => s.section === section);
const titles = (slide) => slide.bullets.map((b) => b.title);

test("bucket headings and their aliases map to one section each", () => {
  const cases = {
    Anthropic: "anthropic",
    xAI: "xai",
    Grok: "xai",
    Llama: "meta",
    Robotics: "real-world",
    "Real world AI": "real-world",
    "GPU supply": "compute",
    "Compute & Infrastructure": "compute",
    Lawsuits: "legal",
    "Google trial": "legal",
    "Meta GPU": "meta",
    Extras: "extras",
  };
  for (const [heading, section] of Object.entries(cases)) {
    const news = emit({ [heading]: { HIGH: [item("a")] } }).filter(
      (s) => s.parentSection === "news" && s.type === "news",
    );
    assert.deepEqual(
      news.map((s) => s.section),
      [section],
      heading,
    );
  }
  assert.equal(
    emit({ Unrelated: { HIGH: [item("a")] } }).some((s) => s.type === "news"),
    false,
  );
});

test("an EXTRAS heading and its Robotics tiers stay in the extras section", () => {
  const tiers = {
    "Robotics HIGH": [item("h")],
    "Robotics MED": [item("m")],
    "Robotics LOW": [item("l")],
  };
  for (const heading of [
    "EXTRAS",
    "EXTRAS — Robotics",
    "EXTRAS (Robotics, science, and novel applications)",
  ]) {
    const extras = inSection(emit({ [heading]: tiers }), "extras");
    assert.deepEqual(
      extras.map((s) => [s.tier, ...titles(s)]),
      [
        ["high", "h"],
        ["med", "m"],
        ["low", "l"],
      ],
      heading,
    );
  }
});

test("tiers are sorted newest first with undated items leading", () => {
  const slides = emit({
    OpenAI: {
      HIGH: [item("none"), item("old", 1), item("new", 2)],
      LOW: [item("l-old", 1), item("l-new", 2)],
    },
    "Dev Tools": {
      "Claude Code — v2": [item("d-old", 1), item("d-new", 2)],
      _items: [item("loose")],
    },
    "Breaking & Deprecated": { _items: [item("b-old", 1), item("b-new", 2)] },
  });
  const [high, low] = inSection(slides, "openai");
  assert.deepEqual(titles(high), ["none", "new", "old"]);
  assert.deepEqual(titles(low), ["l-new", "l-old"]);
  const devtools = inSection(slides, "devtools");
  assert.equal(devtools.length, 1);
  assert.deepEqual(titles(devtools[0]), ["d-new", "d-old"]);
  assert.equal(devtools[0].subtitle, "v2");
  assert.deepEqual(titles(inSection(slides, "breaking")[0]), ["b-new", "b-old"]);
});

test("authored patterns and pace items become patterns slides", () => {
  const slides = emit({ Patterns: { _items: [item("p")] }, Pace: { _items: [item("q")] } });
  assert.deepEqual(inSection(slides, "patterns"), [
    {
      type: "patterns",
      title: "Notable patterns this window",
      subtitle: "Synthesis & themes",
      items: [{ title: "p", body: "p body" }],
      section: "patterns",
      parentSection: "news",
    },
  ]);
  assert.deepEqual(inSection(slides, "pace"), [
    {
      type: "patterns",
      title: "Pace this window",
      subtitle: "Vendor cadence at a glance",
      items: [{ title: "q", body: "q body" }],
      section: "pace",
      parentSection: "news",
    },
  ]);
});

test("patterns are synthesized from provider buckets only", () => {
  const tier = () => ({ HIGH: [item("a")] });
  const special = {
    "Dev Tools": { Cursor: [item("c")] },
    Trends: tier(),
    Pace: { _items: [item("q")] },
  };
  assert.equal(
    inSection(emit({ OpenAI: tier(), Compute: tier(), ...special }), "patterns").length,
    0,
  );
  assert.equal(
    inSection(emit({ OpenAI: tier(), Google: tier(), Cursor: tier() }), "patterns").length,
    0,
  );

  const [slide] = inSection(
    emit({ OpenAI: tier(), Compute: tier(), Legal: tier(), ...special }),
    "patterns",
  );
  assert.deepEqual(
    slide.items.map((i) => i.title),
    ["Multi-bucket activity", "Compute as bottleneck", "Legal pressure"],
  );
  assert.match(slide.items[0].body, /^3 buckets /);
});
