#!/usr/bin/env node

import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import { readdirSync, readFileSync, realpathSync, statSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";

const DEFAULT_TIERS = ["CRITICAL", "IMPORTANT", "SUGGESTION"];
const CONFIDENCES = ["high", "medium", "low", "unscored"];
const DIGEST_CHARS = 12;
const CONTRACT_HEADINGS = ["Findings", "By dimension", "By axis", "Unparsed", "Surfaces", "Dismissed", "Evidence"];
const COLUMNS = { rank: "Rank", tier: "Tier", confidence: "Confidence", location: "Location", surfaces: "Surface(s)", finding: "Finding", action: "Action" };

function usage(message) {
  process.stderr.write(`fix-pass-merge-set: ${message}\nusage: fix-pass-merge-set.mjs --dir <findings directory> (--checkout <worktree> | --branch <branch name>) [--tiers <most severe first, comma-separated>]\n`);
  process.exit(2);
}

function parseArgs(argv) {
  const opts = {};
  const names = { "--dir": "dir", "--branch": "branch", "--checkout": "checkout", "--tiers": "tiers" };
  for (let i = 0; i < argv.length; i++) {
    const name = names[argv[i]];
    if (!name) usage(`unknown argument ${JSON.stringify(argv[i])}`);
    if (i + 1 >= argv.length) usage(`${argv[i]} needs a value`);
    opts[name] = argv[++i];
  }
  if (!opts.dir) usage("--dir is required");
  if (!opts.branch === !opts.checkout) usage("give exactly one of --checkout and --branch");
  if (opts.tiers !== undefined) {
    opts.tiers = opts.tiers.split(",").map((t) => t.trim()).filter(Boolean);
    if (!opts.tiers.length) usage("--tiers needs at least one tier");
  }
  if (opts.checkout) {
    const git = spawnSync("git", ["-C", opts.checkout, "branch", "--show-current"], { encoding: "utf8" });
    opts.branch = git.status === 0 ? git.stdout.trim() : "";
    if (!opts.branch) usage(`--checkout ${JSON.stringify(opts.checkout)} has no current branch: ${(git.stderr ?? "").trim() || "detached HEAD"}`);
  }
  return opts;
}

export const digestOf = (bytes) => createHash("sha256").update(bytes).digest("hex").slice(0, DIGEST_CHARS);

const unquote = (v) => (v.length >= 2 && (v[0] === '"' || v[0] === "'") && v.at(-1) === v[0] ? v.slice(1, -1) : v);

export function frontmatter(text) {
  const lines = text.split(/\r?\n/);
  if (lines[0] !== "---") return null;
  const end = lines.indexOf("---", 1);
  if (end < 0) return null;
  const fm = {};
  let list = null;
  let item = null;
  for (const line of lines.slice(1, end)) {
    const top = /^([A-Za-z0-9_-]+):(?:[ \t]+(.*))?$/.exec(line);
    if (top) {
      const value = (top[2] ?? "").trim();
      list = null;
      if (top[1] === "source-findings" && value === "") {
        list = fm[top[1]] = [];
      } else {
        fm[top[1]] = unquote(value);
      }
      continue;
    }
    if (!list) continue;
    const entry = /^\s*-\s+(.*)$/.exec(line);
    const body = entry ? entry[1] : /^\s+(\S.*)$/.exec(line)?.[1];
    if (body === undefined) continue;
    const pair = /^([A-Za-z0-9_-]+):(?:[ \t]+(.*))?$/.exec(body);
    if (entry) {
      item = pair ? {} : unquote(body.trim());
      list.push(item);
    }
    if (pair && item && typeof item === "object") item[pair[1]] = unquote((pair[2] ?? "").trim());
  }
  return fm;
}

const ISO = /^(\d{4})-(\d{2})-(\d{2})T(\d{2}):(\d{2})(?::(\d{2})(?:\.(\d+))?)?(Z|([+-])(\d{2}):?(\d{2}))$/;

/** The instant as [whole epoch seconds, fraction digits], or null when unreadable. */
export function instant(value) {
  const m = typeof value === "string" ? ISO.exec(value.trim()) : null;
  if (!m) return null;
  const [y, mo, d, h, mi, s] = [1, 2, 3, 4, 5, 6].map((i) => Number(m[i] ?? 0));
  if (mo < 1 || mo > 12 || h > 23 || mi > 59 || s > 59) return null;
  const ms = Date.UTC(y, mo - 1, d, h, mi, s);
  if (new Date(ms).getUTCDate() !== d) return null;
  let offset = 0;
  if (m[8] !== "Z") {
    if (Number(m[10]) > 23 || Number(m[11]) > 59) return null;
    offset = (m[9] === "-" ? -1 : 1) * (Number(m[10]) * 3600 + Number(m[11]) * 60);
  }
  return [ms / 1000 - offset, m[7] ?? ""];
}

/** True only when both values are readable and a is strictly the earlier instant. */
export function strictlyOlder(a, b) {
  const x = instant(a);
  const y = instant(b);
  if (!x || !y) return false;
  if (x[0] !== y[0]) return x[0] < y[0];
  const width = Math.max(x[1].length, y[1].length);
  return x[1].padEnd(width, "0") < y[1].padEnd(width, "0");
}

const baseName = (p) => p.split(/[\\/]/).at(-1);

/** The entries of a record's source-findings value, each { name, digest } with digest undefined when absent. */
export function recordEntries(value) {
  if (typeof value === "string") return value.trim() ? [{ name: baseName(value.trim()), digest: undefined }] : [];
  if (!Array.isArray(value)) return [];
  return value.map((e) => (typeof e === "string" ? { name: e, digest: undefined } : { name: e.name, digest: Object.hasOwn(e, "sha256") ? e.sha256 : undefined }));
}

/** Which entry of a record subtracts the candidate, or null. */
export function subtractedBy(candidate, record) {
  for (const entry of recordEntries(record.fm["source-findings"])) {
    if (entry.name !== candidate.name) continue;
    if (entry.digest !== undefined) {
      const d = entry.digest.trim().toLowerCase();
      if (d.length >= DIGEST_CHARS && d.slice(0, DIGEST_CHARS) === candidate.sha256) return "digest";
    } else if (strictlyOlder(candidate.fm.date, record.fm.date)) {
      return "name-older";
    }
  }
  return null;
}

const byBytes = (a, b) => Buffer.compare(Buffer.from(a), Buffer.from(b));

function readDir(dir, skipped) {
  let names;
  try {
    names = readdirSync(dir);
  } catch (err) {
    if (err.code === "ENOENT") return null;
    throw err;
  }
  return names.sort(byBytes).filter((name) => {
    if (!name.endsWith(".md")) return false;
    try {
      if (statSync(join(dir, name)).isFile()) return true;
      skipped.push({ name, reason: "not a regular file" });
    } catch (err) {
      skipped.push({ name, reason: err.code ?? err.message });
    }
    return false;
  });
}

/** Each contract section's lines, keyed by heading, with the preamble before the first heading under "". Only the first
 * occurrence of a contract heading opens a section; inside Unparsed every other line, headings included, is raw text. */
function sections(text) {
  const out = { "": [] };
  let current = "";
  for (const line of text.split(/\r?\n/)) {
    const h = line.startsWith("## ") ? line.slice(3).trimEnd() : null;
    const opens = h !== null && CONTRACT_HEADINGS.includes(h) && !Object.hasOwn(out, h);
    if (opens) {
      current = h;
      out[current] = [];
    } else if (h !== null && current !== "Unparsed") {
      current = null;
    } else if (current !== null) {
      out[current].push(line);
    }
  }
  return out;
}

const unpad = (cell) => cell.replace(/^ /, "").replace(/ $/, "");

/** Cells of one table row: split on unescaped pipes, `\|` unescaped, one padding space stripped from each side. */
export function cells(line) {
  const out = [];
  let cell = "";
  const body = line.trim().replace(/^\|/, "");
  for (let i = 0; i < body.length; i++) {
    if (body[i] === "\\" && body[i + 1] === "|") {
      cell += "|";
      i++;
    } else if (body[i] === "|") {
      out.push(unpad(cell));
      cell = "";
    } else {
      cell += body[i];
    }
  }
  if (cell.trim() !== "") out.push(unpad(cell));
  return out;
}

function findingsTable(lines) {
  const rows = [];
  let header = null;
  for (const line of lines) {
    if (!line.trim().startsWith("|")) continue;
    const c = cells(line);
    if (!header) {
      header = c.map((x) => x.trim());
      continue;
    }
    if (c.every((x) => /^:?-+:?$/.test(x.trim()))) continue;
    const at = (key) => c[header.indexOf(COLUMNS[key])] ?? "";
    rows.push({
      rank: Number(at("rank").trim()),
      tier: at("tier").trim(),
      confidence: at("confidence").trim(),
      location: at("location"),
      surfaces: at("surfaces").split(",").map((s) => s.trim()).filter(Boolean),
      finding: at("finding"),
      action: at("action").trim(),
    });
  }
  const parsed = header !== null && ["location", "finding"].every((k) => header.includes(COLUMNS[k]));
  return { parsed, rows: parsed ? rows : [] };
}

function applyDismissed(rows, lines, file, unmatched) {
  for (const line of lines) {
    if (!line.trim()) continue;
    const m = /^- (\d+), (.+?): (.*)$/.exec(line.trim());
    if (!m) {
      unmatched.push({ file, line: line.trim() });
      continue;
    }
    const [, rank, location, reason] = m;
    const at = (r) => r.location.trim() === location.trim();
    const exact = rows.filter((r) => r.rank === Number(rank) && at(r));
    const hit = exact.length ? exact : rows.filter(at);
    if (!hit.length) unmatched.push({ file, line: line.trim() });
    for (const r of hit) r.reasons.push(reason);
  }
}

const level = (order, value) => {
  const i = order.indexOf(value);
  return i < 0 ? order.length : i;
};
const higher = (order, a, b) => (level(order, b) < level(order, a) ? b : a);

export function buildMergeSet(dir, branch, { tiers = DEFAULT_TIERS } = {}) {
  const result = { branch, searched: dir, directoryFound: false, set: [], unadmitted: [], skipped: [], subtracted: [], rows: [], unparsed: [], surfaces: [], dismissedUnmatched: [] };
  const names = readDir(dir, result.skipped);
  result.directoryFound = names !== null;
  if (!names) return result;
  const files = [];
  for (const name of names) {
    let bytes;
    try {
      bytes = readFileSync(join(dir, name));
    } catch (err) {
      result.skipped.push({ name, reason: err.code ?? err.message });
      continue;
    }
    const text = bytes.toString("utf8");
    files.push({ name, text, sha256: digestOf(bytes), fm: frontmatter(text) ?? {} });
  }
  const records = files.filter((f) => f.fm.type === "fix-pass-record" && f.fm.branch === branch);
  const candidates = files.filter((f) => f.fm.type === "review-findings" && f.fm.branch === branch);
  const kept = [];
  for (const c of candidates) {
    let hit = null;
    for (const r of records) {
      const match = subtractedBy(c, r);
      if (match) {
        hit = { name: c.name, record: r.name, match };
        break;
      }
    }
    if (hit) result.subtracted.push(hit);
    else kept.push(c);
  }
  kept.sort((a, b) => byBytes(a.name, b.name));

  const merged = new Map();
  const admitted = [];
  for (const file of kept) {
    file.sections = sections(file.text);
    file.table = findingsTable(file.sections.Findings ?? []);
    if (file.table.parsed) admitted.push(file);
    else result.unadmitted.push({ name: file.name, sha256: file.sha256, reason: "no parseable ## Findings table" });
  }
  admitted.forEach((file, fileIndex) => {
    const sec = file.sections;
    const table = file.table;
    result.set.push({ name: file.name, sha256: file.sha256, date: file.fm.date ?? null, tier: file.fm.tier || "unstated", degraded: sec[""].find((l) => /^>\s*DEGRADED:/.test(l)) ?? null });
    const rows = table.rows.map((r) => ({ ...r, reasons: [] }));
    applyDismissed(rows, sec.Dismissed ?? [], file.name, result.dismissedUnmatched);
    for (const r of rows) {
      const key = `${r.location}\u0000${r.finding}`;
      const m = merged.get(key);
      if (!m) {
        merged.set(key, {
          tier: r.tier, confidence: r.confidence, location: r.location, finding: r.finding,
          surfaces: [...r.surfaces], actions: r.action ? [r.action] : [], dismissed: r.reasons.length > 0,
          reasons: r.reasons.map((reason) => ({ file: file.name, reason })), sources: [file.name], order: [fileIndex, r.rank],
        });
        continue;
      }
      m.tier = higher(tiers, m.tier, r.tier);
      m.confidence = higher(CONFIDENCES, m.confidence, r.confidence);
      for (const s of r.surfaces) if (!m.surfaces.includes(s)) m.surfaces.push(s);
      if (r.action && !m.actions.includes(r.action)) m.actions.push(r.action);
      if (r.reasons.length) m.dismissed = true;
      for (const reason of r.reasons) m.reasons.push({ file: file.name, reason });
      if (!m.sources.includes(file.name)) m.sources.push(file.name);
    }
    const unparsed = (sec.Unparsed ?? []).join("\n").trim();
    if (unparsed) result.unparsed.push({ file: file.name, text: unparsed });
    const surfaces = (sec.Surfaces ?? []).join("\n").trim();
    if (surfaces) result.surfaces.push({ file: file.name, text: surfaces });
  });

  result.rows = [...merged.values()]
    .sort((a, b) => level(tiers, a.tier) - level(tiers, b.tier) || level(CONFIDENCES, a.confidence) - level(CONFIDENCES, b.confidence) || a.order[0] - b.order[0] || a.order[1] - b.order[1])
    .map(({ order, ...row }, i) => ({ rank: i + 1, ...row }));
  return result;
}

if (process.argv[1] && realpathSync(process.argv[1]) === realpathSync(fileURLToPath(import.meta.url))) {
  const opts = parseArgs(process.argv.slice(2));
  try {
    process.stdout.write(`${JSON.stringify(buildMergeSet(opts.dir, opts.branch, { tiers: opts.tiers }), null, 2)}\n`);
  } catch (err) {
    process.stderr.write(`fix-pass-merge-set: could not read ${JSON.stringify(opts.dir)}: ${err.code ?? err.message}\n`);
    process.exit(1);
  }
}
