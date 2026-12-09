// test-scope: plugins/improvement/scripts/filing-plan.mjs
import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, readFileSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import process from "node:process";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../../../lib/test-tmp.mjs";
import { fileFindings, ISSUE_TYPE, main, readGaps, readItems, summary, trustedShape, withoutSecurityDefects, withoutTrustedShapes } from "./file-findings.mjs";
import { forge, ISSUE } from "./forge.fixtures.mjs";

const ARCHITECTURE = "source: architecture-improve";
const IMPROVEMENT = "source: improvement-find";
const SOURCE_LABEL = ARCHITECTURE;
const item = (n, label = ARCHITECTURE) => ({ title: `Deepen module ${n}`, body: `Evidence: \`src/m${n}.mjs:1\`.\n\n## Done when\n\n- [ ] One seam.`, label });
const finding = (n) => ({ title: `Cache the slow step ${n}`, body: `Evidence: \`.github/workflows/ci.yml:${n}\`.\n\n## Done when\n\n- [ ] Faster.`, label: IMPROVEMENT });
const scansOf = (cap = 5, improvementCap = 5) => [
  { label: ARCHITECTURE, cap, room: cap, select: "verified Strong architecture candidates" },
  { label: IMPROVEMENT, cap: improvementCap, room: improvementCap, select: "every other candidate" },
];
const SCANS = scansOf();
const doc = (items) => JSON.stringify({ items });

test("check reads the opened findings, which open-lane-output writes read-only, and writes the kept items to CHECKED_FILE", async () => {
  const dir = tempDir("scan-architecture-check-");
  const opened = join(dir, "scan-in", "findings.json");
  const source = doc([item(1), { title: "t", body: "<!-- monitor-signal key=1 -->", label: IMPROVEMENT }]);
  mkdirSync(join(dir, "scan-in"), { mode: 0o700 });
  writeFileSync(opened, source, { mode: 0o444 });
  const checked = join(dir, "scan-checked", "findings.json");
  await main("check", { FINDINGS_FILE: opened, CHECKED_FILE: checked });
  assert.deepEqual(JSON.parse(readFileSync(checked, "utf8")).items.map((i) => i.title), ["Deepen module 1"]);
  assert.equal(readFileSync(opened, "utf8"), source, "the opened file is left as it was");
  await assert.rejects(() => main("check", { FINDINGS_FILE: opened, CHECKED_FILE: checked }), /EEXIST/, "a second check never overwrites the checked file");
  await assert.rejects(() => main("check", { FINDINGS_FILE: opened }), /CHECKED_FILE/);
});

test("every filing carries exactly one label, its scan entry's, and the Task type, and takes the number the create response names", async () => {
  const { call, posts } = forge();
  const result = await fileFindings({ items: [item(1), finding(1), item(2)], scans: SCANS, call, repository: "o/r" });
  assert.deepEqual(result.filed.map((issue) => [issue.number, issue.label]), [[ISSUE.number + 1, ARCHITECTURE], [ISSUE.number + 2, ARCHITECTURE], [ISSUE.number + 3, IMPROVEMENT]]);
  assert.deepEqual(posts.map((post) => [post.title, post.labels, post.type]), [
    ["Deepen module 1", [ARCHITECTURE], ISSUE_TYPE],
    ["Deepen module 2", [ARCHITECTURE], ISSUE_TYPE],
    ["Cache the slow step 1", [IMPROVEMENT], ISSUE_TYPE],
  ]);
});

test("an item under a label no scan entry names is skipped and never filed", async () => {
  const { call, posts, calls } = forge();
  const result = await fileFindings({ items: [{ ...item(1), label: "source: elsewhere" }], scans: SCANS, call, repository: "o/r" });
  assert.deepEqual([posts, calls, result.skipped.map((entry) => entry.why)], [[], [], ["label `source: elsewhere` is no scan entry in lanes.maintenance-scan-architecture.scans"]]);
});

test("an entry the gate left no room files nothing, even when its recount would find room", async () => {
  const { call, posts, calls } = forge();
  const scans = [{ ...SCANS[0], room: 0 }, SCANS[1]];
  const result = await fileFindings({ items: [item(1), finding(1)], scans, call, repository: "o/r" });
  assert.deepEqual(posts.map((post) => post.labels), [[IMPROVEMENT]]);
  assert.ok(!calls.some((entry) => String(entry).includes(encodeURIComponent(ARCHITECTURE))), "no read or write under the stopped entry's label");
  assert.deepEqual(result.skipped.map((entry) => entry.why), ["the gate left `source: architecture-improve` no room this run"]);
});

