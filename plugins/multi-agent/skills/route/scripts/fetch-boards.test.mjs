import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, readFileSync, rmSync, writeFileSync } from "node:fs";
import { devNull, tmpdir } from "node:os";
import { delimiter, dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { decide as routeReadGate } from "#plugins/multi-agent/hooks/route-read-gate.mjs";

import { row, runFetchBoardsCacheFixture, runFetchBoardsOnce } from "./lib/test-fixtures.mjs";

const FIXTURES = join(dirname(fileURLToPath(import.meta.url)), "fixtures");
const captured = (name) => readFileSync(join(FIXTURES, name), "utf8");
const SPARROW_PAGE =
  "# Leaderboard\n\nUpdated 2026-11-18\n\n| Model | Score |\n|---|---|\n| sparrow-1 | 82.0% |\n";
const TERMINAL_BENCH_ROW = row("terminal-bench", {
  link: "https://www.tbench.ai/leaderboard",
  expect: "TERMINAL-BENCH",
});
const PARSED_AND_PROSE = {
  rows: [
    TERMINAL_BENCH_ROW,
    row("no-table", { link: "https://www.tbench.ai/prose", expect: "Leaderboard" }),
  ],
  pages: {
    "www-tbench-ai/leaderboard.md": captured("terminal-bench-page.txt"),
    "www-tbench-ai/prose.md": "# Leaderboard\n\nUpdated 2026-11-18\n\nNo table markup yet.\n",
  },
};

process.env.GIT_CONFIG_GLOBAL ??= devNull;
process.env.GIT_CONFIG_NOSYSTEM = "1";

const bashProbe = spawnSync("bash", ["-c", "echo ok"], { encoding: "utf8" });
const requireBash = {
  skip:
    bashProbe.status === 0 && bashProbe.stdout.trim() === "ok"
      ? false
      : "bash unavailable or sandboxed on this host",
};

test(
  "AC6: second fetch-boards run on a fixture row within its window has source cache in manifest",
  requireBash,
  (t) => {
    const { run1, run2, m1, m2 } = runFetchBoardsCacheFixture(t);
    assert.equal(run1.status, 0, run1.stderr);
    assert.equal(m1.boards.length, 1);
    assert.equal(m1.boards[0].source_id, "terminal-bench");
    assert.equal(m1.boards[0].state, "read");
    assert.equal(m1.boards[0].source, "fixture");
    assert.equal(m1.boards[0].page_date, "2026-11-18");
    assert.equal(run2.status, 0, run2.stderr);
    assert.equal(m2.boards[0].source_id, "terminal-bench");
    assert.equal(m2.boards[0].state, "read");
    assert.equal(m2.boards[0].source, "cache");
    assert.equal(m2.boards[0].page_date, "2026-11-18");
  },
);

test(
  "fetch-boards dates captured boards by their page dates, never by a model snapshot date",
  requireBash,
  (t) => {
    const board = (id) => row(id, { link: `https://www.tbench.ai/${id}`, expect: "Leaderboard" });
    const { res, manifest } = runFetchBoardsOnce(
      t,
      [
        row("aa-image-t2i", {
          link: "https://artificialanalysis.ai/image/leaderboard/text-to-image",
          expect: "AA-Image-T2I",
        }),
        TERMINAL_BENCH_ROW,
        board("heading"),
        board("changelog"),
        board("updated"),
        board("month-first"),
        board("day-first"),
        board("id-suffix"),
      ],
      {
        "artificialanalysis-ai/image/leaderboard/text-to-image.md":
          captured("aa-image-t2i-page.txt"),
        "www-tbench-ai/leaderboard.md": captured("terminal-bench-page.txt"),
        "www-tbench-ai/heading.md": "# Leaderboard\n\n## v1.1.1 (2026-11-18)\n",
        "www-tbench-ai/changelog.md": "# Leaderboard\n\n- Added 3 models (2026-11-18)\n",
        "www-tbench-ai/updated.md": "# Leaderboard\n\nLast updated (2026-11-18)\n",
        "www-tbench-ai/month-first.md":
          "# Leaderboard\n\nUpdated Sept. 3, 2026, first run March 1, 2026\n",
        "www-tbench-ai/day-first.md": "# Leaderboard\n\nUpdated 9 October 2026\n",
        "www-tbench-ai/id-suffix.md":
          "# Leaderboard\n\n| [GPT 5.4 Mini](/models/openai_gpt-5.4-mini-2026-03-17)  |  Mini-SWE-agent |\n",
      },
    );
    assert.equal(res.status, 0, res.stderr);
    const dateOf = Object.fromEntries(manifest.boards.map((b) => [b.source_id, b.page_date]));
    assert.deepEqual(dateOf, {
      "aa-image-t2i": null,
      "terminal-bench": "2026-11-18",
      heading: "2026-11-18",
      changelog: "2026-11-18",
      updated: "2026-11-18",
      "month-first": "2026-09-03",
      "day-first": "2026-10-09",
      "id-suffix": null,
    });
  },
);

test(
  "fetch-boards checks each row expect marker: a page lacking it is unread no-content",
  requireBash,
  (t) => {
    const { res, manifest } = runFetchBoardsOnce(
      t,
      [
        row("marked", { link: "https://www.tbench.ai/marked", expect: "sparrow-1" }),
        row("shell", { link: "https://www.tbench.ai/shell", expect: "Terminal-Bench 2.0" }),
      ],
      { "www-tbench-ai/marked.md": SPARROW_PAGE, "www-tbench-ai/shell.md": SPARROW_PAGE },
    );
    assert.equal(res.status, 0, res.stderr);
    const byId = Object.fromEntries(manifest.boards.map((b) => [b.source_id, b]));
    assert.equal(byId.marked.state, "read");
    assert.equal(byId.shell.state, "unread");
    assert.equal(byId.shell.reason, "no-content");
  },
);

test("fetch-boards fetches only rows that can lead, with or without trials", requireBash, (t) => {
  const rows = [
    row("lead-row", { link: "https://www.tbench.ai/lead-row", expect: "sparrow-1" }),
    row("new-row", {
      link: "https://www.tbench.ai/new-row",
      status: "support-only",
      expect: "sparrow-1",
    }),
    row("off-row", { link: "https://www.tbench.ai/off-row", enabled: false, expect: "sparrow-1" }),
    row("own-row", {
      link: "https://www.tbench.ai/own-row",
      provider_own: true,
      expect: "sparrow-1",
    }),
  ];
  const pages = {
    "www-tbench-ai/lead-row.md": SPARROW_PAGE,
    "www-tbench-ai/new-row.md": SPARROW_PAGE,
    "www-tbench-ai/off-row.md": SPARROW_PAGE,
    "www-tbench-ai/own-row.md": SPARROW_PAGE,
  };

  const noSettings = runFetchBoardsOnce(t, rows, pages);
  assert.equal(noSettings.res.status, 0, noSettings.res.stderr);
  assert.deepEqual(
    noSettings.manifest.boards.map((b) => b.source_id),
    ["lead-row"],
  );

  const activeTrials = runFetchBoardsOnce(t, rows, pages, {
    settings: { vendors: { trials: true, trials_prove: 3, trials_fail: 2 } },
  });
  assert.equal(activeTrials.res.status, 0, activeTrials.res.stderr);
  assert.deepEqual(
    activeTrials.manifest.boards.map((b) => b.source_id),
    ["lead-row"],
  );
});

test(
  "fetch-boards runs deterministic table parser for each read board and records parsed_file in manifest",
  requireBash,
  (t) => {
    const { res, manifest } = runFetchBoardsOnce(t, PARSED_AND_PROSE.rows, PARSED_AND_PROSE.pages);
    assert.equal(res.status, 0, res.stderr);
    const byId = Object.fromEntries(manifest.boards.map((b) => [b.source_id, b]));
    assert.equal(byId["terminal-bench"].parse_status, "parsed");
    assert.equal(byId["terminal-bench"].parsed_rows, 10);
    assert.ok(byId["terminal-bench"].parsed_file);
    const parsedDoc = JSON.parse(readFileSync(byId["terminal-bench"].parsed_file, "utf8"));
    assert.equal(parsedDoc.status, "parsed");
    assert.equal(parsedDoc.rows[0].model_name, "Copilot Fusion");

    assert.equal(byId["no-table"].parse_status, "miss");
    assert.equal(byId["no-table"].parsed_rows, 0);
    assert.ok(byId["no-table"].parsed_file);
  },
);

test(
  "fetch-boards builds verdict records in code for a parsed board and counts unmatched candidates",
  requireBash,
  (t) => {
    const { res, manifest } = runFetchBoardsOnce(t, PARSED_AND_PROSE.rows, PARSED_AND_PROSE.pages, {
      taskType: "coding",
      models: {
        claude: ["claude-opus-5-5"],
        codex: ["gpt-6.2-astra"],
        gemini: ["gemini-4-carbon"],
      },
    });
    assert.equal(res.status, 0, res.stderr);
    const byId = Object.fromEntries(manifest.boards.map((b) => [b.source_id, b]));
    assert.equal(byId["terminal-bench"].unmatched, 0);
    const recs = JSON.parse(readFileSync(byId["terminal-bench"].records_file, "utf8"));
    assert.deepEqual(
      recs.records.map((r) => r.verdict),
      ["tie", "tie", "tie"],
    );
    assert.equal(byId["no-table"].records_file, null);
    assert.equal(byId["no-table"].unmatched, null);
  },
);

test(
  "fetch-boards counts a live candidate missing from the parsed board as unmatched",
  requireBash,
  (t) => {
    const { res, manifest } = runFetchBoardsOnce(
      t,
      [TERMINAL_BENCH_ROW, row("absent")],
      { "www-tbench-ai/leaderboard.md": captured("terminal-bench-page.txt") },
      {
        taskType: "coding",
        models: {
          claude: ["claude-opus-5-5"],
          codex: ["gpt-0-unlisted"],
          gemini: { status: "unavailable", models: ["gemini-4-carbon"] },
        },
      },
    );
    assert.equal(res.status, 0, res.stderr);
    const board = manifest.boards[0];
    assert.equal(board.unmatched, 1);
    assert.ok(board.records_file);
  },
);

test(
  "with a work type, fetch-boards fetches nothing when fewer than two distinct task sets can lead",
  requireBash,
  (t) => {
    const link = (id) => ({ link: `https://www.tbench.ai/${id}`, expect: "" });
    const pages = { "www-tbench-ai/a.md": SPARROW_PAGE, "www-tbench-ai/b.md": SPARROW_PAGE };
    const same = [
      row("a", { ...link("a"), task_set: "Shared" }),
      row("b", { ...link("b"), task_set: "shared" }),
    ];
    const states = (rows, opts) => {
      const { res, manifest } = runFetchBoardsOnce(t, rows, pages, opts);
      assert.equal(res.status, 0, res.stderr);
      return manifest.boards.map((b) => [b.source_id, b.state, b.reason ?? null]);
    };
    const reason = "not-fetched: fewer than two independent sources can lead";
    assert.deepEqual(states(same, { taskType: "coding" }), [
      ["a", "unread", reason],
      ["b", "unread", reason],
    ]);
    assert.deepEqual(
      states([row("a", link("a")), row("b", { ...link("b"), workloads: ["web-ui"] })], {
        taskType: "web-ui",
      }),
      [["b", "unread", reason]],
    );
    assert.deepEqual(states([row("a", link("a")), row("b", link("b"))], { taskType: "coding" }), [
      ["a", "read", null],
      ["b", "read", null],
    ]);
    assert.deepEqual(
      states(same).map((b) => b[1]),
      ["read", "read"],
    );
    assert.deepEqual(
      states([row("a", { ...link("a"), workloads: ["web-ui"] })], { taskType: "coding" }),
      [],
    );
  },
);

test(
  "fetch-boards marks --out so the route read gate denies the lead its page and sidecar but not the manifest",
  requireBash,
  (t) => {
    const { res, manifest } = runFetchBoardsOnce(t, [TERMINAL_BENCH_ROW], {
      "www-tbench-ai/leaderboard.md": captured("terminal-bench-page.txt"),
    });
    assert.equal(res.status, 0, res.stderr);
    const board = manifest.boards[0];
    assert.equal(board.state, "read");
    const read = (file_path) => routeReadGate({ tool_name: "Read", tool_input: { file_path } });
    assert.match(read(board.file), /board-reader/);
    assert.ok(board.parsed_file, "the fixture page parses");
    assert.match(read(board.parsed_file), /board-reader/);
    assert.equal(read(join(dirname(board.file), "..", "manifest.json")), null);
  },
);

test("fetch-boards stops when it cannot read a page date", requireBash, (t) => {
  const shim = mkdtempSync(join(tmpdir(), "fetch-boards-awk-"));
  const path = process.env.PATH;
  t.after(() => {
    process.env.PATH = path;
    rmSync(shim, { recursive: true, force: true });
  });
  const awk = spawnSync("bash", ["-c", "command -v awk"], { encoding: "utf8" }).stdout.trim();
  writeFileSync(
    join(shim, "awk"),
    `#!/usr/bin/env bash\n[[ "$*" == *latest-date.awk* ]] && exit 2\nexec "${awk}" "$@"\n`,
    { mode: 0o755 },
  );
  process.env.PATH = `${shim}${delimiter}${path}`;
  const { res } = runFetchBoardsOnce(t, [TERMINAL_BENCH_ROW], {
    "www-tbench-ai/leaderboard.md": SPARROW_PAGE.replace("Leaderboard", "TERMINAL-BENCH"),
  });
  assert.equal(res.status, 2, res.stderr);
  assert.match(res.stderr, /cannot read the page date of /);
});
