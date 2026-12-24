import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { after, test } from "node:test";
import { fileURLToPath } from "node:url";

import { deriveFinding, readSpine } from "./findings-artifact.mjs";

const HERE = dirname(fileURLToPath(import.meta.url));
const SCRIPT = join(HERE, "findings-artifact.mjs");
const PLUGIN = join(HERE, "..");
const dir = mkdtempSync(join(tmpdir(), "findings-artifact-"));
after(() => rmSync(dir, { recursive: true, force: true }));

const run = (args, input = "") =>
  spawnSync(process.execPath, [SCRIPT, ...args], { encoding: "utf8", input });
const put = (name, content) => {
  const path = join(dir, name);
  writeFileSync(path, content);
  return path;
};
const row = (id, layer, artifact, verdict = "RETIRE", status = "OPEN") =>
  `### ${id}\n\n- **Layer:** ${layer}\n- **Artifact:** ${artifact}\n- **Verdict:** ${verdict}\n- **Status:** ${status}\n\n- **Evidence:** prose\n`;
const doc = (...rows) =>
  `# Overengineering findings\n\n## Findings\n\n${rows.join("\n")}\n## Suppressed\n\n### not-a-finding\n`;
const A = "aaaaaaaaaaaaaaaa";
const B = "bbbbbbbbbbbbbbbb";
const C = "cccccccccccccccc";

const nightly = {
  check: "overengineering/audit/rule-ci-lanes",
  claim: "enforcement-item",
  sites: [{ surface: ".github/workflows/nightly.yml", locator: [".github/workflows/nightly.yml"] }],
};

test("id reproduces the documented suppression example", () => {
  const result = run(["id"], `${JSON.stringify(nightly)}\n`);
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(JSON.parse(result.stdout), {
    id: "230042849f499636",
    sites: [{ surface: ".github/workflows/nightly.yml", "anchor/v1": "0d5658b4" }],
  });
});

test("site order does not move the id, and a deeper locator does", () => {
  const other = { surface: "docs/a.md", locator: ["docs/a.md", "Rationale"] };
  const both = { ...nightly, sites: [nightly.sites[0], other] };
  assert.equal(
    deriveFinding(both).id,
    deriveFinding({ ...both, sites: [...both.sites].reverse() }).id,
  );
  const nested = {
    ...both,
    sites: [nightly.sites[0], { ...other, locator: ["docs/a.md", "Setup", "Rationale"] }],
  };
  assert.notEqual(deriveFinding(both).id, deriveFinding(nested).id);
});

test("id refuses a check outside the layer enum and a site with no locator", () => {
  for (const bad of [
    { ...nightly, check: "overengineering/audit/rule-ci" },
    { ...nightly, sites: [{ surface: "x" }] },
  ]) {
    const result = run(["id"], JSON.stringify(bad));
    assert.equal(result.status, 2);
    assert.equal(result.stdout, "");
  }
});

test("suppressions accepts the documented config and names an entry that does not hash to its key", () => {
  const config = readFileSync(join(PLUGIN, "reference/consumer-config.md"), "utf8").match(
    /^suppressions:\n(?: .*\n)+/m,
  )[0];
  const good = run(["suppressions", put("good.yaml", config)]);
  assert.equal(good.status, 0, good.stderr);
  assert.equal(good.stdout, "ok\t230042849f499636\n");
  const moved = run([
    "suppressions",
    put("moved.yaml", config.replace("nightly.yml", "weekly.yml")),
  ]);
  assert.equal(moved.status, 1);
  assert.match(moved.stderr, /230042849f499636: its constituents hash to [0-9a-f]{16}/);
  const noReason = run([
    "suppressions",
    put("no-reason.yaml", config.replace(/^ {4}reason:.*\n/m, "")),
  ]);
  assert.match(noReason.stderr, /missing or empty: reason/);
  assert.equal(run(["suppressions", put("none.yaml", "layers:\n  - ci-lanes\n")]).stdout, "");
});

test("spine prints the rows of the Findings section only", () => {
  const result = run([
    "spine",
    put("spine.md", doc(row(A, "vcs-hooks", ".githooks/pre-commit"), row(B, "ci-lanes", "x.yml"))),
  ]);
  assert.equal(result.status, 0, result.stderr);
  assert.equal(
    result.stdout,
    `${A}\tvcs-hooks\t.githooks/pre-commit\tRETIRE\tOPEN\n${B}\tci-lanes\tx.yml\tRETIRE\tOPEN\n`,
  );
});

test("spine sorts by the layer enum, then artifact, then id, and names a row out of order", () => {
  const { rows, problems } = readSpine(
    doc(row(A, "ci-lanes", "b.yml"), row(C, "ci-lanes", "a.yml"), row(B, "agent-hooks", "z")),
  );
  assert.deepEqual(
    rows.map((item) => item.id),
    [B, C, A],
  );
  assert.match(problems.join(), new RegExp(`${A}: out of order; ${B} belongs`));
});

test("spine names a missing field, an unknown value and a repeated id", () => {
  const broken = doc(
    row(A, "ci-lanes", "a").replace(/- \*\*Status.*\n/, ""),
    row(B, "lanes", "b"),
    row(B, "ci-lanes", "b"),
  );
  const result = run(["spine", put("broken.md", broken)]);
  assert.equal(result.status, 1);
  assert.match(result.stderr, /no Status line/);
  assert.match(result.stderr, /unknown layer lanes/);
  assert.match(result.stderr, /appears twice/);
});

test("diff reports new, closed, verdict and status moves, and nothing for an unchanged spine", () => {
  const before = put(
    "before.md",
    `---\ntype: overengineering-spine-baseline\n---\n\n${row(A, "ci-lanes", "a")}\n${row(B, "ci-lanes", "b")}`,
  );
  const now = put(
    "after.md",
    doc(row(B, "ci-lanes", "b", "KEEP", "ACCEPTED"), row(C, "ci-lanes", "c")),
  );
  const result = run(["diff", before, now]);
  assert.equal(result.status, 0, result.stderr);
  assert.deepEqual(result.stdout.trimEnd().split("\n"), [
    `verdict\t${B}\tci-lanes\tb\tRETIRE\tKEEP`,
    `status\t${B}\tci-lanes\tb\tOPEN\tACCEPTED`,
    `new\t${C}\tci-lanes\tc\tRETIRE\tOPEN`,
    `closed\t${A}\tci-lanes\ta\tRETIRE\tOPEN`,
  ]);
  assert.equal(run(["diff", before, before]).stdout, "");
});

test("the layer enum matches the contract's", () => {
  const contract = readFileSync(join(PLUGIN, "context/findings-artifact.md"), "utf8");
  const section = contract.slice(
    contract.indexOf("## Layer vocabulary"),
    contract.indexOf("The vocabulary is deliberately"),
  );
  const rows = [...section.matchAll(/`([a-z-]+)`/g)].map(([, layer], i) =>
    row(String(i).padStart(16, "0"), layer, "x"),
  );
  assert.equal(rows.length, 15);
  assert.deepEqual(readSpine(doc(...rows)).problems, []);
});

test("usage errors exit 2", () => {
  assert.equal(run([]).status, 2);
  assert.equal(run(["spine"]).status, 2);
  assert.equal(run(["spine", join(dir, "absent.md")]).status, 2);
  assert.equal(run(["--help"]).status, 0);
});
