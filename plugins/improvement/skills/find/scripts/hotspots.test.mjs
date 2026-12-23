import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, statSync, symlinkSync, unlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import {
  classifyHotspots,
  compileEre,
  computeIndent,
  lowerMedian,
  parseArgs,
  parseWindowCutoff,
  quadrantOf,
  resolveConventionHome,
  validateWindow,
} from "./hotspots.mjs";

const SCRIPT = fileURLToPath(new URL("./hotspots.mjs", import.meta.url));
const BASE_ENV = {
  ...process.env,
  GIT_CONFIG_GLOBAL: "/dev/null",
  GIT_CONFIG_NOSYSTEM: "1",
  GIT_COMMITTER_NAME: "fixture",
  GIT_COMMITTER_EMAIL: "fixture@example.com",
};

function makeSandbox() {
  const work = mkdtempSync(join(tmpdir(), "hotspots-test-"));
  const env = { ...BASE_ENV, GIT_CEILING_DIRECTORIES: work };
  const git = (repo, args, extra = {}) => {
    const res = spawnSync("git", ["-C", repo, ...args], { encoding: "utf8", env: { ...env, ...extra } });
    assert.equal(res.status, 0, `git ${args.join(" ")} failed: ${res.stderr}`);
    return res.stdout;
  };
  const initRepo = (name) => {
    const repo = join(work, name);
    mkdirSync(repo, { recursive: true });
    git(repo, ["init", "-q", "-b", "main"]);
    return repo;
  };
  let seq = 0;
  const commit = (repo, { author = "Alice Dev", email = "alice@example.com", date, files, remove = [] }) => {
    for (const [rel, content] of Object.entries(files ?? {})) {
      const full = join(repo, rel);
      mkdirSync(dirname(full), { recursive: true });
      writeFileSync(full, content);
      git(repo, ["add", "--", rel]);
    }
    for (const rel of remove) {
      unlinkSync(join(repo, rel));
      git(repo, ["rm", "-q", "--", rel]);
    }
    seq += 1;
    const extra = {
      GIT_AUTHOR_NAME: author,
      GIT_AUTHOR_EMAIL: email,
    };
    if (date) {
      extra.GIT_AUTHOR_DATE = date;
      extra.GIT_COMMITTER_DATE = date;
    }
    git(repo, ["-c", "commit.gpgsign=false", "commit", "-q", "-m", `commit ${seq}`], extra);
  };
  const runCli = (args, extraEnv = {}) =>
    spawnSync(process.execPath, [SCRIPT, ...args], {
      encoding: "utf8",
      env: { ...env, ...extraEnv },
    });
  const runJson = (repo, args = [], extraEnv = {}) => {
    const res = runCli(["--repo", repo, "--json", ...args], extraEnv);
    assert.equal(res.status, 0, `hotspots exited ${res.status}: ${res.stderr}`);
    return JSON.parse(res.stdout);
  };
  const cleanup = () => rmSync(work, { recursive: true, force: true });
  return { work, git, initRepo, commit, runCli, runJson, cleanup };
}

function isoDaysAgo(days) {
  const d = new Date(Date.now() - days * 86400 * 1000);
  return d.toISOString().replace(/\.\d+Z$/, "Z");
}

function snapshotTree(dir) {
  const entries = [];
  const walk = (cur, prefix) => {
    for (const name of readdirSync(cur).sort()) {
      const full = join(cur, name);
      const rel = prefix ? `${prefix}/${name}` : name;
      const st = statSync(full);
      if (st.isDirectory()) {
        entries.push(`D:${rel}`);
        walk(full, rel);
      } else {
        const hash = createHash("sha256").update(readFileSync(full)).digest("hex");
        entries.push(`F:${rel}:${st.size}:${hash}`);
      }
    }
  };
  walk(dir, "");
  return entries.join("\n");
}

test("computeIndent counts 4-space logical indentation, expands tabs, skips blank lines, handles CRLF", () => {
  const src = [
    "fn main() {",
    "    if ok {",
    "\t\twork();",
    "   ",
    "",
    "        deep();",
    "  threeSpacesIgnored();",
    "}",
    "",
  ].join("\r\n");
  assert.deepEqual(computeIndent(src), { indent: 1 + 2 + 2, loc: 6 });
});

