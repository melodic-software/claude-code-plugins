#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { lstatSync, readdirSync, readFileSync } from "node:fs";
import { basename, dirname, isAbsolute, join, resolve as resolvePath } from "node:path";
import { parseArgs } from "node:util";

import { escapes, fileState } from "../lib/config-cascade.mjs";
import { parse } from "../lib/yaml-subset.mjs";
import { isMain, resolveSettings } from "./settings.mjs";

export const SECTIONS = [
  "Property",
  "Harm",
  "Tool and why",
  "Bounds and assumptions",
  "Not covered",
  "Run",
  "Reading a result",
  "Updating",
];
const CHECK_KEYS = ["id", "covers", "commit", "command", "seeded_break"];
const SHA = /^(?:[0-9a-f]{40}|[0-9a-f]{64})$/;
const STALE = ["warn", "fail"];
const GIT_ENV = { ...process.env, GIT_NO_LAZY_FETCH: "1" };

const git = (dir, args) => {
  const r = spawnSync("git", ["-C", dir, "-c", "core.quotepath=off", ...args], {
    encoding: "utf8",
    maxBuffer: 1 << 28,
    env: GIT_ENV,
  });
  return { ok: r.status === 0, out: r.stdout ?? "" };
};
const q = (s) => JSON.stringify(s);
const lines = (text) => text.split("\0").filter(Boolean);
const kind = (p) => {
  try {
    const st = lstatSync(p);
    return st.isSymbolicLink() ? "link" : st.isDirectory() ? "dir" : st.isFile() ? "file" : "other";
  } catch {
    return null;
  }
};
const isMapping = (v) => v !== null && typeof v === "object" && !Array.isArray(v);
const text = (v) => typeof v === "string" && v.trim() !== "";

const tokens = (pattern) => {
  const out = [];
  for (let i = 0; i < pattern.length; i++) {
    const c = pattern[i];
    if (c !== "*") {
      out.push(c === "?" ? { t: "one" } : { t: "lit", c });
      continue;
    }
    let n = 1;
    while (pattern[i + 1] === "*") {
      n++;
      i++;
    }
    if (n === 1) out.push({ t: "seg" });
    else if (pattern[i + 1] === "/") {
      i++;
      out.push({ t: "dirs" });
    } else out.push({ t: "all" });
  }
  return out;
};

const STEPS = {
  dirs: (_, c) => (c === "/" ? "stay" : "inside"),
  lit: (tok, c) => (tok.c === c ? "advance" : null),
  one: (_, c) => (c === "/" ? null : "advance"),
  seg: (_, c) => (c === "/" ? null : "stay"),
  all: () => "stay",
};

const compileGlob = (pattern) => {
  const toks = tokens(pattern);
  const m = toks.length;
  const mid = m + 1;
  const close = (set) => {
    const stack = [...set];
    while (stack.length) {
      const i = stack.pop();
      if (i < m && toks[i].t !== "lit" && toks[i].t !== "one" && !set.has(i + 1)) {
        set.add(i + 1);
        stack.push(i + 1);
      }
    }
    return set;
  };
  const after = (state, c) => {
    const i = state >= mid ? state - mid : state;
    const next = i === m ? null : STEPS[toks[i].t](toks[i], c);
    if (next === "stay") return i;
    if (next === "advance") return i + 1;
    return next === "inside" ? mid + i : null;
  };
  return (path) => {
    let states = close(new Set([0]));
    for (const c of path) {
      const next = new Set([...states].map((state) => after(state, c)).filter((i) => i !== null));
      if (next.size === 0) return false;
      states = close(next);
    }
    return states.has(m);
  };
};
export const globMatch = (pattern, path) => compileGlob(pattern)(path);
const matcher = (pattern) => {
  if (/[*?]/.test(pattern)) return compileGlob(pattern);
  const plain = pattern.replace(/\/+$/, "");
  return (file) => file === plain || file.startsWith(`${plain}/`);
};

