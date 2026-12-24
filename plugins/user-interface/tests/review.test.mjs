import { strict as assert } from "node:assert";
import { spawnSync } from "node:child_process";
import { copyFileSync, mkdirSync, mkdtempSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, describe, test } from "node:test";
import { fileURLToPath } from "node:url";

const TESTS = dirname(fileURLToPath(import.meta.url));
const REVIEW = join(TESTS, "../skills/write-css/scripts/review.mjs");
const FIX = join(TESTS, "fixtures/review");
const at = (name) => join(FIX, name);

function review(args) {
  const r = spawnSync(process.execPath, [REVIEW, ...args], { encoding: "utf8" });
  const sections = {};
  let current = null;
  for (const line of r.stdout.split("\n")) {
    if (line.startsWith("## ")) sections[(current = line.slice(3).trim())] = [];
    else if (current && line.trim()) sections[current].push(line);
  }
  return { status: r.status, stdout: r.stdout, stderr: r.stderr, sections };
}
const hits = (entries, file) =>
  entries
    .filter((entry) => entry.startsWith(`${file}:`))
    .map((entry) => entry.slice(file.length + 1).match(/^(\d+) \[([\w-]+)\]/))
    .map(([, line, rule]) => `${line} ${rule}`)
    .sort();

describe("findings", () => {
  test("each upstream rule is reported once under its rule id, and the run exits 1", () => {
    const file = at("all-rules.css");
    const r = review(["--config", "{}", file]);
    assert.equal(r.status, 1, r.stderr);
    assert.deepEqual(Object.keys(r.sections), ["Findings", "Suppressed", "Judgment"]);
    assert.deepEqual(
      hits(r.sections.Findings, file),
      [
        "13 duration",
        "13 motion",
        "2 hover",
        "3 logical",
        "6 outline",
        "7 ease-in",
        "8 color",
        "9 transition-all",
      ].sort(),
    );
    assert.ok(
      r.sections.Findings.includes(
        `${file}:3 [logical] \`margin-left\` is physical. Write \`margin-inline-start\`.`,
      ),
    );
    assert.deepEqual(hits(r.sections.Suppressed, file), []);
  });

  test("an HTML file is checked through its <style> block", () => {
    const file = at("page.html");
    const r = review(["--config", "{}", file]);
    assert.equal(r.status, 1, r.stderr);
    assert.deepEqual(hits(r.sections.Findings, file), ["5 hover", "6 logical"]);
  });

  test("an uppercase .CSS suffix is read as CSS", () => {
    const file = at("UPPER.CSS");
    const r = review(["--config", "{}", file]);
    assert.equal(r.status, 1, r.stderr);
    assert.deepEqual(hits(r.sections.Findings, file), ["2 color"]);
  });

  test("a clean file exits 0 with no findings", () => {
    const r = review(["--config", "{}", at("clean.css")]);
    assert.equal(r.status, 0, r.stderr);
    assert.deepEqual(hits(r.sections.Findings, at("clean.css")), []);
  });

  test("a file with no <style> block is not checked, is named under Judgment, and exits 0", () => {
    const file = at("no-style.html");
    const r = review(["--config", "{}", file]);
    assert.equal(r.status, 0, r.stderr);
    assert.deepEqual(hits(r.sections.Findings, file), []);
    assert.ok(
      r.sections.Judgment.some((line) => line.includes(file) && /no <style> block/.test(line)),
    );
  });

  test("Judgment names the checks no linter makes", () => {
    const { sections } = review(["--config", "{}", at("clean.css")]);
    const text = sections.Judgment.join("\n");
    assert.match(text, /:active/);
    assert.match(text, /clamp\(\)/);
    assert.match(text, /overflow: hidden/);
  });

  test("a glob expands to the files it matches", () => {
    const r = review(["--config", "{}", join(FIX, "*.css")]);
    assert.equal(r.status, 1, r.stderr);
    assert.deepEqual(hits(r.sections.Findings, at("all-rules.css")).length, 8);
    assert.deepEqual(hits(r.sections.Findings, at("clean.css")), []);
  });
});

describe("suppression", () => {
  test("a rule in css.rules.disable moves its finding to Suppressed with the config reason", () => {
    const file = at("all-rules.css");
    const r = review([
      "--config",
      JSON.stringify({ css: { rules: { disable: ["color"] } } }),
      file,
    ]);
    assert.equal(r.status, 1, r.stderr);
    assert.ok(!hits(r.sections.Findings, file).includes("8 color"));
    assert.deepEqual(hits(r.sections.Suppressed, file), ["8 color"]);
    assert.match(r.sections.Suppressed[0], /— reason \(config: rules\.disable\)$/);
  });

  test("a config file in the resolver's output shape is read, and only suppressed findings exit 0", () => {
    const file = at("all-rules.css");
    const r = review(["--config", at("disable-all.json"), file]);
    assert.equal(r.status, 0, r.stderr);
    assert.deepEqual(hits(r.sections.Findings, file), []);
    assert.equal(hits(r.sections.Suppressed, file).length, 8);
  });
});