test("filing stops at the room left under the cap, counted again at filing time past the page's pull requests", async () => {
  const { call, posts } = forge({ open: 4 });
  const result = await fileFindings({ items: [item(1), item(2), item(3)], scans: SCANS, call, repository: "o/r" });
  assert.equal(posts.length, 1);
  assert.equal(result.skipped.length, 2);
  assert.match(result.skipped[0].why, /reached the cap of 5/);
});

test("each entry stops at its own cap: a full architecture entry still lets the improvement entry file", async () => {
  const { call, posts } = forge({ open: 4 });
  const result = await fileFindings({ items: [item(1), item(2), finding(1), finding(2)], scans: scansOf(4, 6), call, repository: "o/r" });
  assert.deepEqual(posts.map((post) => post.title), ["Cache the slow step 1", "Cache the slow step 2"], "four open fill the cap of 4 and leave two under the cap of 6");
  assert.deepEqual(result.skipped.map((entry) => entry.why), ["the open `source: architecture-improve` items reached the cap of 4", "the open `source: architecture-improve` items reached the cap of 4"]);
});

test("an item whose title an issue with the label already holds is skipped, whatever its case or spacing", async () => {
  const { call, posts } = forge({ filed: ["deepen  MODULE 1"] });
  const result = await fileFindings({ items: [item(1), item(2)], scans: SCANS, call, repository: "o/r" });
  assert.deepEqual(posts.map((post) => post.title), ["Deepen module 2"]);
  assert.match(result.skipped[0].why, /already carries/);
});

test("a missing label files nothing under it, since the lane never creates one, and the other entry still files", async () => {
  const { call, posts } = forge({ label: false });
  const result = await fileFindings({ items: [item(1)], scans: SCANS, call, repository: "o/r" });
  assert.deepEqual([posts.length, result.missing], [0, [ARCHITECTURE]]);
  const one = forge();
  const partial = async (method, path, body) => (path.includes(`/labels/${encodeURIComponent(ARCHITECTURE)}`) ? null : one.call(method, path, body));
  const mixed = await fileFindings({ items: [item(1), finding(1)], scans: SCANS, call: partial, repository: "o/r" });
  assert.deepEqual([one.posts.map((post) => post.labels[0]), mixed.missing], [[IMPROVEMENT], [ARCHITECTURE]]);
  assert.match(mixed.skipped[0].why, /does not exist and is never created/);
});

test("file goes red naming a missing label after filing every other entry's items", async () => {
  const dir = tempDir("scan-architecture-file-");
  const findings = join(dir, "findings.json");
  writeFileSync(findings, doc([item(1), finding(1)]));
  const one = forge();
  const call = async (method, path, body) => (path.includes(`/labels/${encodeURIComponent(ARCHITECTURE)}`) ? null : one.call(method, path, body));
  const log = console.log;
  const lines = [];
  console.log = (line) => lines.push(line);
  try {
    await assert.rejects(main("file", { FINDINGS_FILE: findings, SCANS: JSON.stringify(SCANS), REPOSITORY: "o/r" }, { call }), /label source: architecture-improve does not exist/);
  } finally {
    console.log = log;
  }
  assert.deepEqual(one.posts.map((post) => post.title), ["Cache the slow step 1"]);
  assert.ok(lines.includes("::notice::the scan filed 1 of 1 item(s) under source: improvement-find (cap 5 from lanes.maintenance-scan-architecture.scans)"), lines.join("\n"));
  await assert.rejects(main("file", { FINDINGS_FILE: findings, SCANS: "", REPOSITORY: "o/r" }, { call }), /SCANS/);
});

const FILING_PLAN = fileURLToPath(new URL("../../../plugins/improvement/scripts/filing-plan.mjs", import.meta.url));