test("lowerMedian and classifyHotspots implement exact median and 4-quadrant ranking", () => {
  assert.equal(lowerMedian([]), null);
  assert.equal(lowerMedian([10]), 10);
  assert.equal(lowerMedian([10, 20]), 10);
  assert.equal(lowerMedian([30, 10, 20]), 20);
  assert.equal(lowerMedian([40, 10, 30, 20]), 20);
  assert.equal(quadrantOf(10, 50, 5, 20), "high-churn-high-complexity");
  assert.equal(quadrantOf(10, 20, 5, 20), "high-churn-low-complexity");
  assert.equal(quadrantOf(5, 50, 5, 20), "low-churn-high-complexity");
  assert.equal(quadrantOf(5, 20, 5, 20), "low-churn-low-complexity");

  const classified = classifyHotspots([
    { path: "hot-a.js", commits: 12, indent: 80, loc: 200 },
    { path: "hot-b.js", commits: 20, indent: 60, loc: 150 },
    { path: "churn-flat.js", commits: 15, indent: 5, loc: 40 },
    { path: "complex-stable.js", commits: 2, indent: 100, loc: 300 },
    { path: "quiet.js", commits: 1, indent: 4, loc: 10 },
  ]);
  assert.equal(classified.median_churn, 12);
  assert.equal(classified.median_indent, 60);
  assert.equal(classified.hotspots.length, 0);

  const ranked = classifyHotspots([
    { path: "top-second.js", commits: 10, indent: 50, loc: 100 },
    { path: "top-first.js", commits: 12, indent: 60, loc: 120 },
    { path: "mech-flat.js", commits: 14, indent: 2, loc: 20 },
    { path: "legacy-deep.js", commits: 2, indent: 90, loc: 200 },
    { path: "small-quiet.js", commits: 1, indent: 1, loc: 10 },
    { path: "mid-anchor.js", commits: 4, indent: 10, loc: 30 },
  ]);
  assert.equal(ranked.median_churn, 4);
  assert.equal(ranked.median_indent, 10);
  assert.deepEqual(
    ranked.hotspots.map((r) => [r.path, r.quadrant]),
    [
      ["top-first.js", "high-churn-high-complexity"],
      ["top-second.js", "high-churn-high-complexity"],
    ],
  );
  const byPath = Object.fromEntries(ranked.rows.map((r) => [r.path, r.quadrant]));
  assert.equal(byPath["mech-flat.js"], "high-churn-low-complexity");
  assert.equal(byPath["legacy-deep.js"], "low-churn-high-complexity");
  assert.equal(byPath["small-quiet.js"], "low-churn-low-complexity");
  assert.equal(byPath["mid-anchor.js"], "low-churn-low-complexity");
});

test("validateWindow and parseArgs reject malformed windows and unknown flags", () => {
  for (const good of ["90 days ago", "2026-08-01", "2 weeks ago", "2026-08-01T00:00:00+00:00"]) {
    assert.equal(validateWindow(good), true, good);
  }
  for (const bad of ["", "   ", "-1 days ago", "--exec=id", "90 days; rm -rf /", "90$(id)", "90`id`", "90'days", "90|cat", "90\ndays"]) {
    assert.equal(validateWindow(bad), false, JSON.stringify(bad));
    assert.throws(() => parseArgs(["--since", bad]), /malformed/);
  }
  assert.throws(() => parseArgs(["--unknown-flag"]), /unknown argument/);
  assert.throws(() => parseArgs(["--exclude", "[unclosed"]), /valid regex/);
  assert.throws(() => parseArgs(["--exclude-author", "[unclosed"]), /valid regex/);
  assert.throws(() => parseArgs(["--top", "0"]), /positive integer/);

  const now = Date.parse("2026-11-28T12:00:00Z");
  assert.equal(parseWindowCutoff("90 days ago", now), Math.floor(Date.parse("2026-08-30T12:00:00Z") / 1000));
  assert.equal(parseWindowCutoff("2026-08-01", now), Math.floor(Date.parse("2026-08-01T00:00:00Z") / 1000));
});

test("shallow clone gate stops and emits structured gap without computing churn", () => {
  const sb = makeSandbox();
  try {
    const upstream = sb.initRepo("upstream");
    for (let i = 0; i < 6; i += 1) {
      sb.commit(upstream, {
        date: isoDaysAgo(100 - i * 10),
        files: { "src/a.js": `    line${i}\n` },
      });
    }
    const shallow = join(sb.work, "shallow");
    const clone = spawnSync("git", ["clone", "--quiet", "--depth", "1", `file://${upstream}`, shallow], {
      encoding: "utf8",
      env: BASE_ENV,
    });
    assert.equal(clone.status, 0, clone.stderr);

    const report = sb.runJson(shallow, ["--no-config"]);
    assert.equal(report.status, "gap");
    assert.equal(report.shallow, true);
    assert.equal(report.median_churn, null);
    assert.equal(report.median_indent, null);
    assert.deepEqual(report.hotspots, []);
    assert.ok(report.gaps.some((g) => /shallow clone/i.test(g)), JSON.stringify(report.gaps));
  } finally {
    sb.cleanup();
  }
});