describe("duration ceiling", () => {
  const scratch = mkdtempSync(join(tmpdir(), "ui-review-duration-"));
  after(() => rmSync(scratch, { recursive: true, force: true }));
  const lower = JSON.stringify({
    css: { rules: { disable: [] } },
    animation: { duration_ms: { large: 200 } },
  });

  for (const [name, text, line] of [
    ["slow.css", ".menu {\n  color: oklch(50% 0.1 200);\n  transition: opacity 250ms;\n}\n", "3"],
    [
      "slow.html",
      "<p>hi</p>\n<style>\n  .menu {\n    transition-duration: 250ms;\n  }\n</style>\n",
      "4",
    ],
  ]) {
    test(`a caller's lower ceiling reports a 250ms transition the shipped 300ms allows (${name})`, () => {
      const file = join(scratch, name);
      writeFileSync(file, text);
      const shipped = review(["--config", "{}", file]);
      assert.equal(shipped.status, 0, shipped.stderr);
      const r = review(["--config", lower, file]);
      assert.equal(r.status, 1, r.stderr);
      assert.deepEqual(hits(r.sections.Findings, file), [`${line} duration`]);
      assert.match(r.sections.Findings[0], /250ms is over animation\.duration_ms\.large \(200ms\)/);
    });
  }
});

describe("usage and crash exit 2", () => {
  test("a missing path exits 2, not 1", () => {
    const r = review(["--config", "{}", at("does-not-exist.css")]);
    assert.equal(r.status, 2);
    assert.match(r.stderr, /does-not-exist\.css/);
  });

  test("a glob that matches nothing exits 2", () => {
    assert.equal(review(["--config", "{}", join(FIX, "*.scss")]).status, 2);
  });

  test("no path exits 2", () => {
    assert.equal(review(["--config", "{}"]).status, 2);
  });

  test("a --config that is neither JSON nor a readable file exits 2", () => {
    assert.equal(review(["--config", "{not json", at("clean.css")]).status, 2);
  });

  test("a path that cannot be read as a file exits 2 even beside a file with findings", () => {
    const r = review(["--config", "{}", at("all-rules.css"), FIX]);
    assert.equal(r.status, 2);
  });

  test("a vendored linter that fails to load exits 2, not 1", () => {
    const root = mkdtempSync(join(tmpdir(), "ui-review-novendor-"));
    try {
      mkdirSync(join(root, "scripts"));
      copyFileSync(REVIEW, join(root, "scripts/review.mjs"));
      const r = spawnSync(
        process.execPath,
        [join(root, "scripts/review.mjs"), "--config", "{}", at("clean.css")],
        {
          encoding: "utf8",
        },
      );
      assert.equal(r.status, 2, r.stderr);
      assert.match(r.stderr, /review\.mjs failed/);
    } finally {
      rmSync(root, { recursive: true, force: true });
    }
  });
});

describe("paths", () => {
  const scratch = mkdtempSync(join(tmpdir(), "ui-review-"));
  after(() => rmSync(scratch, { recursive: true, force: true }));
  writeFileSync(join(scratch, "a.css"), ".a {\n  color: #fff;\n}\n");
  mkdirSync(join(scratch, "sub.css"));
  writeFileSync(join(scratch, "weird[1].css"), ".w {\n  color: #000;\n}\n");

  test("a glob skips the directories it matches", () => {
    const r = review(["--config", "{}", join(scratch, "[as]*.css")]);
    assert.equal(r.status, 1, r.stderr);
    assert.deepEqual(hits(r.sections.Findings, join(scratch, "a.css")), ["2 color"]);
  });

  test("a file whose name holds glob characters is read as that file", () => {
    const file = join(scratch, "weird[1].css");
    const r = review(["--config", "{}", file]);
    assert.equal(r.status, 1, r.stderr);
    assert.deepEqual(hits(r.sections.Findings, file), ["2 color"]);
  });
});

test("review.mjs runs where starting a child process is denied", () => {
  const r = spawnSync(
    process.execPath,
    ["--permission", "--allow-fs-read=*", REVIEW, "--config", "{}", at("all-rules.css")],
    {
      encoding: "utf8",
    },
  );
  assert.equal(r.status, 1, r.stderr);
});
