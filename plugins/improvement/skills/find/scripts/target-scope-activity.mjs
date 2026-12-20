#!/usr/bin/env node
/**
 * Activity-ordered multi-repo targeting helper implementing docs/contracts/target-scope/README.md.
 *
 * Ranks resolved repository roots by 30-day non-merge commit count on origin/HEAD,
 * applies optional --top-active <N> truncation, and falls back cleanly on shallow
 * clones or unreadable origin/HEAD without failing the run.
 */

import { spawnSync } from "node:child_process";
import { existsSync, statSync } from "node:fs";
import { resolve } from "node:path";
import { pathToFileURL } from "node:url";

const DEFAULT_SINCE = "30 days ago";
const DEFAULT_REF = "origin/HEAD";

export class UsageError extends Error {
  constructor(message) {
    super(message);
    this.name = "UsageError";
  }
}

export function parseArgs(argv) {
  const opts = {
    repos: [],
    sortBy: null,
    topActive: null,
    since: DEFAULT_SINCE,
    ref: DEFAULT_REF,
    json: false,
    help: false,
  };
  for (let i = 0; i < argv.length; i += 1) {
    const arg = argv[i];
    if (arg === "-h" || arg === "--help") {
      opts.help = true;
    } else if (arg === "--json") {
      opts.json = true;
    } else if (arg === "--repo") {
      const value = argv[++i];
      if (!value) throw new UsageError("--repo needs a directory path");
      opts.repos.push(value);
    } else if (arg === "--sort-by") {
      const value = argv[++i];
      if (value !== "activity") throw new UsageError("--sort-by only supports 'activity'");
      opts.sortBy = value;
    } else if (arg === "--top-active") {
      const raw = argv[++i];
      if (!raw || !/^[1-9][0-9]*$/.test(raw)) {
        throw new UsageError("--top-active requires a positive integer");
      }
      opts.topActive = Number.parseInt(raw, 10);
      opts.sortBy = "activity";
    } else if (arg === "--since") {
      const value = argv[++i];
      if (!value) throw new UsageError("--since needs a value");
      opts.since = value;
    } else if (arg === "--ref") {
      const value = argv[++i];
      if (!value || value.startsWith("-")) {
        throw new UsageError("--ref needs a revision name not starting with '-'");
      }
      opts.ref = value;
    } else {
      throw new UsageError(`unknown option: ${arg}`);
    }
  }
  return opts;
}

function runGit(root, args) {
  return spawnSync("git", ["-C", root, ...args], {
    encoding: "utf8",
    stdio: ["ignore", "pipe", "pipe"],
    env: { ...process.env, GIT_TERMINAL_PROMPT: "0" },
  });
}

export function measureRepoActivity(repoPath, options = {}) {
  const since = options.since ?? DEFAULT_SINCE;
  const ref = options.ref ?? DEFAULT_REF;
  if (typeof ref !== "string" || ref.length === 0 || ref.startsWith("-")) {
    throw new UsageError("--ref needs a revision name not starting with '-'");
  }
  const absRoot = resolve(repoPath);
  if (!existsSync(absRoot) || !statSync(absRoot).isDirectory()) {
    return {
      repo: repoPath,
      commits_in_window: null,
      ranked: false,
      gap: {
        code: "repo-path-missing",
        surface: repoPath,
        detail: `directory does not exist: ${repoPath}`,
      },
    };
  }

  const shallow = runGit(absRoot, ["rev-parse", "--is-shallow-repository"]);
  if (shallow.status !== 0) {
    return {
      repo: repoPath,
      commits_in_window: null,
      ranked: false,
      gap: {
        code: "origin-head-unreadable",
        surface: repoPath,
        detail: (shallow.stderr || "not a git repository").trim(),
      },
    };
  }
  if (shallow.stdout.trim() === "true") {
    return {
      repo: repoPath,
      commits_in_window: null,
      ranked: false,
      gap: {
        code: "history-shallow",
        surface: repoPath,
        detail: `${repoPath} is a shallow clone; kept in input order after ranked repositories`,
      },
    };
  }

  const count = runGit(absRoot, [
    "rev-list",
    "--count",
    "--no-merges",
    `--since=${since}`,
    "--end-of-options",
    ref,
  ]);
  if (count.status !== 0 || !/^[0-9]+$/.test(count.stdout.trim())) {
    return {
      repo: repoPath,
      commits_in_window: null,
      ranked: false,
      gap: {
        code: "origin-head-unreadable",
        surface: repoPath,
        detail: `could not count commits on ${ref}: ${(count.stderr || "unreadable ref").trim()}`,
      },
    };
  }

  return {
    repo: repoPath,
    commits_in_window: Number.parseInt(count.stdout.trim(), 10),
    ranked: true,
    gap: null,
  };
}

export function rankRepositories(repos, options = {}) {
  const since = options.since ?? DEFAULT_SINCE;
  const sortBy = options.sortBy ?? null;
  const topActive = options.topActive ?? null;
  if (topActive !== null && (!Number.isInteger(topActive) || topActive < 1)) {
    throw new UsageError("--top-active requires a positive integer");
  }
  const activeSort = sortBy === "activity" || topActive !== null;
  if (!activeSort) {
    return {
      since,
      ordered: repos.map((repo) => ({ repo, commits_in_window: null, ranked: false })),
      gaps: [],
    };
  }

  const measured = repos.map((repo, index) => ({
    index,
    ...measureRepoActivity(repo, options),
  }));
  const ranked = measured
    .filter((entry) => entry.ranked)
    .sort((a, b) => b.commits_in_window - a.commits_in_window || a.index - b.index);
  const fallback = measured
    .filter((entry) => !entry.ranked)
    .sort((a, b) => a.index - b.index);

  const combined = [...ranked, ...fallback];
  const sliced = topActive !== null ? combined.slice(0, topActive) : combined;
  const gaps = measured.filter((entry) => entry.gap !== null).map((entry) => entry.gap);

  return {
    since,
    ordered: sliced.map(({ repo, commits_in_window, ranked: isRanked }) => ({
      repo,
      commits_in_window,
      ranked: isRanked,
    })),
    gaps,
  };
}

function main(argv) {
  try {
    const opts = parseArgs(argv);
    if (opts.help) {
      console.log(
        "usage: target-scope-activity.mjs [--repo <dir>]... [--sort-by activity] [--top-active <N>] [--since <window>] [--ref <ref>] [--json]",
      );
      return 0;
    }
    const result = rankRepositories(opts.repos, opts);
    if (opts.json) {
      console.log(JSON.stringify(result, null, 2));
    } else {
      for (const entry of result.ordered) {
        const suffix = entry.ranked ? `\t${entry.commits_in_window}` : "\tunranked";
        console.log(`${entry.repo}${suffix}`);
      }
      for (const gap of result.gaps) {
        console.error(`gap: ${gap.code} (${gap.surface}): ${gap.detail}`);
      }
    }
    return 0;
  } catch (err) {
    const message = err instanceof Error ? err.message : String(err);
    console.error(`target-scope-activity.mjs: ${message}`);
    return 2;
  }
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  process.exit(main(process.argv.slice(2)));
}