test("the lane and /improvement:find's filing-plan command make the same filing decisions on the same items", async () => {
  for (const scenario of [{}, { open: 4 }, { open: 5 }, { filed: ["deepen  MODULE 2"] }, { open: 3, filed: ["Deepen module 1"] }]) {
    const lane = forge(scenario);
    const items = [item(1), item(2), item(3), item(1)];
    const result = await fileFindings({ items, scans: SCANS, call: lane.call, repository: "o/r" });
    const read = forge(scenario);
    const open = (await read.call("GET", "/repos/o/r/issues?state=open&per_page=100")).filter((entry) => !entry.pull_request).length;
    const existingTitles = (await read.call("GET", "/repos/o/r/issues?state=all&per_page=100")).map((entry) => entry.title);
    const request = { label: SOURCE_LABEL, labelExists: true, team: 5, open, existingTitles, candidates: items.map((entry) => entry.title) };
    const find = JSON.parse(execFileSync(process.execPath, [FILING_PLAN], { input: JSON.stringify(request), encoding: "utf8" }));
    const label = JSON.stringify(scenario);
    assert.deepEqual(result.filed.map((issue) => issue.title), find.file.map((index) => items[index].title), label);
    assert.deepEqual(result.skipped, find.skipped, label);
  }
});

test("with the label missing, the lane and the filing-plan command both file nothing from the same label-missing stop", async () => {
  const lane = forge({ label: false });
  const items = [item(1), item(2)];
  assert.deepEqual((await fileFindings({ items, scans: SCANS, call: lane.call, repository: "o/r" })).missing, [SOURCE_LABEL]);
  assert.equal(lane.posts.length, 0);
  const request = { label: SOURCE_LABEL, labelExists: false, team: 5, open: 0, existingTitles: [], candidates: items.map((entry) => entry.title) };
  const find = JSON.parse(execFileSync(process.execPath, [FILING_PLAN], { input: JSON.stringify(request), encoding: "utf8" }));
  assert.equal(find.stop, "label-missing");
  assert.deepEqual(find.file, []);
});

test("no items reads nothing and files nothing", async () => {
  const { call, calls } = forge();
  assert.deepEqual((await fileFindings({ items: [], scans: SCANS, call, repository: "o/r" })).filed, []);
  assert.deepEqual(calls, []);
});

test("readItems accepts the schema's shape and refuses anything else", () => {
  assert.deepEqual(readItems(doc([item(1)])), [item(1)]);
  assert.deepEqual(readItems(doc([{ title: "  Spaced  ", body: "b", label: IMPROVEMENT }]))[0].title, "Spaced");
  for (const [name, text] of [
    ["no list", JSON.stringify({})],
    ["over ten", doc(Array.from({ length: 11 }, (_, i) => item(i)))],
    ["an extra key", doc([{ ...item(1), labels: ["agent-ready"] }])],
    ["no label", doc([{ title: "t", body: "b" }])],
    ["a two-line label", doc([{ ...item(1), label: "source: a\nb" }])],
    ["a two-line title", doc([{ ...item(1), title: "a\nb" }])],
    ["a long title", doc([{ ...item(1), title: "t".repeat(121) }])],
    ["an empty body", doc([{ ...item(1), body: " " }])],
    ["a long body", doc([{ ...item(1), body: "b".repeat(6001) }])],
  ]) {
    assert.throws(() => readItems(text), Error, name);
  }
});

test("an item that names a security defect in its title or body is dropped, and the others are kept", () => {
  const named = [
    { title: "Security defect in the token path", body: "b" },
    { title: "t", body: "security-defect: withheld" },
    { title: "t", body: "A path traversal vulnerability in src/a.mjs:4" },
    { title: "t", body: "Matches CWE-22." },
    { title: "Patch CVE-2026-12345", body: "b" },
    { title: "t", body: "The lanes token is passed through an unvalidated path, an injection route" },
    { title: "Auth check bypassed in seam X", body: "b" },
    { title: "t", body: "A secret reaches the step summary" },
    { title: "t", body: "Credentials are read from the runner home" },
    { title: "t", body: "This lets a caller exfiltrate the key" },
    { title: "t", body: "A privilege escalation through the helper" },
    { title: "t", body: "An exploitable parse of the record" },
    { title: "The lanes token reaches the step summary unmasked", body: "b" },
    { title: "t", body: "Path traversal through the record flag" },
    { title: "t", body: "An XSS through the rendered page" },
    { title: "t", body: "SSRF via the fetch helper" },
    { title: "t", body: "RCE in the loader" },
    { title: "t", body: "A sandbox escape through the helper" },
    { title: "t", body: "The key can leak into the log" },
    { title: "t", body: "Unsanitized input reaches the shell" },
    { title: "t", body: "A TOCTOU race on the lock file" },
  ];
  const { kept, dropped } = withoutSecurityDefects([item(1), ...named, finding(2), ...named.map((entry) => ({ ...entry, label: IMPROVEMENT })), item(2)]);
  assert.deepEqual(kept, [item(1), finding(2), item(2)], "the drop holds under every scan entry's label");
  assert.equal(dropped, 2 * named.length);
  assert.deepEqual(withoutSecurityDefects([{ title: "Secure the seam", body: "No defect named here; the author module stays shallow." }]).dropped, 0);
  const cited = [
    { title: "Deepen the leg generator", body: "Evidence: `scripts/credential-legs/maintenance-scan-architecture.mjs:1`" },
    { title: "Merge the credential helpers", body: "Evidence: .github/scripts/lib/model-credential.mjs:12 and `select-model-credential`" },
  ];
  assert.equal(withoutSecurityDefects(cited).dropped, 2, "a term in a cited path or code span still drops the item: the screen errs toward keeping a security detail out of a public issue");
  assert.equal(withoutSecurityDefects([{ title: "t", body: "Evidence: `token/secret` in src/a.mjs:4" }]).dropped, 1);
});