export const frontmatter = (body) => {
  const all = body.split(/\r?\n/);
  if (all[0] !== "---") return null;
  const end = all.indexOf("---", 1);
  if (end === -1) return null;
  const keys = {};
  let current = null;
  for (const line of all.slice(1, end)) {
    const m = line.match(/^([A-Za-z0-9_-]+):\s*(.*)$/);
    if (m) {
      current = m[1];
      const raw = m[2].trim();
      keys[current] = /^[|>][+-]?$/.test(raw) ? "" : raw.replace(/^(["'])(.*)\1$/, "$2");
    } else if (current && /^\s+\S/.test(line))
      keys[current] = `${keys[current]} ${line.trim()}`.trim();
  }
  return keys;
};

export const sections = (body) => {
  const found = new Map();
  let fence = null;
  let current = null;
  for (const line of body.split(/\r?\n/)) {
    const f = line.match(/^\s*(`{3,}|~{3,})/);
    if (f) {
      if (!fence) fence = f[1];
      else if (line.trim().startsWith(fence)) fence = null;
    }
    const h = !fence && !f && line.match(/^## (.+?)\s*$/);
    if (h) {
      current = h[1];
      found.set(current, "");
    } else if (current) found.set(current, `${found.get(current)}${line}\n`);
  }
  return found;
};

const givesCommand = (run, command) =>
  run.split("\n").some((line) => {
    const l = line.trim().replace(/^[-*]\s+/, "");
    return l === command || l === `\`${command}\``;
  });

const repoRelative = (p) =>
  typeof p === "string" &&
  p.trim() !== "" &&
  !isAbsolute(p) &&
  !/^[A-Za-z]:/.test(p) &&
  !p.split(/[\\/]/).includes("..");

const byText = (a, b) => (a < b ? -1 : a > b ? 1 : 0);

const isSha = (v) => typeof v === "string" && SHA.test(v);
const isGiven = (v) => v !== undefined && v !== null;
const isPathList = (v) => Array.isArray(v) && v.length > 0 && v.every(text);

const outsideModelProblems = (paths) => {
  if (paths === undefined) return [];
  if (!Array.isArray(paths)) return ["outside_model: must be a list of paths"];
  return paths
    .filter((p) => !repoRelative(p))
    .map((p) => `outside_model: ${q(p)} must be a repository-relative path with no .. segment`);
};

const FIELD_RULES = [
  ["covers", isPathList, "must be a list of at least one path"],
  ["commit", isSha, "must be a full commit id"],
  ["command", text, "must be a non-empty string"],
];
const BREAK_RULES = [
  ["change", text, "must be a non-empty string"],
  ["caught", (v) => typeof v === "boolean", "must be true or false"],
  ["commit", isSha, "must be a full commit id"],
];

const idProblems = (id, ids) => {
  if (!isGiven(id)) return [];
  if (!text(id)) return ["id: must be a non-empty string"];
  const repeated = ids.has(id);
  ids.add(id);
  return repeated ? [`id: ${q(id)} is not unique`] : [];
};

const seededBreakProblems = (seeded) => {
  if (!isGiven(seeded)) return [];
  if (!isMapping(seeded)) return ["seeded_break: expected a mapping"];
  return BREAK_RULES.filter(([key, holds]) => !holds(seeded[key])).map(
    ([key, , rule]) => `seeded_break.${key}: ${rule}`,
  );
};

const entryProblems = (entry, ids) => {
  if (!isMapping(entry)) return ["expected a mapping"];
  return [
    ...CHECK_KEYS.filter((key) => !isGiven(entry[key])).map((key) => `${key}: missing`),
    ...idProblems(entry.id, ids),
    ...FIELD_RULES.filter(([key, holds]) => isGiven(entry[key]) && !holds(entry[key])).map(
      ([key, , rule]) => `${key}: ${rule}`,
    ),
    ...(entry.on_stale === undefined || STALE.includes(entry.on_stale)
      ? []
      : ["on_stale: must be warn or fail"]),
    ...seededBreakProblems(entry.seeded_break),
  ];
};

const syncProblems = (data) => {
  if (!isMapping(data)) return ["sync.yaml: expected a mapping with a checks: list"];
  if (!Array.isArray(data.checks) || data.checks.length === 0)
    return ["sync.yaml: checks: must be a list of at least one check"];
  const ids = new Set();
  return [
    ...outsideModelProblems(data.outside_model),
    ...data.checks.flatMap((entry, i) =>
      entryProblems(entry, ids).map((problem) => `checks[${i}]: ${problem}`),
    ),
  ].map((problem) => `sync.yaml: ${problem}`);
};

const readGuarded = (path, label, fail) => {
  const state = fileState(path);
  if (state.refused) {
    fail(`${label}: ${state.refused}`);
    return undefined;
  }
  return state.ok ? readFileSync(path, "utf8") : null;
};

const checkBody = (name, body, fail) => {
  const fm = frontmatter(body);
  if (fm) {
    if (fm.name !== name) fail(`frontmatter: name must be ${q(name)}, the folder's name`);
    if (!text(fm.description)) fail("frontmatter: description: missing");
  } else fail("frontmatter: missing; SKILL.md must open with a --- block");
  if (!name.startsWith("formal-"))
    fail("folder: a formal-area skill's folder is named formal-<area>");
  const found = sections(body);
  for (const s of SECTIONS) if (!found.has(s)) fail(`section: ## ${s} missing`);
  const order = [...found.keys()].filter((s) => SECTIONS.includes(s));
  const expected = SECTIONS.filter((s) => found.has(s));
  if (order.join("\n") !== expected.join("\n"))
    fail(
      `section: out of order; the contract's order is ${expected.map((s) => `## ${s}`).join(", ")}`,
    );
  return found;
};

const readSync = (dir, fail) => {
  const raw = readGuarded(join(dir, "sync.yaml"), "sync.yaml", fail);
  if (raw === undefined) return null;
  if (raw === null) {
    fail("sync.yaml: missing");
    return null;
  }
  let data;
  try {
    data = parse(raw);
  } catch (error) {
    fail(`sync.yaml: not valid: line ${error.line ?? "?"}: ${error.message}`);
    return null;
  }
  const problems = syncProblems(data);
  for (const p of problems) fail(p);
  return problems.length ? null : data;
};

const ancestry = (projectDir) => {
  const known = new Map();
  const exists = (commit) => {
    if (!known.has(commit))
      known.set(commit, git(projectDir, ["cat-file", "-e", `${commit}^{commit}`]).ok);
    return known.get(commit);
  };
  return (commit, ref) =>
    exists(commit) && git(projectDir, ["merge-base", "--is-ancestor", commit, ref]).ok;
};

const checkDefaultBranch = (entry, ctx, isAncestor, fail) => {
  for (const [label, commit] of [
    ["sync commit", entry.commit],
    ["seeded-break commit", entry.seeded_break.commit],
  ])
    if (!isAncestor(commit, ctx.defaultRef))
      fail(
        `${label} ${commit} is not on the default branch ${q(ctx.defaultLabel)}; a squash or rebase merge will discard it`,
      );
};

const checkDrift = (projectDir, entry, tests, onStale, { fail, warn }) => {
  const diff = git(projectDir, [
    "diff",
    "--no-ext-diff",
    "--no-textconv",
    "--no-renames",
    "--name-only",
    "-z",
    entry.commit,
    "HEAD",
  ]);
  if (!diff.ok) {
    fail(
      `git could not compare sync commit ${entry.commit} with HEAD, so a change to covered code cannot be ruled out; fetch the repository's full history`,
    );
    return;
  }
  const stale = lines(diff.out)
    .filter((f) => tests.some((t) => t(f)))
    .sort();
  if (stale.length === 0) return;
  const report = (entry.on_stale ?? onStale) === "fail" ? fail : warn;
  report(
    `covered code changed since sync commit ${entry.commit.slice(0, 12)}: ${stale.map(q).join(", ")}; run /formal-verification:specify refresh`,
  );
};

const checkEntry = (projectDir, entry, run, ctx, { isAncestor, fail, warn }) => {
  if (run !== null && !givesCommand(run, entry.command))
    fail("no run command: ## Run does not give its command on a line of its own");
  const ancestor = isAncestor(entry.commit, "HEAD");
  if (!ancestor) fail(`sync commit ${entry.commit} is not an ancestor of HEAD`);
  if (ctx.defaultRef) checkDefaultBranch(entry, ctx, isAncestor, fail);
  const tests = entry.covers.map(matcher);
  for (const [i, pattern] of entry.covers.entries())
    if (!ctx.headFiles.some(tests[i])) fail(`covered path ${q(pattern)} is missing at HEAD`);
  if (ancestor) checkDrift(projectDir, entry, tests, ctx.onStale, { fail, warn });
};

const checkSkill = (projectDir, dir, ctx, report) => {
  const name = basename(dir);
  const fail = (msg) => report("FAIL", name, msg);
  if (kind(dir) !== "dir") {
    fail("folder: is a symlink or not a folder; the check reads only real folders");
    return;
  }
  const body = readGuarded(join(dir, "SKILL.md"), "SKILL.md", fail);
  if (body === null) fail("SKILL.md: missing");
  const run = typeof body === "string" ? (checkBody(name, body, fail).get("Run") ?? "") : null;
  const data = readSync(dir, fail);
  if (!data) return;
  const isAncestor = ancestry(projectDir);
  for (const entry of data.checks) {
    const at = `check ${q(entry.id)}`;
    checkEntry(projectDir, entry, run, ctx, {
      isAncestor,
      fail: (msg) => fail(`${at}: ${msg}`),
      warn: (msg) => report("WARN", name, `${at}: ${msg}`),
    });
  }
};

const defaultCommit = (projectDir, ref, report) => {
  if (ref === undefined) return null;
  const resolved =
    !ref.startsWith("-") &&
    git(projectDir, ["rev-parse", "--verify", "-q", "--end-of-options", `${ref}^{commit}`]);
  if (resolved && resolved.ok) return resolved.out.trim();
  report(
    "WARN",
    "default-ref",
    `${q(ref)} does not resolve to a commit here; the default-branch check is skipped`,
  );
  return null;
};

const isOutside = (path, projectDir) => {
  let at = path;
  while (kind(at) === null && dirname(at) !== at) at = dirname(at);
  return escapes(at, projectDir);
};

const skillFolders = (projectDir, skillsDir, targets, report) => {
  const entries = ["dir", "link"].includes(kind(skillsDir)) ? readdirSync(skillsDir).sort() : [];
  const dirs = [];
  for (const t of targets) {
    const d = resolvePath(projectDir, t);
    if (isOutside(d, projectDir)) report("FAIL", t, "is outside the repository");
    else dirs.push(d);
  }
  for (const e of entries) {
    const d = join(skillsDir, e);
    if (e.startsWith("formal-") || kind(d) !== "dir") continue;
    if (kind(join(d, "sync.yaml")) !== null || kind(join(d, "model")) === "dir")
      report(
        "WARN",
        e,
        "verification skill outside the contract: it holds a sync.yaml or model/ but is not named formal-<area>",
      );
  }
  if (targets.length > 0) return dirs;
  return entries.filter((e) => e.startsWith("formal-")).map((e) => join(skillsDir, e));
};

export const check = (
  projectDir,
  targets = [],
  { home, skillsDir: skillsOption, defaultRef } = {},
) => {
  const out = [];
  const report = (level, name, msg) => out.push(`${level} ${q(name)}: ${msg}`);
  const top = git(projectDir, ["rev-parse", "--show-toplevel"]);
  if (!top.ok || !git(projectDir, ["rev-parse", "--verify", "-q", "HEAD^{commit}"]).ok)
    return { code: 2, out: ["formal-verification check: not a git work tree with a HEAD commit"] };
  const settings = resolveSettings(projectDir, home);
  const skillsRel = skillsOption ?? settings.values.skills_dir;
  const skillsDir = resolvePath(projectDir, skillsRel);
  const ctx = {
    onStale: settings.values.check.on_stale,
    headFiles: [],
    defaultRef: defaultCommit(projectDir, defaultRef, report),
    defaultLabel: defaultRef,
  };
  let dirs = [];
  if (isOutside(skillsDir, projectDir)) {
    out.push(`FAIL settings: the skills folder ${q(skillsRel)} is outside the repository`);
  } else {
    dirs = skillFolders(projectDir, skillsDir, targets, report);
    if (dirs.length)
      ctx.headFiles = lines(
        git(projectDir, ["ls-tree", "-r", "-z", "--name-only", "--full-tree", "HEAD"]).out,
      );
    for (const d of [...dirs].sort(byText)) checkSkill(projectDir, d, ctx, report);
  }
  for (const layer of settings.layers)
    for (const error of layer.errors ?? []) out.push(`WARN settings: ${q(error)}`);
  const failures = out.filter((l) => l.startsWith("FAIL ")).length;
  const warnings = out.filter((l) => l.startsWith("WARN ")).length;
  const counted =
    dirs.length === 0
      ? `no formal-<area> skill under ${q(skillsRel)}`
      : `${dirs.length} formal-<area> skill(s)`;
  out.push(`formal-verification check: ${counted}, ${failures} failure(s), ${warnings} warning(s)`);
  return { code: failures ? 1 : 0, out };
};

if (isMain(import.meta.url)) {
  let parsed;
  try {
    parsed = parseArgs({
      allowPositionals: true,
      options: {
        "project-dir": { type: "string" },
        home: { type: "string" },
        "skills-dir": { type: "string" },
        "default-ref": { type: "string" },
      },
    });
  } catch (error) {
    console.error(
      `${error.message}\nusage: check.mjs [--project-dir DIR] [--home DIR] [--skills-dir DIR] [--default-ref REF] [SKILL_DIR...]`,
    );
    process.exit(2);
  }
  const { code, out } = check(
    resolvePath(parsed.values["project-dir"] ?? process.cwd()),
    parsed.positionals,
    {
      home: parsed.values.home,
      skillsDir: parsed.values["skills-dir"],
      defaultRef: parsed.values["default-ref"],
    },
  );
  process.stdout.write(`${out.join("\n")}\n`);
  process.exit(code);
}