test("window clamping shrinks to actual history span when repo is younger than --since, and gaps very short history", () => {
  const sb = makeSandbox();
  try {
    const tiny = sb.initRepo("tiny");
    sb.commit(tiny, { date: isoDaysAgo(2), files: { "src/a.js": "        a()\n" } });
    sb.commit(tiny, { date: isoDaysAgo(1), files: { "src/a.js": "        a()\n        b()\n" } });
    const tinyReport = sb.runJson(tiny, ["--no-config", "--since", "90 days ago"]);
    assert.equal(tinyReport.status, "gap");
    assert.equal(tinyReport.window_clamped, true);
    assert.equal(tinyReport.shallow, false);
    assert.deepEqual(tinyReport.hotspots, []);
    assert.ok(tinyReport.gaps.some((g) => /too short/i.test(g)), JSON.stringify(tinyReport.gaps));

    const young = sb.initRepo("young");
    for (let i = 0; i < 6; i += 1) {
      const files = {
        "src/hot.js": `function f${i}() {\n    if (x) {\n        work(${i});\n    }\n}\n`,
      };
      if (i < 3) files["src/flat.js"] = `const v = ${i};\n`;
      sb.commit(young, {
        date: isoDaysAgo(30 - i * 4),
        files,
      });
    }
    sb.commit(young, { date: isoDaysAgo(2), files: { "src/quiet.js": "const q = 1;\n" } });
    const clamped = sb.runJson(young, ["--no-config", "--since", "90 days ago"]);
    assert.equal(clamped.status, "ok");
    assert.equal(clamped.window_clamped, true);
    assert.match(clamped.window, /^\d+d$/);
    assert.ok(clamped.gaps.some((g) => /window clamped/i.test(g)), JSON.stringify(clamped.gaps));
    assert.equal(clamped.hotspots.length, 1);
    assert.equal(clamped.hotspots[0].path, "src/hot.js");
  } finally {
    sb.cleanup();
  }
});

test("bot-author exclusion filters bots on %an, keeps human noreply emails, and supports --all-authors and --exclude-author", () => {
  const sb = makeSandbox();
  try {
    const repo = sb.initRepo("authors");
    const deep = "function x() {\n    if (a) {\n        if (b) {\n            run();\n        }\n    }\n}\n";
    sb.commit(repo, {
      author: "Human Dev",
      email: "12345+humandev@users.noreply.github.com",
      date: isoDaysAgo(120),
      files: { "src/init.js": "const x = 1;\n", ".gitattributes": "*.gen linguist-generated\n" },
    });
    for (let i = 0; i < 8; i += 1) {
      sb.commit(repo, {
        author: "Human Dev",
        email: "12345+humandev@users.noreply.github.com",
        date: isoDaysAgo(40 - i),
        files: { "src/core.js": `${deep}// ${i}\n` },
      });
    }
    sb.commit(repo, { author: "Human Dev", date: isoDaysAgo(20), files: { "src/small1.js": "const a = 1;\n" } });
    sb.commit(repo, { author: "Human Dev", date: isoDaysAgo(19), files: { "src/small2.js": "const b = 2;\n" } });
    sb.commit(repo, { author: "Human Dev", date: isoDaysAgo(18), files: { "src/small3.js": "const c = 3;\n" } });
    for (const bot of ["release-helper[bot]", "dependabot", "renovate", "github-actions", "noreply"]) {
      for (let i = 0; i < 5; i += 1) {
        sb.commit(repo, {
          author: bot,
          email: "bot@example.com",
          date: isoDaysAgo(15 - i),
          files: { "src/bot-noisy.js": `${deep}// ${bot}-${i}\n` },
        });
      }
    }
    for (let i = 0; i < 6; i += 1) {
      sb.commit(repo, {
        author: "Sync Daemon",
        date: isoDaysAgo(10 - i),
        files: { "src/sync.js": `${deep}// sync-${i}\n` },
      });
    }

    const def = sb.runJson(repo, ["--no-config"]);
    assert.equal(def.status, "ok");
    assert.equal(def.commits_excluded_author, 25);
    assert.ok(!def.rows.some((r) => r.path === "src/bot-noisy.js"), "default bot authors excluded");
    assert.ok(def.hotspots.some((r) => r.path === "src/core.js"), "human with @users.noreply.github.com email is kept");

    const custom = sb.runJson(repo, ["--no-config", "--exclude-author", "^Sync Daemon$"]);
    assert.ok(!custom.rows.some((r) => r.path === "src/sync.js"), "--exclude-author excludes custom author");

    const all = sb.runJson(repo, ["--no-config", "--all-authors"]);
    assert.equal(all.commits_excluded_author, 0);
    assert.ok(all.rows.some((r) => r.path === "src/bot-noisy.js" && r.commits === 25), "--all-authors keeps bot commits");
  } finally {
    sb.cleanup();
  }
});

