// test-scope: plugins/planning/*.md plugins/planning/*/evals.json plugins/architecture/*.md plugins/architecture/*/evals.json
// test-scope: plugins/review/skills/explain-change/*.md plugins/review/skills/explain-change/*/evals.json
// test-scope: plugins/visualization/skills/present/*.md plugins/visualization/skills/visualize/*.md
// test-scope: plugins/discovery/skills/blindspot/*.md plugins/discovery/skills/blindspot/*/evals.json
// test-scope: plugins/debugging/skills/debug/*.md plugins/education/skills/illustrate/*.md plugins/education/skills/teach/*.md
// test-scope: plugins/work-items/skills/morning-brief/*.md plugins/work-items/skills/triage/*.md plugins/adhd/skills/clarify/*.md
// test-scope: plugins/codebase-health/skills/audit/*.md plugins/ai-briefing/skills/generate/*.md
// test-scope: plugins/overengineering/skills/audit/*.md plugins/overengineering/skills/audit/*/evals.json
// test-scope: plugins/prototype/skills/explore-directions/*.md plugins/prototype/skills/explore-directions/*/evals.json
// test-scope: plugins/prototype/skills/pressure-test/*.md plugins/prototype/skills/pressure-test/*/evals.json
import assert from "node:assert/strict";
import { mkdirSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import path from "node:path";
import { after, describe, test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../lib/test-tmp.mjs";
import { MEDIUMS, PRODUCERS } from "../lib/view-registry.mjs";
import { listings, main, producerDir, readRegistry } from "./check-view-medium-lists.mjs";

const REPO = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");
const IDS = new Set(["terminal", "file", "artifact", "hosted"]);
const hits = (rel, text) => listings(rel, text, IDS).map((h) => `${h.line}:${h.ids.join(",")}`);

describe("readRegistry", () => {
  test("reads the ids lib/view-registry.mjs exports, without importing it", () => {
    const { mediums, producers } = readRegistry(
      readFileSync(path.join(REPO, "lib/view-registry.mjs"), "utf8"),
    );
    assert.deepEqual(mediums, Object.keys(MEDIUMS));
    assert.deepEqual(producers, Object.keys(PRODUCERS));
  });

  test("maps a plugin:skill producer to its skill and a bare id to its plugin", () => {
    assert.equal(producerDir("alpha:show"), "plugins/alpha/skills/show");
    assert.equal(producerDir("beta"), "plugins/beta");
  });
});

describe("listings", () => {
  test("flags two distinct backticked ids on one line", () => {
    assert.deepEqual(hits("SKILL.md", "Pick `terminal`, `file` or `artifact`."), [
      "1:terminal,file,artifact",
    ]);
  });

  test("passes one id, one id twice, and ids written as plain words", () => {
    assert.deepEqual(
      hits(
        "SKILL.md",
        "Set `file`.\nThe `file` medium writes a `file`.\nNo artifact surface, file writing useful.",
      ),
      [],
    );
  });

  test("passes a span that only contains an id", () => {
    assert.deepEqual(hits("SKILL.md", "Run `medium: file` or `terminal-ui`."), []);
  });

  test("reads evals.json one JSON string at a time", () => {
    const json = [
      '{"prompt": "visualize it (Fixture: the userConfig medium option is set to `artifact`.)",',
      ' "expected_output": "the team file\'s `file` wins over the configured `artifact`",',
      ' "expectations": ["Uses `file`", "Never `artifact`"]}',
    ].join("\n");
    assert.deepEqual(hits("evals/evals.json", json), ["2:file,artifact"]);
  });
});

const work = tempDir("view-medium-lists-");
after(() => rmSync(work, { recursive: true, force: true }));
let n = 0;

const REGISTRY = [
  "export const MEDIUMS = Object.freeze({",
  '  terminal: entry("terminal", false),',
  '  file: entry("file", false),',
  "});",
  "const producer = (producerId) => producerId;",
  'export const PRODUCERS = [producer("alpha:show"), producer("beta")];',
  "",
].join("\n");

function repo({ files = {}, exemptions, shared = [] }) {
  const root = path.join(work, `repo${++n}`);
  mkdirSync(path.join(root, "lib"), { recursive: true });
  mkdirSync(path.join(root, "scripts"), { recursive: true });
  writeFileSync(path.join(root, "lib/view-registry.mjs"), REGISTRY);
  writeFileSync(path.join(root, "scripts/shared-copies.txt"), `# header\n${shared.join("\n")}\n`);
  if (exemptions)
    writeFileSync(
      path.join(root, "scripts/view-medium-list-exemptions.txt"),
      `# header\n${exemptions.join("\n")}\n`,
    );
  for (const [rel, text] of Object.entries(files)) {
    mkdirSync(path.dirname(path.join(root, rel)), { recursive: true });
    writeFileSync(path.join(root, rel), text);
  }
  return root;
}

function gate(root) {
  const lines = { log: [], error: [] };
  const code = main(["--root", root], {
    log: (s) => lines.log.push(s),
    error: (s) => lines.error.push(s),
  });
  return { code, out: lines.log.join("\n"), err: lines.error.join("\n") };
}

const LIST = "Choose `terminal` or `file`.\n";
const SETUP =
  '{"evals": [{"prompt": "render it (Fixture: the medium option is set to `file`.)"}]}\n';

describe("main", () => {
  test("fails a producer's skill markdown that lists two medium ids", () => {
    const r = gate(repo({ files: { "plugins/alpha/skills/show/context/x.md": LIST } }));
    assert.equal(r.code, 1);
    assert.match(
      r.err,
      /plugins\/alpha\/skills\/show\/context\/x\.md:1: `terminal`, `file` \(producer alpha:show/,
    );
  });

  test("fails a list in a bare producer's plugin, outside its skills", () => {
    const r = gate(repo({ files: { "plugins/beta/reference/a.md": LIST } }));
    assert.equal(r.code, 1);
    assert.match(r.err, /producer beta lists media/);
  });

  test("passes a fixture prompt that names one medium as setup", () => {
    const r = gate(repo({ files: { "plugins/alpha/skills/show/evals/evals.json": SETUP } }));
    assert.equal(r.code, 0, r.err);
  });

  test("skips CHANGELOG.md, README.md, shared copies, other files and other skills", () => {
    const r = gate(
      repo({
        files: {
          "plugins/beta/CHANGELOG.md": LIST,
          "plugins/beta/README.md": LIST,
          "plugins/beta/reference/rendered-view.md": LIST,
          "plugins/beta/scripts/x.sh": LIST,
          "plugins/alpha/skills/other/SKILL.md": LIST,
        },
        shared: ["lib/rendered-view.md plugins/beta/reference/rendered-view.md"],
      }),
    );
    assert.equal(r.code, 0, r.err);
  });

  test("passes an exempt producer that still lists media", () => {
    const r = gate(
      repo({ files: { "plugins/beta/a.md": LIST }, exemptions: ["beta  # #12 beta slice"] }),
    );
    assert.equal(r.code, 0, r.err);
    assert.match(r.out, /1 producer\(s\) exempt/);
  });

  test("fails an exemption row for a clean producer", () => {
    const r = gate(
      repo({ files: { "plugins/beta/a.md": "Set `file`.\n" }, exemptions: ["beta  # #12"] }),
    );
    assert.equal(r.code, 1);
    assert.match(r.err, /"beta" lists no media any more; delete the row/);
  });

  test("fails an exemption row for a producer the registry does not hold", () => {
    const r = gate(repo({ exemptions: ["gamma  # #12"] }));
    assert.equal(r.code, 1);
    assert.match(r.err, /"gamma" is not a producer/);
  });

  test("fails an exemption row that cites no issue", () => {
    const r = gate(repo({ files: { "plugins/beta/a.md": LIST }, exemptions: ["beta  # slice"] }));
    assert.equal(r.code, 1);
    assert.match(r.err, /"beta" cites no issue/);
  });

  test("exits 2 when the registry yields no medium ids", () => {
    const root = repo({});
    writeFileSync(path.join(root, "lib/view-registry.mjs"), "export const PRODUCERS = {};\n");
    assert.equal(gate(root).code, 2);
  });

  test("passes the current tree with its exemption list", () => {
    const r = gate(REPO);
    assert.equal(r.code, 0, r.err);
  });
});
