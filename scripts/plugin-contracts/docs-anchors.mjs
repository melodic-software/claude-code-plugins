import { isAbsolute, join, relative, sep } from "node:path";

import {
  guardLegacyFlatBaseline,
  loadShardedBaseline,
  shardNameForPath,
  writeShardedBaseline,
} from "../lib/sharded-baseline.mjs";
import { emptyResult } from "./context.mjs";

const DOCS_ANCHOR_RULE = "docs/review/skills-and-agents.md";
const DOCS_ANCHOR_BASELINE_DIR = "scripts/docs-anchor-baselines";
const DOCS_ANCHOR_LEGACY_BASELINE = "scripts/docs-anchor-baseline.txt";
const DOCS_ANCHOR_SKIPPED_DIRS = new Set(["evals", "fixtures", "vendor"]);
const ANCHORLESS_DOCS_LINK =
  /(?<!`)https?:\/\/(?:docs\.(?!google\.com\/)[A-Za-z0-9.-]+|[A-Za-z0-9.-]+\/docs)\/[^\s<>()[\]{}"'`#|*]*[^\s<>()[\]{}"'`#|*.,;:!?](?=[.,;:!?]*(?:[\s)>\]"'`|*]|$))/g;

function parseDocsAnchorRow(row) {
  const match = /^(\S+)\s+([1-9][0-9]*)$/.exec(row);
  if (!match) return null;
  return { key: match[1], path: match[1], value: Number(match[2]) };
}

function formatDocsAnchorRows(header, entries) {
  const rows = [...entries.entries()]
    .sort(([a], [b]) => (a < b ? -1 : a > b ? 1 : 0))
    .map(([rel, count]) => `${rel} ${count}`);
  return header + (rows.length > 0 ? `${rows.join("\n")}\n` : "");
}

function formatDocsAnchorSingle(entries) {
  return formatDocsAnchorRows(
    "# Shrink-only docs-anchor baseline for validate-plugin-contracts.mjs.\n" +
      "# Format: <repo-relative path> <line count>\n" +
      "# Regenerate only to shrink (--tighten-docs-anchor-baseline); never add rows or raise counts.\n",
    entries,
  );
}

function formatDocsAnchorShard(plugin, entries) {
  return formatDocsAnchorRows(
    `# Shrink-only docs-anchor baseline for plugin \`${plugin}\`.\n` +
      "# Format: <repo-relative path> <line count>\n" +
      "# Regenerate only to shrink (--tighten-docs-anchor-baseline); never add rows or raise counts.\n",
    entries,
  );
}

function collectAnchorlessLinks(content) {
  const hits = [];
  content.split(/\r?\n/).forEach((line, index) => {
    for (const [url] of line.matchAll(ANCHORLESS_DOCS_LINK)) {
      if (!/\.pdf$/i.test(url)) hits.push({ line: index + 1, url });
    }
  });
  return hits;
}

function isDocsAnchorCandidate(ctx, filePath) {
  const parts = ctx.pluginPathParts(filePath);
  if (
    parts.length < 3 ||
    (parts[1] !== "skills" && parts[1] !== "agents") ||
    !filePath.endsWith(".md")
  ) {
    return false;
  }
  return !parts.slice(2, -1).some((part) => DOCS_ANCHOR_SKIPPED_DIRS.has(part));
}

function scanFileDocsAnchors({ ctx, filePath, docsAnchorBaseline, docsAnchorCounts, advisories }) {
  if (!isDocsAnchorCandidate(ctx, filePath)) return;
  const content = ctx.read(filePath);
  if (!content.includes("http")) return;
  const hits = collectAnchorlessLinks(content);
  const count = new Set(hits.map((hit) => hit.line)).size;
  if (count === 0) return;
  const rel = relative(ctx.root, filePath).split(sep).join("/");
  docsAnchorCounts.set(rel, count);
  if (count <= (docsAnchorBaseline.get(rel) ?? 0)) return;
  for (const { line, url } of hits) {
    advisories.push(
      `${rel}:${line}: docs-page link ${url} has no section anchor; link the section the pointer rests on (${url}#<section>), per ${DOCS_ANCHOR_RULE}`,
    );
  }
}

export function scanDocsAnchors(ctx) {
  const docsAnchorEnv = ctx.env.DOCS_ANCHOR_BASELINE || "";
  const docsAnchorLegacyErr = guardLegacyFlatBaseline(
    ctx.root,
    DOCS_ANCHOR_LEGACY_BASELINE,
    DOCS_ANCHOR_BASELINE_DIR,
    docsAnchorEnv,
  );
  const docsAnchorBaselinePath = docsAnchorEnv
    ? isAbsolute(docsAnchorEnv)
      ? docsAnchorEnv
      : join(ctx.root, docsAnchorEnv)
    : join(ctx.root, DOCS_ANCHOR_BASELINE_DIR);
  const docsAnchorLabel = docsAnchorEnv || DOCS_ANCHOR_BASELINE_DIR;

  const loadedDocsAnchor = loadShardedBaseline(docsAnchorBaselinePath, {
    root: ctx.root,
    parseRow: parseDocsAnchorRow,
    formatHint: "`<path> <count>`",
  });
  const docsAnchorBaseline = loadedDocsAnchor.entries;
  const docsAnchorCounts = new Map();
  const advisories = [];

  for (const filePath of ctx.pluginFiles) {
    scanFileDocsAnchors({ ctx, filePath, docsAnchorBaseline, docsAnchorCounts, advisories });
  }

  return {
    docsAnchorLegacyErr,
    docsAnchorBaselinePath,
    docsAnchorLabel,
    loadedDocsAnchor,
    docsAnchorBaseline,
    docsAnchorCounts,
    advisories,
  };
}

export function tightenDocsAnchorBaselineFiles(scan) {
  const {
    docsAnchorLegacyErr,
    docsAnchorBaselinePath,
    docsAnchorLabel,
    loadedDocsAnchor,
    docsAnchorBaseline,
    docsAnchorCounts,
  } = scan;
  if (docsAnchorLegacyErr || loadedDocsAnchor.errors.length > 0) {
    const errors = [];
    if (docsAnchorLegacyErr) errors.push(docsAnchorLegacyErr);
    errors.push(...loadedDocsAnchor.errors);
    return { ok: false, errors };
  }
  const tightened = new Map();
  const changedShards = new Set();
  for (const [rel, allowed] of docsAnchorBaseline) {
    const shard = shardNameForPath(rel);
    const count = docsAnchorCounts.get(rel) ?? 0;
    if (count > 0) {
      const nextCount = Math.min(allowed, count);
      if (nextCount < allowed) changedShards.add(shard);
      tightened.set(rel, nextCount);
    } else {
      changedShards.add(shard);
    }
  }
  const shardCount = writeShardedBaseline(docsAnchorBaselinePath, tightened, {
    keyPath: (k) => k,
    formatSingle: formatDocsAnchorSingle,
    formatShard: formatDocsAnchorShard,
    changedShards,
  });
  const where =
    shardCount === null
      ? `in ${docsAnchorLabel}`
      : `across ${shardCount} plugin file(s) in ${docsAnchorLabel}`;
  return {
    ok: true,
    message: `validate-plugin-contracts: tightened docs-anchor baseline to ${tightened.size} row(s) ${where}`,
  };
}

export function checkDocsAnchors(ctx, scan = scanDocsAnchors(ctx)) {
  const result = emptyResult();
  if (scan.docsAnchorLegacyErr) result.failures.push(scan.docsAnchorLegacyErr);
  for (const err of scan.loadedDocsAnchor.errors) result.failures.push(err);
  result.advisories.push(...scan.advisories);

  const staleTarget = ctx.strictStale ? result.failures : result.advisories;
  for (const [rel, allowed] of scan.docsAnchorBaseline) {
    const count = scan.docsAnchorCounts.get(rel) ?? 0;
    if (count === 0) {
      staleTarget.push(
        `${scan.docsAnchorLabel}: stale row for ${rel}: it has no anchorless docs-page link now; remove the row (run --tighten-docs-anchor-baseline)`,
      );
    } else if (count < allowed) {
      staleTarget.push(
        `${scan.docsAnchorLabel}: stale row for ${rel}: ${count} line(s) carry an anchorless docs-page link, not ${allowed}; lower the row to ${count} (run --tighten-docs-anchor-baseline)`,
      );
    }
  }
  for (const emptyFile of scan.loadedDocsAnchor.emptyFiles) {
    staleTarget.push(
      `${emptyFile}: empty baseline file (0 rows); run --tighten-docs-anchor-baseline to remove it`,
    );
  }
  return result;
}