test(".gitattributes exclusions (linguist-generated, linguist-vendored, export-ignore), config cascade union, and read-only guarantee", () => {
  const sb = makeSandbox();
  try {
    const repo = sb.initRepo("attrs");
    const deep = "function f() {\n    if (1) {\n        if (2) {\n            work();\n        }\n    }\n}\n";
    sb.commit(repo, {
      date: isoDaysAgo(120),
      files: {
        ".gitattributes": [
          "gen/** linguist-generated",
          "vendor/** linguist-vendored=true",
          "dist/** export-ignore",
          "gen/keep.js -linguist-generated",
        ].join("\n") + "\n",
        "AGENTS.md": "<!-- BEGIN GENERATED: convention-home -->\nTeam conventions live in `team/conv`.\n<!-- END GENERATED: convention-home -->\n",
        "team/conv/improvement.yaml": [
          'churn_window: "60 days ago"',
          "churn_exclude:",
          '  - "(^|/)team-skip/"',
          "churn_exclude_defaults: true",
        ].join("\n") + "\n",
        "team/conv/improvement.local.yaml": [
          "churn_exclude:",
          '  - "(^|/)local-skip/"',
        ].join("\n") + "\n",
      },
    });
    assert.equal(resolveConventionHome(repo), "team/conv");

    for (let i = 0; i < 7; i += 1) {
      sb.commit(repo, {
        date: isoDaysAgo(20 - i),
        files: {
          "src/real.js": `${deep}// ${i}\n`,
          "gen/auto.js": `${deep}// ${i}\n`,
          "gen/keep.js": `${deep}// ${i}\n`,
          "vendor/lib.js": `${deep}// ${i}\n`,
          "dist/bundle.js": `${deep}// ${i}\n`,
          "team-skip/a.js": `${deep}// ${i}\n`,
          "local-skip/b.js": `${deep}// ${i}\n`,
          "cli-skip/c.js": `${deep}// ${i}\n`,
          "bin/img.dat": Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x00, i]),
        },
      });
    }
    sb.commit(repo, { date: isoDaysAgo(12), files: { "src/deleted.js": deep } });
    sb.commit(repo, { date: isoDaysAgo(11), remove: ["src/deleted.js"] });
    sb.commit(repo, { date: isoDaysAgo(5), files: { "src/low1.js": "const a = 1;\n", "src/low2.js": "const b = 2;\n", "src/low3.js": "const c = 3;\n" } });

    const statusBefore = sb.git(repo, ["status", "--porcelain=v1"]);
    const gitTreeBefore = snapshotTree(join(repo, ".git"));

    const report = sb.runJson(repo, ["--exclude", "(^|/)cli-skip/"]);

    const statusAfter = sb.git(repo, ["status", "--porcelain=v1"]);
    const gitTreeAfter = snapshotTree(join(repo, ".git"));
    assert.equal(statusAfter, statusBefore, "git status unchanged");
    assert.equal(gitTreeAfter, gitTreeBefore, ".git tree unchanged (zero repository writes)");

    assert.equal(report.status, "ok");
    assert.equal(report.window, "60 days ago");
    const paths = new Set(report.rows.map((r) => r.path));
    assert.ok(paths.has("src/real.js"), "real code survives");
    assert.ok(paths.has("gen/keep.js"), "negated -linguist-generated survives");
    for (const excluded of ["gen/auto.js", "vendor/lib.js", "dist/bundle.js", "team-skip/a.js", "local-skip/b.js", "cli-skip/c.js", "src/deleted.js", "bin/img.dat"]) {
      assert.ok(!paths.has(excluded), `${excluded} must be excluded`);
    }
    assert.equal(report.excluded_by_gitattributes, 3);
    assert.equal(report.binary_skipped, 1);

    writeFileSync(join(repo, "team/conv/improvement.local.yaml"), "churn_exclude_defaults: false\n");
    const noDefaults = sb.runJson(repo);
    assert.equal(noDefaults.excluded_by_gitattributes, 0);
    assert.ok(noDefaults.rows.some((r) => r.path === "gen/auto.js"), "churn_exclude_defaults: false disables .gitattributes exclusions");

    writeFileSync(join(repo, "team/conv/improvement.local.yaml"), 'churn_window: "90; rm -rf /"\n');
    const badCfg = sb.runJson(repo);
    assert.equal(badCfg.window, "60 days ago", "malformed local churn_window falls back to team layer");
    assert.ok(badCfg.gaps.some((g) => /config --/.test(g)), JSON.stringify(badCfg.gaps));
  } finally {
    sb.cleanup();
  }
});

