// GENERATED from lib/git-hooks/retirement.mjs by scripts/sync-shared-copies.sh. Do not edit this copy:
// edit the canonical source, then rerun the script.
import { existsSync, rmSync } from "node:fs";
import path from "node:path";
import {
  assetName,
  CONFIG_HOOK_EVENTS,
  configBool,
  configEntries,
  configHookDir,
  configPath,
  declineKey,
  dirNames,
  escapeRe,
  fileLines,
  git,
  hookName,
  INCLUDE_FILE,
  isDeclined,
  LIB_NAME,
  layout,
  lefthookFile,
  lf,
  posix,
  readText,
  realOr,
  SCRIPT_RE,
  SHARED_DIR,
  scopesFor,
  symlinkOnPath,
  writeIfChanged,
} from "./common.mjs";
import { readStamp, stampHash } from "./manifest.mjs";

function leftoverSources(plugin) {
  const out = [];
  for (const entry of plugin.entries) {
    for (const from of plugin.earlierNames) out.push({ entry, from, fromEntry: entry.name, artifacts: true });
  }
  for (const rule of plugin.earlierEntries) {
    rule.to.forEach((name, i) => {
      const entry = plugin.entries.find((e) => e.name === name);
      for (const from of [plugin.name, ...plugin.earlierNames]) out.push({ entry, from, fromEntry: rule.from, artifacts: i === 0 });
    });
  }
  return out;
}

function leftoverRoots(info, plugin) {
  const shared = path.join(info.top, SHARED_DIR);
  return new Set([
    ...scopesFor(info).map(({ scope, manager }) => layout(info, scope, manager).root),
    shared,
    path.join(shared, "local"),
    path.join(path.dirname(path.dirname(info.excludeFile)), "hooks"),
    path.dirname(configHookDir(plugin)),
  ]);
}

const retiredStub = (plugin, r) => `#!/bin/sh\n# ${plugin.name} ${r.name} retired\nexit 0\n`;
const isRetiredStub = (text, plugin, r) => text !== null && lf(text) === retiredStub(plugin, r);
const indentOf = (line) => line.length - line.trimStart().length;

function retiredCopyIntact(script, stamp, r) {
  const dir = path.dirname(script);
  const lib = readText(path.join(dir, LIB_NAME));
  const assets = (r.assets ?? []).map((a) => readText(path.join(dir, assetName(a)))).filter((t) => t !== null);
  return lib !== null && stampHash(stamp.body, lib, assets) === stamp.hash;
}

export function matchesJobName(val, name) {
  return val === name || val === `"${name}"` || val === `'${name}'`;
}

function isKeyedJobLine(line, name) {
  const stripped = line.trimEnd();
  return indentOf(stripped) > 0 && stripped.trimStart() === `${name}:`;
}

function isNamedJobLine(line, name) {
  const trimmed = line.trim();
  const body = trimmed.startsWith("- ") ? trimmed.slice(2) : trimmed;
  if (!body.startsWith("name:")) return false;
  return matchesJobName(body.slice("name:".length).trimStart(), name);
}

export function lineMentionsJob(line, name) {
  if (isKeyedJobLine(line, name)) return true;
  const stripped = line.trimEnd();
  const marker = stripped.lastIndexOf("name:");
  if (marker < 0) return false;
  return matchesJobName(stripped.slice(marker + "name:".length).trimStart(), name);
}

function jobBlockStart(lines, i, name) {
  if (isKeyedJobLine(lines[i], name)) return { first: i, floor: indentOf(lines[i]) };
  if (!isNamedJobLine(lines[i], name)) return null;
  if (lines[i].trimStart().startsWith("- ")) return { first: i, floor: indentOf(lines[i]) };
  let first = i;
  const targetIndent = indentOf(lines[i]);
  while (first > 0 && !(lines[first].trimStart().startsWith("- ") && indentOf(lines[first]) < targetIndent)) first--;
  return { first, floor: indentOf(lines[first]) };
}

function jobBlockEnd(lines, startAfter, floor) {
  let last = startAfter;
  while (last < lines.length && (!lines[last].trim() || indentOf(lines[last]) > floor)) last++;
  return last;
}