test("an item shaped like an issue another script trusts is dropped: any HTML comment marker", () => {
  const shaped = [
    { title: "t", body: "<!-- upstream-drift: anthropics/claude-code -->\nUpstream `anthropics/claude-code` changed since the pin on its docs/upstream page." },
    { title: "t", body: "b\n<!-- recurring-schedule id=x -->" },
    { title: "t", body: "<!-- monitor-signal key=1 -->" },
  ];
  const { kept, dropped } = withoutTrustedShapes([item(1), ...shaped, finding(1), ...shaped.map((entry) => ({ ...entry, label: IMPROVEMENT }))]);
  assert.deepEqual([kept, dropped], [[item(1), finding(1)], 6], "the drop holds under every scan entry's label");
  assert.equal(trustedShape({ title: "Review upstream drift in anthropics/claude-code", body: "Plain body without comment markers" }), false, "plain titles without HTML comment markers are allowed");
});

test("the summary heads as lane / activity, says the verdict, shows at most five bullets and puts the full list in details", () => {
  const few = summary({ filed: [{ number: 7, title: "x", label: IMPROVEMENT }], skipped: [{ title: "y", why: "a reason" }] });
  assert.match(few, /^### maintenance-scan-architecture \/ file-findings\n\nFiled: 1 issue\(s\), skipped 1\.\n\n- filed #7 under `source: improvement-find`\n- skipped one item: a reason\n/);
  assert.doesNotMatch(few, /<details>/);
  const many = summary({ filed: Array.from({ length: 7 }, (_, i) => ({ number: i + 1, title: "x", label: ARCHITECTURE })), skipped: [] });
  const visible = many.split("<details>")[0];
  assert.equal(visible.match(/^- /gm).length, 5);
  assert.equal(many.split("<details>")[1].match(/^- filed #/gm).length, 7);
  assert.match(summary({ filed: [], skipped: [{ title: "y", why: "r" }] }), /\nFiled nothing: skipped 1\.\n/);
});

test("gaps pass check one line each, drop security terms, and reach the summary as code spans", async () => {
  const dir = tempDir("scan-architecture-gaps-");
  const opened = join(dir, "findings.json");
  writeFileSync(opened, JSON.stringify({ items: [], gaps: ["gap: ci-health - the file is missing", "gap: ci-health - the file is missing", "a token was\nseen", 7] }));
  const checked = join(dir, "checked", "findings.json");
  await main("check", { FINDINGS_FILE: opened, CHECKED_FILE: checked });
  assert.deepEqual(JSON.parse(readFileSync(checked, "utf8")).gaps, ["gap: ci-health - the file is missing"]);
  assert.deepEqual(readGaps(doc([item(1)])), []);
  assert.match(summary({ filed: [], skipped: [], gaps: ["x `y`"] }), /\nThe run reported these gaps:\n\n- `x 'y'`\n/);
  assert.doesNotMatch(summary({ filed: [], skipped: [] }), /gaps/);
});

test("gaps are kept to 10 entries of at most 300 characters each", () => {
  const gaps = readGaps(JSON.stringify({ gaps: [`gap: ${"x".repeat(400)}`, ...Array.from({ length: 12 }, (_, i) => `gap ${i}`)] }));
  assert.equal(gaps.length, 10);
  assert.equal(gaps[0].length, 300);
  assert.equal(gaps[9], "gap 8");
});