test("empty repo, missing .gitattributes gap, non-JSON text mode, and error exits", () => {
  const sb = makeSandbox();
  try {
    const empty = sb.initRepo("empty");
    const emptyReport = sb.runJson(empty, ["--no-config"]);
    assert.equal(emptyReport.status, "gap");
    assert.ok(emptyReport.gaps.some((g) => /no commits/i.test(g)));

    const noAttr = sb.initRepo("no-attr");
    sb.commit(noAttr, { date: isoDaysAgo(100), files: { "a.js": "const a = 1;\n" } });
    for (let i = 0; i < 4; i += 1) {
      sb.commit(noAttr, { date: isoDaysAgo(10 - i), files: { "hot.js": `function h() {\n    if (x) {\n        y(${i});\n    }\n}\n` } });
    }
    sb.commit(noAttr, { date: isoDaysAgo(3), files: { "b.js": "const b = 1;\n", "c.js": "const c = 1;\n" } });
    const noAttrReport = sb.runJson(noAttr, ["--no-config"]);
    assert.equal(noAttrReport.status, "ok");
    assert.ok(noAttrReport.gaps.some((g) => /no mechanical files resolved/i.test(g)), JSON.stringify(noAttrReport.gaps));

    const textRun = sb.runCli(["--repo", noAttr, "--no-config"]);
    assert.equal(textRun.status, 0);
    assert.match(textRun.stdout, /status: ok/);
    assert.match(textRun.stdout, /hotspot:/);

    const helpRun = sb.runCli(["--help"]);
    assert.equal(helpRun.status, 0);
    assert.match(helpRun.stdout, /Usage: node hotspots\.mjs/);

    const link = join(sb.work, "hotspots-link.mjs");
    symlinkSync(SCRIPT, link);
    const linkRun = spawnSync(process.execPath, [link, "--help"], { encoding: "utf8", env: BASE_ENV });
    assert.equal(linkRun.status, 0);
    assert.match(linkRun.stdout, /Usage: node hotspots\.mjs/);

    const badWindowRun = sb.runCli(["--repo", noAttr, "--since", "90;id"]);
    assert.equal(badWindowRun.status, 2);

    const notGit = join(sb.work, "plain");
    mkdirSync(notGit);
    const notGitRun = sb.runCli(["--repo", notGit]);
    assert.equal(notGitRun.status, 2);
  } finally {
    sb.cleanup();
  }
});