export function lefthookJobBlocks(text, name) {
  const lines = text.split(/\r?\n/);
  const blocks = [];
  let hook = null;
  for (let i = 0; i < lines.length; i++) {
    if (/^[^\s#-]/.test(lines[i])) hook = /^(["']?)(\.?[A-Za-z0-9_-]+)\1[ \t]*:/.exec(lines[i])?.[2] ?? null;
    const start = jobBlockStart(lines, i, name);
    if (!start) continue;
    const last = jobBlockEnd(lines, i + 1, start.floor);
    blocks.push({ hook, text: lines.slice(start.first, last).join("\n") });
  }
  return blocks;
}

function recordRetiredScript(info, plugin, r, state) {
  const { root, checksRoot, script, l } = state;
  const text = readText(script);
  const stamp = readStamp(text ?? "");
  const stub = isRetiredStub(text, plugin, r);
  if (!stub && (!stamp || stamp.plugin !== plugin.name || stamp.name !== r.name)) return;
  const intact = stub || retiredCopyIntact(script, stamp, r);
  const at = configPath(info, script);
  if (root === checksRoot) (intact ? l.configHook : l.configHookModified).push(at);
  else (stub ? l.stubs : intact ? l.files : l.modified).push(at);
}

function collectRetiredRootArtifacts(info, plugin, r, l) {
  const checksRoot = path.dirname(configHookDir(plugin));
  const scripts = [];
  for (const root of leftoverRoots(info, plugin)) {
    const script = path.join(root, plugin.name, r.script);
    scripts.push(script);
    recordRetiredScript(info, plugin, r, { root, checksRoot, script, l });
    const marker = path.join(root, `${r.event}.d`, `${plugin.name}.${r.name}`);
    if (root !== checksRoot && existsSync(marker)) l.markers.push(configPath(info, marker));
  }
  return scripts;
}

function collectRetiredLefthookJobs(info, plugin, r, jobs) {
  const jobName = `${plugin.name}-${r.name}`;
  for (const file of new Set([lefthookFile(info, "shared"), lefthookFile(info, "local")])) {
    for (const b of lefthookJobBlocks(readText(path.join(info.top, file)) ?? "", jobName)) {
      if (b.text.includes(`${plugin.name}/${r.script}`) && !jobs.some((j) => j.file === file && j.hook === b.hook)) {
        jobs.push({ name: jobName, hook: b.hook, file });
      }
    }
  }
}

function attachCarrierInfo(info, plugin, r, l, carrierState) {
  if (!carrierState) return;
  const carrier = plugin.entries.find((e) => e.name === r.carriedBy);
  if (!carrier) return;
  Object.assign(l, { carriedBy: carrier.name, carrierDeclined: isDeclined(info, plugin, carrier), carrierState: carrierState(carrier) });
}

function collectRetiredConfigEntries(info, plugin, r, checksRoot) {
  if (!CONFIG_HOOK_EVENTS.includes(r.event)) return [];
  const jobName = `${plugin.name}-${r.name}`;
  const underChecks = (file) => posix(file).startsWith(`${posix(checksRoot)}/`);
  return configEntries(info, `^hook\\.${escapeRe(jobName)}\\.`)
    .filter((c) => !c.file || !underChecks(c.file))
    .map((c) => ({ key: c.key, scope: c.scope, file: c.file }));
}

function retiredEntryLeftover(info, plugin, r, checksRoot, carrierState) {
  const l = {
    entry: r.name,
    retired: true,
    jobs: [],
    lines: [],
    config: [],
    files: [],
    stubs: [],
    modified: [],
    configHook: [],
    configHookModified: [],
    markers: [],
  };
  const scripts = collectRetiredRootArtifacts(info, plugin, r, l);
  collectRetiredLefthookJobs(info, plugin, r, l.jobs);
  attachCarrierInfo(info, plugin, r, l, carrierState);
  const husky = `.husky/${r.event}`;
  const huskyText = readText(path.join(info.top, husky)) ?? "";
  for (const script of scripts) {
    if (huskyText.includes(configPath(info, script))) l.lines.push({ file: husky, runs: configPath(info, script) });
  }
  l.config.push(...collectRetiredConfigEntries(info, plugin, r, checksRoot));
  const buckets = [l.jobs, l.lines, l.config, l.files, l.stubs, l.modified, l.configHook, l.configHookModified, l.markers];
  return buckets.some((list) => list.length) ? l : null;
}

export function retiredLeftovers(info, plugin, carrierState = null) {
  const checksRoot = path.dirname(configHookDir(plugin));
  const out = [];
  for (const r of plugin.retiredEntries) {
    const found = retiredEntryLeftover(info, plugin, r, checksRoot, carrierState);
    if (found) out.push(found);
  }
  return out;
}

const retiredWired = (l) => Boolean(l.jobs.length || l.lines.length || l.config.length);

export function retiredDetail(l) {
  const parts = [];
  for (const j of l.jobs) parts.push(`remove the lefthook job ${j.name} under ${j.hook} from ${j.file}`);
  for (const h of l.lines) parts.push(`remove the line that runs ${h.runs} from ${h.file}`);
  for (const c of l.config) parts.push(`unset git config ${c.key} (${c.scope})`);
  const remove = [...l.files, ...l.markers, ...l.stubs];
  if (remove.length) parts.push(`remove ${remove.join(" and ")}`);
  for (const f of l.modified) parts.push(`${f} was edited after it was installed: remove it by hand, or rerun copy with --force`);
  for (const f of l.configHook) parts.push(`rerun install.mjs config-hook, which drops ${f} from the global config hook`);
  for (const f of l.configHookModified) parts.push(`${f} was edited after it was installed: remove it by hand, or rerun install.mjs config-hook with --force`);
  if (l.carriedBy && l.carrierDeclined) parts.push(`the ${l.carriedBy} entry is declined, so the ${l.entry} check no longer runs at commit`);
  else if (l.carrierState === "ok") parts.push(`the ${l.entry} check now runs only through the ${l.carriedBy} entry`);
  else if (["modified", "stale"].includes(l.carrierState)) {
    parts.push(`the ${l.entry} check now runs only through the ${l.carriedBy} entry, whose installed copy is ${l.carrierState}`);
  } else if (l.carriedBy) parts.push(`the ${l.entry} check does not run until the ${l.carriedBy} entry is installed`);
  return parts.join("; ");
}

const isRepoRelative = (rel) => !rel.startsWith("..") && !path.isAbsolute(rel);

function syncRetiredGitIndex(info, dropped, staged) {
  const inRepo = (files) => files.map((f) => path.relative(info.top, f)).filter(isRepoRelative);
  const droppedRel = inRepo(dropped);
  if (droppedRel.length) git(info.top, ["rm", "-q", "--cached", "--ignore-unmatch", "--", ...droppedRel]);
  const tracked = inRepo(staged).filter((f) => git(info.top, ["ls-files", "--error-unmatch", "--", f]).ok);
  if (tracked.length) git(info.top, ["add", "--chmod=+x", "--", ...tracked]);
}

function retiredRemovalStatus(l, force, wired, copyCount) {
  if (l.modified.length && !force) return "refused";
  if (wired && copyCount) return "stubbed";
  return "retired";
}

function removeRetiredEntry(info, plugin, l, force) {
  const r = plugin.retiredEntries.find((e) => e.name === l.entry);
  const assetNames = new Set(plugin.entries.flatMap((e) => (e.assets ?? []).map(assetName)));
  const wired = retiredWired(l) && !assetNames.has(r.script);
  const copies = [...l.files, ...(force ? l.modified : []), ...(wired ? [] : l.stubs)];
  const toAbs = (f) => (path.isAbsolute(f) ? f : path.join(info.top, f));
  const unsafe = (file) => symlinkOnPath(isRepoRelative(path.relative(info.top, file)) ? info.top : path.dirname(path.dirname(file)), file);
  const blocked = [...copies, ...l.markers].map(toAbs).filter(unsafe);
  if (blocked.length) return { entry: l.entry, status: "unsafe-path", file: blocked[0] };
  const staged = [];
  const dropped = [...l.markers.map(toAbs)];
  for (const file of copies.map(toAbs)) {
    if (wired) {
      writeIfChanged(file, retiredStub(plugin, r), 0o755);
      staged.push(file);
    } else dropped.push(file);
  }
  for (const file of dropped) rmSync(file, { force: true });
  syncRetiredGitIndex(info, dropped, staged);
  const status = retiredRemovalStatus(l, force, wired, copies.length);
  return copies.length || l.markers.length || status !== "retired" ? { entry: l.entry, status } : null;
}

export function removeRetired(info, plugin, force = false) {
  const results = [];
  for (const l of retiredLeftovers(info, plugin)) {
    const outcome = removeRetiredEntry(info, plugin, l, force);
    if (outcome) results.push(outcome);
  }
  return results;
}

function retiredCopyAt(file, plugin, r) {
  const text = readText(file);
  if (text === null) return null;
  if (isRetiredStub(text, plugin, r)) return { stamp: null };
  const stamp = readStamp(text);
  return stamp && stamp.plugin === plugin.name && stamp.name === r.name ? { stamp } : null;
}

export function retiredConfigHookCopies(plugin, dir, force) {
  const found = { drop: [], installed: [], decisions: [] };
  for (const r of plugin.retiredEntries) {
    const file = path.join(dir, r.script);
    const copy = retiredCopyAt(file, plugin, r);
    if (!copy) continue;
    if (copy.stamp && !force && !retiredCopyIntact(file, copy.stamp, r)) {
      found.installed.push({ entry: r.name, name: hookName(plugin, r), status: "refused" });
      found.decisions.push({ kind: "modified", entry: r.name, file });
      continue;
    }
    found.drop.push({ file, r });
  }
  return found;
}

export function dropRetiredConfigHookCopies(info, plugin, drop) {
  const checksRoot = path.dirname(configHookDir(plugin));
  const installed = [];
  for (const { file, r } of drop) {
    if (!retiredCopyAt(file, plugin, r)) continue;
    const wired = configEntries(info, `^hook\\.${escapeRe(hookName(plugin, r))}\\.`).some(
      (c) => !c.file || !posix(c.file).startsWith(`${posix(checksRoot)}/`),
    );
    if (!wired) {
      rmSync(file, { force: true });
      continue;
    }
    writeIfChanged(file, retiredStub(plugin, r), 0o755);
    installed.push({ entry: r.name, name: hookName(plugin, r), status: "stubbed" });
  }
  return installed;
}

function getLeftover(found, s) {
  const k = `${s.entry.name}\0${s.from}\0${s.fromEntry}`;
  if (!found.has(k)) {
    const l = { entry: s.entry.name, from: s.from };
    if (s.fromEntry !== s.entry.name) Object.assign(l, { fromEntry: s.fromEntry, files: [] });
    found.set(k, Object.assign(l, { dirs: [], markers: [], scripts: [], jobs: [], declines: [], config: [] }));
  }
  return found.get(k);
}

function recordLeftoverIncludeIf(info, dir, l) {
  const include = posix(path.join(dir, INCLUDE_FILE));
  for (const c of configEntries(info, "^includeif\\..*\\.path$", ["--global"])) {
    if (c.value === include) l.config.push({ key: c.key, scope: c.scope, file: c.file, value: c.value });
  }
}

function scanLeftoverDir(ctx, s, root) {
  const { info, plugin, found, checksRoot } = ctx;
  if (!dirNames(root).some((d) => d.isDir && d.name === s.from)) return;
  const dir = path.join(root, s.from);
  const renamed = s.fromEntry !== s.entry.name;
  const candidates = renamed ? dirNames(dir).filter((f) => !f.isDir && SCRIPT_RE.test(f.name)).map((f) => f.name) : [s.entry.script];
  let hit = false;
  for (const name of candidates) {
    const script = path.join(dir, name);
    const stamp = readStamp(readText(script) ?? "");
    if (!stamp || stamp.name !== s.fromEntry || stamp.plugin !== s.from) continue;
    const l = getLeftover(found, s);
    hit = true;
    l.scripts.push(configPath(info, script));
    if (renamed && s.from === plugin.name) l.files.push(configPath(info, script));
    else if (!l.dirs.includes(configPath(info, dir))) l.dirs.push(configPath(info, dir));
  }
  if (hit && root === checksRoot) recordLeftoverIncludeIf(info, dir, getLeftover(found, s));
}

function collectSourceRoots(ctx, s) {
  const { info, found, roots } = ctx;
  const marker = `${s.from}.${s.fromEntry}`;
  for (const root of roots) {
    scanLeftoverDir(ctx, s, root);
    const markerDir = path.join(root, `${s.entry.event}.d`);
    if (dirNames(markerDir).some((m) => !m.isDir && m.name === marker)) {
      getLeftover(found, s).markers.push(configPath(info, path.join(markerDir, marker)));
    }
  }
}

function collectSourceLefthookJobs(ctx, s) {
  const { info, found } = ctx;
  const renamed = s.fromEntry !== s.entry.name;
  const jobName = `${s.from}-${s.fromEntry}`;
  for (const file of new Set([lefthookFile(info, "shared"), lefthookFile(info, "local")])) {
    const text = readText(path.join(info.top, file)) ?? "";
    const named = renamed ? text.includes(`${s.from}/`) : text.includes(`${s.from}/${s.entry.script}`);
    if (named && text.split(/\r?\n/).some((line) => lineMentionsJob(line, jobName))) {
      getLeftover(found, s).jobs.push({ name: jobName, file });
    }
  }
}

function collectSourceConfigHooks(ctx, s) {
  const { info, found, checksRoot } = ctx;
  if (!CONFIG_HOOK_EVENTS.includes(s.entry.event)) return;
  const jobName = `${s.from}-${s.fromEntry}`;
  for (const c of configEntries(info, `^hook\\.${escapeRe(jobName)}\\.`)) {
    if (c.file && posix(c.file).startsWith(`${posix(checksRoot)}/`)) continue;
    const l = getLeftover(found, s);
    if (!l.config.some((k) => k.key === c.key && k.file === c.file)) {
      l.config.push({ key: c.key, scope: c.scope, file: c.file });
    }
  }
}

function declineLocationFlags(d, ownConfig) {
  if (!d.file) return {};
  if (["system", "global"].includes(d.scope)) return { shared: true };
  return ownConfig.has(realOr(d.file)) ? null : { included: true };
}

function nextDeclineValue(info, fileValues, declineRe, d) {
  if (!d.file) return null;
  if (!fileValues.has(d.file)) fileValues.set(d.file, fileLines(info, d.file, declineRe));
  const list = fileValues.get(d.file);
  const next = list.findIndex((l) => l.key === d.key);
  return next < 0 ? null : list.splice(next, 1)[0].value;
}

function collectEntryDeclines(ctx, entry, mine) {
  const { info, plugin, found, ownConfig } = ctx;
  const declineRe = `^checks\\.(${mine.map((s) => `${escapeRe(s.from)}\\.${escapeRe(s.fromEntry)}`).join("|")})\\.declined$`;
  const lines = configEntries(info, declineRe).map((d) => {
    const [, from, fromEntry] = d.key.split(".");
    return { ...d, source: mine.find((s) => s.from === from && s.fromEntry === fromEntry) };
  });
  const resolved = [...new Set(lines.map((d) => d.key))].map((k) => configBool(info, k));
  const values = new Set(resolved.filter((v) => v !== "invalid"));
  const ownUnset = configBool(info, declineKey(plugin, entry)) === "";
  const unclear = ownUnset && (values.size > 1 || resolved.includes("invalid"));
  const carry = ownUnset && !unclear && values.size === 1 ? ([...values][0] === "true" ? "decline" : "opt-in") : null;
  const fileValues = new Map();
  for (const d of lines) {
    if (!d.source) continue;
    const where = declineLocationFlags(d, ownConfig);
    const l = getLeftover(found, d.source);
    const value = nextDeclineValue(info, fileValues, declineRe, d);
    l.declines.push({ key: d.key, scope: d.scope, file: d.file, value, ...(where || unclear ? { keep: true, ...where } : {}) });
    if (carry) l.carry = carry;
  }
}

export function leftovers(info, plugin) {
  const sources = leftoverSources(plugin);
  if (!sources.length) return [];
  const ctx = {
    info,
    plugin,
    found: new Map(),
    checksRoot: path.dirname(configHookDir(plugin)),
    roots: leftoverRoots(info, plugin),
    ownConfig: new Set(info.ownConfig),
  };
  for (const entry of plugin.entries) {
    const mine = sources.filter((s) => s.entry === entry);
    if (!mine.length) continue;
    for (const s of mine.filter((m) => m.artifacts)) {
      collectSourceRoots(ctx, s);
      collectSourceLefthookJobs(ctx, s);
      collectSourceConfigHooks(ctx, s);
    }
    collectEntryDeclines(ctx, entry, mine);
  }
  return [...ctx.found.values()];
}

export const ownDeclines = (l) => l.declines.filter((d) => d.file && !d.shared && !d.included);

export function leftoverDetail(plugin, l) {
  const parts = [];
  const remove = [...l.dirs, ...(l.files ?? []), ...l.markers, ...l.scripts.map((s) => `any hook-manager line that runs ${s}`)];
  if (remove.length) parts.push(`remove ${remove.join(" and ")}`);
  for (const j of l.jobs) parts.push(`remove the lefthook job ${j.name} from ${j.file}`);
  for (const c of l.config) parts.push(`unset git config ${c.key} (${c.scope})`);
  if (l.carry) parts.push(`set checks.${plugin.name}.${l.entry}.declined ${l.carry === "decline"} in this clone's local config`);
  for (const d of ownDeclines(l)) {
    parts.push(d.keep ? `keep ${d.key} (${d.scope}): earlier names disagree, so resolve it by hand` : `unset git config ${d.key} (${d.scope})`);
  }
  return parts.join("; ");
}

export const RENAMED_STEPS = [
  "`entry` was installed under `from`, a former name of this plugin that its `entries.json` declares in `earlierNames`.",
  "Show the user the list and, on their yes, retire it: delete `dirs` (`git rm -r` for tracked `.githooks/` content, so teammates get the removal), `markers`, and any hook-manager line that runs one of `scripts`; remove each of `jobs` (`name` from `file`); unset each `config` key in the config `file` that sets it (`git config --file <file> --unset-all <key>`, or with a `value`, `git config --file <file> --fixed-value --unset <key> <value>`).",
  "When the decision has `carry`, first run `install.mjs decline --entry <entry>`, adding `--opt-in` when `carry` is `opt-in`: it writes the value this clone resolves from the earlier-name keys to this plugin's own key in this clone's local config.",
  "Then unset each of `declines` not marked `keep` (`git config --file <file> --unset-all <key>`); those are lines in this clone's own local or worktree config.",
  "Never edit a line marked `keep`.",
  "One marked `shared` sits in a system or global file, or a file one includes, and may be what keeps the decline or opt-in in other clones: show the user the exact `git config --file <file> --unset-all <key>` command and tell them to run it only after `/<plugin>:setup apply install-git-hooks` has run in every clone that relies on that line.",
  "One marked `included` sits in a file a local include pulls in, which other files may share: report it the same way.",
  "Any other `keep` line belongs to earlier plugin names whose keys resolve to different values, or to no boolean, so nothing is carried: report it for the user to resolve.",
  "A `file` of null (a key set on the command line) is reported only.",
  "Pass each listed path, key and value to a command as a single quoted argument and never interpolate it into a shell string: they come from the repository and its config.",
  "Rerun `plan` until the `superseded` decision holds only `keep` lines.",
].join(" ");

export const RETIRED_STEPS = [
  "`entry` is one this plugin removed (`retiredEntries` in its `entries.json`), still installed here.",
  "Its fields:",
  "`jobs` (the job `name` under the lefthook `hook` key in `file`; remove only that hook's job of that name), `lines` (the line in husky `file` that `runs` a copy), `config` (`key` set in `file`), `files` (stamped copies), `stubs` (copies `copy` already replaced with a stub that exits 0), `modified` (copies edited after install), `configHook` (copies under the global config-hook directory), `configHookModified` (such copies edited after install) and `markers` (`<event>.d/` markers).",
  "Show the user the list and, on their yes: remove each of `jobs` from its `file`; delete the line that runs `runs` from each of `lines`; unset each `config` key (`git config --file <file> --unset-all <key>`).",
  "`copy` handles the rest: it deletes `markers`, deletes `files` and `stubs` once nothing in `jobs`, `lines` or `config` runs them, and until then replaces each of `files` with a stub that exits 0, so leftover wiring passes harmlessly.",
  "It replaces a `modified` copy only with `--force`, after you showed the user the edit (it reports `refused` otherwise).",
  "For each of `configHook`, run `install.mjs config-hook` again: it rewrites the global include and deletes the retired copy, or, while a `config` key still runs it, replaces it with the stub and reports `stubbed`; it keeps each of `configHookModified` (reporting `refused`) until `--force`, after you showed the user the edit.",
  "`copy` reports `stubbed` for an entry whose copy it replaced with a stub.",
  "When the decision has `carriedBy` (the current entry that now runs the retired check) and `carrierState` (that entry's `verify` state) is `ok`, `modified` or `stale`, tell the user the check runs only through that entry, naming an edited or out-of-date copy of it: those states mean its hook manager still runs it; when `carrierState` is `missing` (not installed, or installed but not wired into the hook manager, whatever the copy's state), tell them the check does not run at commit until that entry is installed and wired; when `carrierDeclined` is true, tell them the check no longer runs at commit because that entry is declined.",
  "Never edit the entry's decline key: the plugin's own scripts may still read it.",
  "Pass each path and key as a single quoted argument.",
  "Rerun `copy` and `plan` until no retired `superseded` decision remains.",
].join(" ");

export function supersededDecisions(info, plugin, carrierState = null) {
  const renamed = leftovers(info, plugin);
  const retired = retiredLeftovers(info, plugin, carrierState);
  return [
    ...[...renamed, ...retired].map((l) => ({ kind: "superseded", ...l })),
    ...(renamed.length ? [{ kind: "superseded-steps", steps: RENAMED_STEPS }] : []),
    ...(retired.length ? [{ kind: "superseded-steps", retired: true, steps: RETIRED_STEPS }] : []),
  ];
}
