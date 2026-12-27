// test-scope: .github/workflows/file-demotion-issues.yml .github/scripts/post-merge-demotion-alert/close-cleared-records.sh .github/scripts/post-merge-demotion-alert/file-demotion-issue.sh .github/scripts/post-merge-demotion-alert/handoff.bash .github/capabilities/demotion-revert/record-matcher.ts .github/capabilities/demotion-revert/record-renderer.ts
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { KINDS, parseRecordMarker, recordMarker, SIGNALS } from "./demotion-record.mjs";

const VECTORS = JSON.parse(
  readFileSync(new URL("./demotion-record.vectors.json", import.meta.url), "utf8"),
);
const HANDOFF = fileURLToPath(new URL("./handoff.bash", import.meta.url));
const SOURCES = {
  "handoff.bash": readFileSync(HANDOFF, "utf8"),
  "file-demotion-issue.sh": readFileSync(
    new URL("./file-demotion-issue.sh", import.meta.url),
    "utf8",
  ),
  "record-matcher.ts": readFileSync(
    new URL("../../capabilities/demotion-revert/record-matcher.ts", import.meta.url),
    "utf8",
  ),
  "record-renderer.ts": readFileSync(
    new URL("../../capabilities/demotion-revert/record-renderer.ts", import.meta.url),
    "utf8",
  ),
  "close-cleared-records.sh": readFileSync(
    new URL("./close-cleared-records.sh", import.meta.url),
    "utf8",
  ),
  "file-demotion-issues.yml": readFileSync(
    new URL("../../workflows/file-demotion-issues.yml", import.meta.url),
    "utf8",
  ),
};
const LINES = [...VECTORS.markers.map((v) => v.line), ...VECTORS.not_markers.map((v) => v.line)];

test("each record vector formats to its line and parses back to its kind, SHA and signal", () => {
  assert.ok(VECTORS.markers.length > 0);
  for (const { name, kind, sha, signal, line } of VECTORS.markers) {
    assert.equal(recordMarker(kind, sha, signal), line, name);
    assert.deepEqual(parseRecordMarker(line), { kind, sha, signal }, name);
  }
});

test("each non-record vector parses to null", () => {
  assert.ok(VECTORS.not_markers.length > 0);
  for (const { name, line } of VECTORS.not_markers)
    assert.equal(parseRecordMarker(line), null, name);
  assert.equal(parseRecordMarker(undefined), null);
});

test("every whole record marker the workflow, its filing script and handoff.bash write parses as a record", () => {
  const sha = VECTORS.markers[0].sha;
  const written = Object.entries(SOURCES).flatMap(([file, text]) =>
    [
      ...text.matchAll(/<!-- ([a-z-]+) sha=\$\{?[\w.]+\}? signal=(\$\{?[\w.]+\}?|[a-z-]+) -->/g),
    ].map((m) => ({ file, ...m })),
  );
  assert.ok(
    KINDS.every((kind) => written.some((m) => m[1] === kind)),
    "the workflow writes each kind",
  );
  for (const m of written) {
    for (const signal of m[2].startsWith("$") ? SIGNALS : [m[2]]) {
      const line = m[0]
        .replace(/sha=\$\{?[\w.]+\}?/, `sha=${sha}`)
        .replace(/signal=\S+/, `signal=${signal}`);
      assert.deepEqual(parseRecordMarker(line), { kind: m[1], sha, signal }, `${m.file}: ${m[0]}`);
    }
  }
});

test("the workflow's record prefixes, kind alternations and signal alternations name only record kinds and signals", () => {
  for (const [file, text] of Object.entries(SOURCES)) {
    for (const [, kind] of text.matchAll(/"<!-- ([a-z-]*merge-(?:demotion|failure)[a-z-]*) "/g)) {
      assert.ok(KINDS.includes(kind), `${file}: prefix ${kind}`);
    }
    for (const [, group] of text.matchAll(/\(((?:[a-z-]+\|)+[a-z-]+)\)\\? sha=/g)) {
      assert.deepEqual(new Set(group.split("|")), new Set(KINDS), `${file}: ${group}`);
    }
    for (const [, group] of text.matchAll(/signal=\(((?:[a-z-]+\|)*[a-z-]+)\)/g)) {
      assert.ok(
        group.split("|").every((s) => SIGNALS.includes(s)),
        `${file}: ${group}`,
      );
    }
  }
});

test("each bash record regex matches a vector line exactly when it is a record of a signal the regex names", () => {
  const regexes = Object.entries(SOURCES).flatMap(([file, text]) => [
    ...[...text.matchAll(/=~ (\^\\<!--\\ [^\n]*?signal=\([^\n]*?\$) \]\]/g)].map((m) => ({
      file,
      re: m[1],
      quoted: false,
    })),
    ...[...text.matchAll(/marker_re='(\^<!-- [^\n]*?signal=\([^\n]*?\$)'/g)].map((m) => ({
      file,
      re: m[1],
      quoted: true,
    })),
  ]);
  assert.deepEqual(
    new Set(regexes.map((r) => r.file)),
    new Set(["handoff.bash", "close-cleared-records.sh"]),
  );
  for (const { file, re, quoted } of regexes) {
    const named = /signal=\(([^)]*)\)/.exec(re)[1].split("|");
    for (const line of LINES) {
      const record = parseRecordMarker(line);
      const expr = quoted ? "re=$2; [[ $1 =~ $re ]]" : `[[ $1 =~ ${re} ]]`;
      const run = spawnSync("bash", ["-c", expr, "_", line, ...(quoted ? [re] : [])]);
      assert.equal(
        run.status === 0,
        record !== null && named.includes(record.signal),
        `${file}: ${JSON.stringify(line)}`,
      );
    }
  }
});

test("handoff.bash sends no issue to intake triage that it could not lock first", () => {
  const script =
    '. "$1"; gh() { echo "$*" >&2; case "$*" in *"/lock"*) return 1 ;; esac; }; GITHUB_REPOSITORY=o/r; send_to_intake 5; echo "rc=$? missed=$intake_missed"';
  const run = spawnSync("bash", ["-c", script, "_", HANDOFF], { encoding: "utf8" });
  assert.match(run.stderr, /\/lock/);
  assert.doesNotMatch(run.stderr, /dispatches/);
  assert.match(run.stdout, /rc=1 missed=#5 could not be locked/);
});

test("handoff.bash refuses a fix-issue check name that carries a record kind", () => {
  const ok = (name) =>
    spawnSync("bash", ["-c", '. "$1"; fix_name_ok "$2"', "_", HANDOFF, name]).status;
  assert.equal(ok("Test Bash"), 0);
  for (const kind of KINDS) assert.notEqual(ok(`Test ${kind} job`), 0, kind);
});