test("history-depth gate applies to all git approxidate window formats, POSIX ERE classes work, and --user-config respects cascade precedence", () => {
  assert.equal(compileEre("generated[[:digit:]]+\\.txt$").test("generated123.txt"), true);
  assert.equal(compileEre("(^|/)[[:alnum:]_-]+\\.lock$").test("sub/yarn.lock"), true);
  assert.throws(() => compileEre("[[:bogus:]]"), /unsupported POSIX character class/);

  const sb = makeSandbox();
  try {
    const tiny = sb.initRepo("tiny-approx");
    sb.commit(tiny, { date: isoDaysAgo(2), files: { "src/a.js": "        a()\n" } });
    sb.commit(tiny, { date: isoDaysAgo(1), files: { "src/a.js": "        a()\n        b()\n" } });
    for (const win of ["2160 hours ago", "3.months.ago", "6 months"]) {
      const rep = sb.runJson(tiny, ["--no-config", "--since", win]);
      assert.equal(rep.status, "gap", win);
      assert.equal(rep.window_clamped, true, win);
      assert.ok(rep.gaps.some((g) => /too short/i.test(g)), `${win}: ${JSON.stringify(rep.gaps)}`);
    }

    const repo = sb.initRepo("ere-and-usercfg");
    const deep = "function f() {\n    if (1) {\n        if (2) {\n            work();\n        }\n    }\n}\n";
    sb.commit(repo, {
      date: isoDaysAgo(120),
      files: {
        ".gitattributes": "gen/** linguist-generated\n",
      },
    });
    for (let i = 0; i < 6; i += 1) {
      sb.commit(repo, {
        date: isoDaysAgo(20 - i),
        files: {
          "src/real.js": `${deep}// ${i}\n`,
          "gen/auto.js": `${deep}// ${i}\n`,
          "generated123.txt": `${deep}// ${i}\n`,
          "yarn.lock": `${deep}// ${i}\n`,
          "user-skip/u.js": `${deep}// ${i}\n`,
        },
      });
    }

    const ereRes = sb.runJson(repo, [
      "--user-config",
      JSON.stringify({
        churn_window: "45 days ago",
        churn_exclude_defaults: false,
        churn_exclude: ["(^|/)user-skip/", "generated[[:digit:]]+\\.txt$", "(^|/)[[:alnum:]_-]+\\.lock$"],
      }),
    ]);
    assert.equal(ereRes.status, "ok");
    assert.equal(ereRes.window, "45 days ago");
    assert.equal(ereRes.excluded_by_gitattributes, 0, "userConfig churn_exclude_defaults: false disables .gitattributes");
    const erePaths = new Set(ereRes.rows.map((r) => r.path));
    assert.ok(erePaths.has("gen/auto.js"), "gen/auto.js kept when userConfig disables defaults");
    assert.ok(!erePaths.has("generated123.txt"), "POSIX [:digit:] ERE excludes generated123.txt");
    assert.ok(!erePaths.has("yarn.lock"), "POSIX [:alnum:] ERE excludes yarn.lock");
    assert.ok(!erePaths.has("user-skip/u.js"), "userConfig churn_exclude applied");

    mkdirSync(join(repo, "docs/conventions"), { recursive: true });
    writeFileSync(
      join(repo, "docs/conventions/improvement.yaml"),
      'churn_window: "60 days ago"\nchurn_exclude_defaults: true\n',
    );
    const teamWins = sb.runJson(repo, [
      "--user-config",
      JSON.stringify({
        churn_window: "30 days ago",
        churn_exclude_defaults: false,
        churn_exclude: ["(^|/)user-skip/"],
      }),
    ]);
    assert.equal(teamWins.window, "60 days ago", "team YAML churn_window overrides userConfig");
    assert.equal(teamWins.excluded_by_gitattributes, 1, "team YAML churn_exclude_defaults: true overrides userConfig");
    assert.ok(!teamWins.rows.some((r) => r.path === "user-skip/u.js"), "userConfig churn_exclude still unioned with team YAML");
    assert.ok(!teamWins.rows.some((r) => r.path === "gen/auto.js"), "team YAML re-enables .gitattributes exclusion");

    const badHome = sb.initRepo("bad-home");
    sb.commit(badHome, {
      date: isoDaysAgo(10),
      files: {
        "AGENTS.md": "<!-- BEGIN GENERATED: convention-home -->\nSee `.git`.\n<!-- END GENERATED: convention-home -->\n",
      },
    });
    assert.equal(resolveConventionHome(badHome), null, "shared resolver rejects .git segment");
  } finally {
    sb.cleanup();
  }
});

test("a quoted path with an emoji keeps its name in the ranking", { skip: process.platform === "win32" }, () => {
  const sb = makeSandbox();
  try {
    const repo = sb.initRepo("emoji");
    const name = 'a "\u{1F600}" b.js';
    sb.commit(repo, { date: isoDaysAgo(3), files: { [name]: "const a = 1;\n" } });
    assert.deepEqual(sb.runJson(repo, ["--no-config", "--since", "1 day ago"]).rows, []);
    sb.commit(repo, { files: { [name]: "const a = 2;\n" } });
    assert.deepEqual(sb.runJson(repo, ["--no-config", "--since", "1 day ago"]).rows.map((r) => r.path), [name]);
  } finally {
    sb.cleanup();
  }
});
