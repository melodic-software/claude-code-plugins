#!/usr/bin/env node
import { spawnSync } from "node:child_process";
import { existsSync, realpathSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import {
  composeGitEffectiveDir,
  createShellVarState,
  envSSplit,
  gitAliasReparseCommand,
  parseBashSegments,
  resolveGitInvocation,
  shellCOperand,
} from "./shell-parse.mjs";

export const MAX_COMMAND_LEN = 16384;
export const ALIAS_WORK_MAX = 128;
export const TEAM_CONFIG_REL = "docs/conventions/guardrails.yaml";
const PUSH_FORCE_FIX = "--force-with-lease=<ref>:<full-sha>";
const GIT_UNTRUSTED_ARGS = [
  "--no-pager",
  "-c",
  "core.fsmonitor=false",
  "-c",
  "core.hooksPath=/dev/null",
];
const UNSAFE_TEMP_SCRATCH_RE = /[[\];&|\n\r$\\'"`(){}<>*?#]/;

export function abbrevMatch(full, word, min) {
  if (!word.startsWith("--")) return false;
  const p = word.slice(2);
  return p.length >= min && full.startsWith(p);
}

function isPushValueOpt(x) {
  if (x.includes("=")) return false;
  return (
    abbrevMatch("push-option", x, 2) ||
    abbrevMatch("repo", x, 3) ||
    abbrevMatch("receive-pack", x, 4) ||
    abbrevMatch("exec", x, 1)
  );
}

function isLeaseOpt(x) {
  const eq = x.indexOf("=");
  const head = eq >= 0 ? x.slice(0, eq) : x;
  return abbrevMatch("force-with-lease", head, 7);
}

function leaseRefsEquivalent(left, right) {
  if (left === right) return true;
  if (left.startsWith("refs/heads/") && left.slice("refs/heads/".length) === right) return true;
  if (right.startsWith("refs/heads/") && right.slice("refs/heads/".length) === left) return true;
  return false;
}

export function isTreeWidePathspec(spec) {
  if (spec === "." || spec === ":/") return true;
  if (spec.startsWith(":(")) {
    const close = spec.indexOf(")");
    if (close > 2) {
      const magic = `,${spec.slice(2, close)},`;
      if (magic.includes(",exclude,")) return false;
      const pattern = spec.slice(close + 1);
      return pattern === "" || /^[./*?]+$/.test(pattern);
    }
  }
  if (spec.startsWith(":/")) return /^[./*?]+$/.test(spec.slice(2));
  if (spec.startsWith(":!") || spec.startsWith(":^")) return false;
  if (spec.startsWith(":")) return /^:?[./*?]*$/.test(spec.slice(1));
  return /^[./*?]+$/.test(spec);
}

export function isExcludePathspec(spec) {
  if (spec.startsWith(":!") || spec.startsWith(":^")) return true;
  if (spec.startsWith(":(")) {
    const close = spec.indexOf(")");
    if (close > 2) {
      return `,${spec.slice(2, close)},`.includes(",exclude,");
    }
  }
  return false;
}

function normalizePathForCompare(p, platform = process.platform) {
  const out = String(p ?? "").replaceAll("\\", "/");
  if (platform === "win32") {
    const m = /^\/([a-zA-Z])\/(.*)$/.exec(out) || /^([a-zA-Z]):\/(.*)$/.exec(out);
    if (m) return `${m[1].toUpperCase()}:/${m[2].toLowerCase()}`;
  }
  return out;
}

function tempRootPersists(p, env) {
  const norm = `${String(p).replace(/\/+$/, "")}/`;
  if (!norm.startsWith("/var/tmp/") && !norm.startsWith("/private/var/tmp/")) return false;
  for (const key of ["TMPDIR", "TMP", "TEMP"]) {
    const t = env[key];
    if (t && norm.startsWith(`${t.replace(/\/+$/, "")}/`)) return false;
  }
  return true;
}

function tryRealpath(p) {
  try {
    return realpathSync(p);
  } catch {
    return p;
  }
}

function isUnderTempRoot(target, env, platform) {
  const normTarget = normalizePathForCompare(target, platform);
  const candidates = [];
  const seen = new Set();
  for (const cand of [env.TMPDIR, env.TMP, env.TEMP, "/tmp", "/var/tmp"]) {
    if (!cand || seen.has(cand) || !existsSync(cand)) continue;
    seen.add(cand);
    candidates.push(cand);
  }
  for (const cand of candidates) {
    const phys = normalizePathForCompare(tryRealpath(cand), platform);
    if (phys === "/") return true;
    const base = phys.replace(/\/+$/, "");
    if (!base) continue;
    if (normTarget === base || normTarget.startsWith(`${base}/`)) return true;
  }
  return false;
}

function defaultGitRun(args, run = spawnSync) {
  return run("git", [...GIT_UNTRUSTED_ARGS, ...args], {
    encoding: "utf8",
    timeout: 5000,
    windowsHide: true,
  });
}

function defaultReadObjectFormat(locatingOpts, run = spawnSync) {
  const res = defaultGitRun([...locatingOpts, "rev-parse", "--show-object-format"], run);
  const out = `${res.stdout ?? ""}${res.stderr ?? ""}`.trim();
  if (res.status === 0 && out === "sha1") return { width: 40, error: "" };
  if (res.status === 0 && out === "sha256") return { width: 64, error: "" };
  return { width: 0, error: out || "could not read repository object format" };
}

function defaultReadTempScratch(locatingOpts, env, platform, run = spawnSync) {
  const res = defaultGitRun(
    [...locatingOpts, "rev-parse", "--path-format=absolute", "--show-toplevel", "--git-common-dir"],
    run,
  );
  if (res.status !== 0) return false;
  const lines = String(res.stdout ?? "")
    .replaceAll("\r", "")
    .trimEnd()
    .split("\n");
  if (lines.length !== 2 || !lines[0] || !lines[1]) return false;
  const [top, common] = lines;
  if (!isUnderTempRoot(top, env, platform) || !isUnderTempRoot(common, env, platform)) return false;
  if (tempRootPersists(top, env) || tempRootPersists(common, env)) return false;
  if (env.HOME && isUnderTempRoot(env.HOME, env, platform)) return false;
  return true;
}

function parseSimpleYamlScalar(raw) {
  const trimmed = raw.trim();
  if (!trimmed) return "";
  if (
    (trimmed.startsWith("'") && trimmed.endsWith("'")) ||
    (trimmed.startsWith('"') && trimmed.endsWith('"'))
  ) {
    return trimmed.slice(1, -1);
  }
  return trimmed.replace(/\s+#.*$/, "").trim();
}

export function parseTeamYamlUnpinnedLease(yamlText) {
  const lines = String(yamlText ?? "")
    .replace(/^\ufeff/, "")
    .split(/\r?\n/);
  const seenKeys = new Set();
  let value = null;

  for (const rawLine of lines) {
    if (/^[ \t]*(#.*)?$/.test(rawLine)) continue;
    if (/^(---|\.\.\.|%)/.test(rawLine) || /\t/.test(rawLine.match(/^[ \t]*/)[0])) {
      return {
        state: "error",
        warning: `guardrails: ${TEAM_CONFIG_REL} does not parse; unpinned_lease stays allow.`,
      };
    }
    const m = /^([A-Za-z0-9_-]+)[ \t]*:(.*)$/.exec(rawLine);
    if (!m) continue;
    if (seenKeys.has(m[1])) {
      return {
        state: "error",
        warning: `guardrails: ${TEAM_CONFIG_REL} does not parse; unpinned_lease stays allow.`,
      };
    }
    seenKeys.add(m[1]);
    if (m[1] === "unpinned_lease") {
      value = parseSimpleYamlScalar(m[2]);
    }
  }
  if (value === null) return { state: "unset" };
  if (value === "block") return { state: "block" };
  if (value === "allow") return { state: "allow" };
  return {
    state: "allow",
    warning: `guardrails: ${TEAM_CONFIG_REL} sets unpinned_lease: '${value}', not allow or block; it stays allow.`,
  };
}

export function parseTeamYamlDenyOnCrash(yamlText) {
  const lines = String(yamlText ?? "")
    .replace(/^\ufeff/, "")
    .split(/\r?\n/);
  const entries = [];
  let inList = false;
  for (const rawLine of lines) {
    if (/^[ \t]*(#.*)?$/.test(rawLine)) continue;
    if (/^(---|\.\.\.|%)/.test(rawLine)) return { ok: false, entries: [] };
    if (inList) {
      const item = /^[ ]+-[ ]+(.*)$/.exec(rawLine);
      if (item) {
        entries.push(parseSimpleYamlScalar(item[1]));
        continue;
      }
      if (/^[^ ]/.test(rawLine)) inList = false;
    }
    const m = /^deny_on_crash[ \t]*:(.*)$/.exec(rawLine);
    if (!m) continue;
    const rest = m[1].trim();
    if (!rest || rest.startsWith("#")) {
      inList = true;
    } else if (rest.startsWith("[") && rest.endsWith("]")) {
      for (const part of rest.slice(1, -1).split(",")) {
        const clean = parseSimpleYamlScalar(part);
        if (clean) entries.push(clean);
      }
    } else {
      for (const part of parseSimpleYamlScalar(rest).split(",")) {
        if (part.trim()) entries.push(part.trim());
      }
    }
  }
  return { ok: true, entries };
}

function defaultReadTeamUnpinnedLease(cwd, run = spawnSync) {
  const topRes = defaultGitRun(["-C", cwd, "rev-parse", "--show-toplevel"], run);
  if (topRes.status !== 0) return { state: "unset" };
  const root = String(topRes.stdout ?? "")
    .replaceAll("\r", "")
    .trim();
  if (!root) return { state: "unset" };
  const showRes = defaultGitRun(
    ["-C", root, "show", `refs/remotes/origin/HEAD:${TEAM_CONFIG_REL}`],
    run,
  );
  if (showRes.status !== 0) return { state: "unset" };
  return parseTeamYamlUnpinnedLease(showRes.stdout);
}

function collectGitLocatingOpts(gi, subIdx, words, base, wrapperDirs, inheritedOpts) {
  const opts = ["-C", base];
  for (const dir of wrapperDirs) opts.push("-C", dir);
  let j = gi + 1;
  while (j < subIdx) {
    const w = words[j];
    if (w === "-C" || w === "--git-dir" || w === "--work-tree" || w === "--namespace") {
      if (j + 1 < subIdx) opts.push(w, words[j + 1]);
      j += 2;
    } else if (
      w.startsWith("--git-dir=") ||
      w.startsWith("--work-tree=") ||
      w.startsWith("--namespace=")
    ) {
      opts.push(w);
      j += 1;
    } else if (
      w === "-c" ||
      w === "--config" ||
      w === "--config-env" ||
      w === "--super-prefix" ||
      w === "--attr-source" ||
      w === "--exec-path"
    ) {
      j += 2;
    } else {
      j += 1;
    }
  }
  if (inheritedOpts.length > 0) opts.push(...inheritedOpts);
  return opts;
}

function extractInheritedLocatingOpts(gi, subIdx, words) {
  const opts = [];
  let j = gi + 1;
  while (j < subIdx) {
    const w = words[j];
    if (w === "--git-dir" || w === "--work-tree" || w === "--namespace") {
      if (j + 1 < subIdx) opts.push(w, words[j + 1]);
      j += 2;
    } else if (
      w.startsWith("--git-dir=") ||
      w.startsWith("--work-tree=") ||
      w.startsWith("--namespace=")
    ) {
      opts.push(w);
      j += 1;
    } else if (
      w === "-C" ||
      w === "-c" ||
      w === "--config" ||
      w === "--config-env" ||
      w === "--super-prefix" ||
      w === "--attr-source" ||
      w === "--exec-path"
    ) {
      j += 2;
    } else {
      j += 1;
    }
  }
  return opts;
}

function createEvalContext(input) {
  const env = input.env ?? process.env;
  const platform = input.platform ?? process.platform;
  const allowRaw = Array.isArray(input.allow) ? input.allow.join(",") : String(input.allow ?? "");
  const allowSet = new Set(
    allowRaw
      .split(",")
      .map((t) => t.trim())
      .filter(Boolean),
  );
  return {
    command: String(input.command ?? ""),
    tool: input.tool ?? "Bash",
    cwd: input.cwd || process.cwd(),
    env,
    platform,
    allowSet,
    unpinnedLeaseOption: input.unpinnedLease ?? "allow",
    attended: Boolean(input.attended),
    unwatched: Boolean(input.unwatched),
    aliasDepthMax: input.aliasDepthMax ?? 25,
    aliasWorkMax: input.aliasWorkMax ?? ALIAS_WORK_MAX,
    readObjectFormat:
      input.readObjectFormat ?? ((loc) => defaultReadObjectFormat(loc, input.spawnSync)),
    readTeamUnpinnedLease:
      input.readTeamUnpinnedLease ?? ((dir) => defaultReadTeamUnpinnedLease(dir, input.spawnSync)),
    readTempScratch:
      input.readTempScratch ??
      ((loc) => defaultReadTempScratch(loc, env, platform, input.spawnSync)),
    parseSegments:
      input.parseSegments ??
      ((cmd) =>
        parseBashSegments(cmd, {
          env,
          platform,
          shfmtPath: input.shfmtPath,
          run: input.spawnSync,
        })),
    oidWidthCache: new Map(),
    tempScratchCache: new Map(),
    unpinnedCache: null,
    aliasMemo: new Set(),
    aliasWork: 0,
    aliasDepth: 0,
    aliasSeen: [],
    effectiveBase: input.cwd || process.cwd(),
    inheritedLocatingOpts: [],
    varState: createShellVarState(),
    findings: [],
    warnings: [],
    hardStop: null,
  };
}

function recordFinding(ctx, form, msg, fix) {
  if (ctx.allowSet.has(form)) return;
  const reason = `${msg} ${fix}; or the user adds ${form} to block_dangerous_git_allow.`;
  if (!ctx.findings.some((f) => f.reason === reason)) {
    ctx.findings.push({ form, ruleId: form, reason });
  }
  if (!ctx.attended || ctx.unwatched) {
    ctx.hardStop = { decision: "deny", reason, ruleId: form, form };
  }
}

function checkTempScratch(ctx, inv, locatingOpts) {
  if (ctx.tool !== "Bash" || !ctx.env.HOME) return false;
  if (UNSAFE_TEMP_SCRATCH_RE.test(ctx.command)) return false;
  if (inv.gi !== 0 || ctx.aliasDepth !== 0) return false;
  for (let j = inv.gi + 1; j < inv.subIdx; j++) {
    if (inv.words[j].startsWith("-c") || inv.words[j].startsWith("--config")) return false;
  }
  const key = locatingOpts.join("\0");
  if (!ctx.tempScratchCache.has(key)) {
    ctx.tempScratchCache.set(key, Boolean(ctx.readTempScratch(locatingOpts)));
  }
  return ctx.tempScratchCache.get(key);
}

function getRepoOidWidth(ctx, locatingOpts) {
  const key = locatingOpts.join("\0");
  if (ctx.oidWidthCache.has(key)) return ctx.oidWidthCache.get(key);
  const res = ctx.readObjectFormat(locatingOpts);
  if (res.width > 0) ctx.oidWidthCache.set(key, res);
  return res;
}

function getUnpinnedLeaseState(ctx) {
  if (ctx.unpinnedCache !== null) return ctx.unpinnedCache;
  if (ctx.unpinnedLeaseOption === "block") {
    ctx.unpinnedCache = { blocked: true, source: "block_dangerous_git_unpinned_lease" };
    return ctx.unpinnedCache;
  }
  const team = ctx.readTeamUnpinnedLease(ctx.cwd);
  if (team.warning) ctx.warnings.push(team.warning);
  ctx.unpinnedCache =
    team.state === "block"
      ? { blocked: true, source: TEAM_CONFIG_REL }
      : { blocked: false, source: "" };
  return ctx.unpinnedCache;
}

function scanPushLeaseOptions(ctx, words, subIdx, locatingOpts) {
  const state = {
    dry: false,
    ifIncludes: false,
    leaseTracking: false,
    leaseMovable: false,
    leaseWidthUnknown: false,
    leaseWidthErr: "",
    leaseEmpty: false,
    leaseSeen: [],
  };
  let k = subIdx + 1;
  while (k < words.length) {
    const x = words[k];
    if (x === "--") break;
    if (["-o", "--push-option", "--repo", "--receive-pack", "--exec"].includes(x)) {
      k += 2;
      continue;
    }
    if (
      (x.startsWith("-o") && x.length > 2) ||
      x.startsWith("--push-option=") ||
      x.startsWith("--repo=") ||
      x.startsWith("--receive-pack=") ||
      x.startsWith("--exec=")
    ) {
      k += 1;
      continue;
    }
    if (x.startsWith("--no-")) {
      applyPushNegation(state, `--${x.slice(5)}`);
      k += 1;
      continue;
    }
    if (x.startsWith("--") && isPushValueOpt(x)) {
      k += 2;
      continue;
    }
    applyPushFlag(ctx, state, x, locatingOpts);
    k += 1;
  }
  return state;
}

function applyPushNegation(state, negated) {
  if (abbrevMatch("dry-run", negated, 2)) state.dry = false;
  if (abbrevMatch("force-if-includes", negated, 7)) state.ifIncludes = false;
  if (abbrevMatch("force-with-lease", negated, 7)) {
    state.leaseTracking = false;
    state.leaseMovable = false;
    state.leaseWidthUnknown = false;
    state.leaseWidthErr = "";
    state.leaseEmpty = false;
    state.leaseSeen = [];
  }
}

function applyPushFlag(ctx, state, x, locatingOpts) {
  if (x === "-n" || abbrevMatch("dry-run", x, 2) || (/^-[A-Za-z]+$/.test(x) && x.includes("n"))) {
    state.dry = true;
  }
  const head = x.includes("=") ? x.slice(0, x.indexOf("=")) : x;
  if (abbrevMatch("force-if-includes", head, 7)) state.ifIncludes = true;
  if (!isLeaseOpt(x)) return;

  const eq = x.indexOf("=");
  if (eq < 0) {
    state.leaseTracking = true;
    return;
  }
  const val = x.slice(eq + 1);
  const colon = val.indexOf(":");
  const leaseRef = colon >= 0 ? val.slice(0, colon) : val;
  if (state.leaseSeen.some((seen) => leaseRefsEquivalent(seen, leaseRef))) return;
  state.leaseSeen.push(leaseRef);
  if (colon < 0) {
    state.leaseTracking = true;
    return;
  }
  const expect = val.slice(colon + 1);
  if (expect === "") {
    state.leaseEmpty = true;
    return;
  }
  if (!/^[0-9a-fA-F]+$/.test(expect)) {
    state.leaseMovable = true;
    return;
  }
  const format = getRepoOidWidth(ctx, locatingOpts);
  if (!format.width) {
    state.leaseWidthUnknown = true;
    state.leaseWidthErr = format.error;
  } else if (expect.length !== format.width) {
    state.leaseMovable = true;
  }
}

function checkPushRefspecDelete(ctx, operand, operandCount) {
  if (operandCount > 1 && operand.startsWith(":") && operand.length > 1) {
    recordFinding(
      ctx,
      "push-delete",
      `BLOCKED: the push refspec ${operand} has an empty source, so it deletes that ref on the remote (a lone : is the matching push and passes).`,
      "Leave the remote ref, or ask the user to delete it",
    );
  }
}

function evaluatePush(ctx, words, subIdx, locatingOpts) {
  const lease = scanPushLeaseOptions(ctx, words, subIdx, locatingOpts);
  if (lease.dry) return;
  if (lease.leaseWidthUnknown) {
    recordFinding(
      ctx,
      "push-lease-unsafe",
      `BLOCKED: --force-with-lease=<ref>:<sha> needs the repo's hash format, which could not be read (${lease.leaseWidthErr || "git rev-parse --show-object-format failed"}).`,
      "Name the repository with -C: git -C <repo> push --force-with-lease=<ref>:<full-sha>",
    );
    if (ctx.hardStop) return;
  }
  if (lease.leaseMovable) {
    recordFinding(
      ctx,
      "push-lease-unsafe",
      "BLOCKED: --force-with-lease=<ref>:<expect> with a name (branch, tag, HEAD, short or wrong-width sha) leases against a moving target.",
      "Resolve it first (git rev-parse <ref>) and pass =<ref>:<full-sha> literally; a substitution is not evaluated here",
    );
    if (ctx.hardStop) return;
  }
  if (lease.leaseTracking && !lease.ifIncludes) {
    recordFinding(
      ctx,
      "push-lease-unsafe",
      "BLOCKED: --force-with-lease without an expected value can still clobber work a background fetch pulled in.",
      `Use ${PUSH_FORCE_FIX}, resolving <full-sha> in a separate step`,
    );
    if (ctx.hardStop) return;
  }
  if (lease.leaseTracking || lease.leaseEmpty) {
    const unpinned = getUnpinnedLeaseState(ctx);
    if (unpinned.blocked) {
      recordFinding(
        ctx,
        "push-lease-unsafe",
        `BLOCKED: ${unpinned.source} allows only a lease pinned to a full commit id; this --force-with-lease pins none.`,
        "Use --force-with-lease=<ref>:<full-sha>, resolving <full-sha> in a separate step",
      );
      if (ctx.hardStop) return;
    }
  }
  scanPushForceAndRefspecs(ctx, words, subIdx);
}

function scanPushForceAndRefspecs(ctx, words, subIdx) {
  let operands = 0;
  let k = subIdx + 1;
  while (k < words.length && !ctx.hardStop) {
    const x = words[k];
    if (x === "--") {
      for (k++; k < words.length && !ctx.hardStop; k++) {
        if (words[k].startsWith("+")) {
          recordFinding(
            ctx,
            "push-force",
            "BLOCKED: a leading + on a push refspec is a force-push.",
            `Drop the +, or use ${PUSH_FORCE_FIX}`,
          );
        }
        operands++;
        if (!ctx.hardStop) checkPushRefspecDelete(ctx, words[k], operands);
      }
      break;
    }
    if (["-o", "--push-option", "--repo", "--receive-pack", "--exec"].includes(x)) {
      k += 2;
      continue;
    }
    if (
      (x.startsWith("-o") && x.length > 2) ||
      x.startsWith("--push-option=") ||
      x.startsWith("--repo=") ||
      x.startsWith("--receive-pack=") ||
      x.startsWith("--exec=")
    ) {
      k += 1;
      continue;
    }
    if (x.startsWith("--") && isPushValueOpt(x)) {
      k += 2;
      continue;
    }
    operands = checkPushToken(ctx, x, operands);
    k += 1;
  }
}

function checkPushToken(ctx, x, operands) {
  if (x === "--force") {
    recordFinding(
      ctx,
      "push-force",
      "BLOCKED: git push --force overwrites remote commits.",
      `Use ${PUSH_FORCE_FIX}`,
    );
  } else if (x.startsWith("--force-")) {
    return operands;
  } else if (x.startsWith("+")) {
    recordFinding(
      ctx,
      "push-force",
      "BLOCKED: a leading + on a push refspec is a force-push.",
      `Drop the +, or use ${PUSH_FORCE_FIX}`,
    );
  } else if (/^-[A-Za-z]+$/.test(x)) {
    if (x.includes("f")) {
      recordFinding(
        ctx,
        "push-force",
        "BLOCKED: git push -f overwrites remote commits.",
        `Use ${PUSH_FORCE_FIX}`,
      );
    }
  } else if (abbrevMatch("mirror", x, 1)) {
    recordFinding(
      ctx,
      "push-force",
      "BLOCKED: git push --mirror force-updates every remote ref.",
      "Push specific refs instead",
    );
  } else if (!x.startsWith("-")) {
    const nextOperands = operands + 1;
    checkPushRefspecDelete(ctx, x, nextOperands);
    return nextOperands;
  }
  return operands;
}

function evaluateReset(ctx, words, subIdx, locatingOpts, inv) {
  for (let k = subIdx + 1; k < words.length && !ctx.hardStop; k++) {
    const x = words[k];
    if (x === "--") break;
    if (!x.includes("=") && abbrevMatch("pathspec-from-file", x, 11)) {
      k += 1;
      continue;
    }
    if (abbrevMatch("hard", x, 1) && !checkTempScratch(ctx, inv, locatingOpts)) {
      recordFinding(
        ctx,
        "reset-hard",
        "BLOCKED: git reset --hard discards uncommitted work.",
        "Commit or stash first (git stash push -u), or use git reset --keep",
      );
    }
  }
}

function cleanExcludeSkip(x) {
  if (x === "-e") return 2;
  if (x.startsWith("-e") && x.length > 2) return 1;
  if (
    x.startsWith("--") &&
    x.includes("=") &&
    abbrevMatch("exclude", x.slice(0, x.indexOf("=")), 1)
  ) {
    return 1;
  }
  if (!x.includes("=") && abbrevMatch("exclude", x, 1)) return 2;
  return 0;
}

function stepCleanFlag(state, x) {
  const exSkip = cleanExcludeSkip(x);
  if (exSkip) return exSkip;
  if (x.startsWith("--no-")) {
    if (abbrevMatch("dry-run", `--${x.slice(5)}`, 1)) state.dry = false;
    return 1;
  }
  if (/^-[A-Za-z]*e[A-Za-z]*$/.test(x)) {
    const beforeE = x.slice(0, x.indexOf("e"));
    if (beforeE.includes("n")) state.dry = true;
    if (beforeE.includes("f")) state.forced += 1;
    return x.endsWith("e") ? 2 : 1;
  }
  const shortBundle = /^-[A-Za-z]+$/.test(x);
  if (x === "-n" || abbrevMatch("dry-run", x, 1) || (shortBundle && x.includes("n"))) {
    state.dry = true;
  }
  if (abbrevMatch("force", x, 1) || (shortBundle && x.includes("f"))) {
    state.forced += 1;
  }
  return 1;
}

function evaluateClean(ctx, words, subIdx, locatingOpts, inv) {
  const state = { dry: false, forced: 0 };
  for (let k = subIdx + 1; k < words.length; ) {
    if (words[k] === "--") break;
    k += stepCleanFlag(state, words[k]);
  }
  if (state.dry) return;
  for (let i = 0; i < state.forced && !ctx.hardStop; i++) {
    if (!checkTempScratch(ctx, inv, locatingOpts)) {
      recordFinding(
        ctx,
        "clean-force",
        "BLOCKED: git clean with a force flag permanently deletes untracked files.",
        "Preview with git clean -n",
      );
    }
  }
}

function scanTrailingPathspecs(ctx, words, startIdx, form, msg, fix, counts) {
  for (let k = startIdx; k < words.length && !ctx.hardStop; k++) {
    if (isTreeWidePathspec(words[k])) recordFinding(ctx, form, msg, fix);
    if (isExcludePathspec(words[k])) counts.excl++;
    else counts.pos++;
  }
}

function checkPathspecFromFile(ctx, x, form, sub) {
  if (!x.startsWith("--pathspec-")) return 0;
  const head = x.includes("=") ? x.slice(0, x.indexOf("=")) : x;
  if (!abbrevMatch("pathspec-from-file", head, 11)) return 1;
  recordFinding(
    ctx,
    form,
    `BLOCKED: git ${sub} --pathspec-from-file can address the whole worktree, and the file cannot be checked.`,
    "Pass explicit paths instead",
  );
  return x.includes("=") ? 1 : 2;
}

function checkoutOptionStep(x) {
  if (["-b", "-B", "--orphan", "--conflict"].includes(x)) return 2;
  if ((x.startsWith("-b") || x.startsWith("-B")) && x.length > 2) return 1;
  if (!x.includes("=") && (abbrevMatch("conflict", x, 1) || abbrevMatch("orphan", x, 2))) return 2;
  return 0;
}

function evaluateCheckout(ctx, words, subIdx) {
  const counts = { excl: 0, pos: 0, opseen: false };
  const wideMsg = "BLOCKED: a worktree-wide git checkout pathspec discards every unstaged change.";
  const wideFix = "Check out specific paths or stash first";
  for (let k = subIdx + 1; k < words.length && !ctx.hardStop; ) {
    const x = words[k];
    if (x === "--") {
      scanTrailingPathspecs(ctx, words, k + 1, "checkout-dot", wideMsg, wideFix, counts);
      break;
    }
    const skip = checkPathspecFromFile(ctx, x, "checkout-dot", "checkout") || checkoutOptionStep(x);
    if (skip) {
      k += skip;
      continue;
    }
    if (x === "-f" || abbrevMatch("force", x, 1) || (/^-[A-Za-z]+$/.test(x) && x.includes("f"))) {
      recordFinding(
        ctx,
        "checkout-force",
        "BLOCKED: git checkout -f/--force throws away local modifications.",
        "Commit or stash first",
      );
    }
    if (!ctx.hardStop && isTreeWidePathspec(x))
      recordFinding(ctx, "checkout-dot", wideMsg, wideFix);
    recordCheckoutOperand(counts, x);
    k += 1;
  }
  if (!ctx.hardStop && counts.excl > 0 && counts.pos === 0) {
    recordFinding(
      ctx,
      "checkout-dot",
      "BLOCKED: an exclude-only git checkout pathspec restores everything outside the excluded set.",
      "Add positive paths to scope the checkout",
    );
  }
}

function recordCheckoutOperand(counts, x) {
  if (x.startsWith("-")) return;
  if (isExcludePathspec(x)) {
    counts.excl++;
  } else if (counts.opseen || x.startsWith(":")) {
    counts.pos++;
  }
  counts.opseen = true;
}

function evaluateSwitch(ctx, words, subIdx) {
  let k = subIdx + 1;
  while (k < words.length && !ctx.hardStop) {
    const x = words[k];
    if (x === "--") break;
    if (["-c", "-C", "--orphan", "--conflict"].includes(x)) {
      k += 2;
      continue;
    }
    if ((x.startsWith("-c") || x.startsWith("-C")) && x.length > 2) {
      k += 1;
      continue;
    }
    if (
      x === "-f" ||
      abbrevMatch("force", x, 1) ||
      abbrevMatch("discard-changes", x, 2) ||
      (/^-[A-Za-z]+$/.test(x) && x.includes("f"))
    ) {
      recordFinding(
        ctx,
        "checkout-force",
        "BLOCKED: git switch -f/--discard-changes throws away local modifications.",
        "Commit or stash first",
      );
    }
    k += 1;
  }
}

function scanRestoreTargets(words, subIdx) {
  let staged = false;
  let worktree = false;
  for (let k = subIdx + 1; k < words.length; k++) {
    const x = words[k];
    if (x === "--") break;
    if (x.startsWith("--no-")) {
      const rest = `--${x.slice(5)}`;
      if (abbrevMatch("staged", rest, 2)) staged = false;
      if (abbrevMatch("worktree", rest, 1)) worktree = false;
    } else if (x.startsWith("--s") || x.startsWith("--w")) {
      if (abbrevMatch("staged", x, 2)) staged = true;
      if (abbrevMatch("worktree", x, 1)) worktree = true;
    } else if (/^-[A-Za-z]+$/.test(x)) {
      if (x.includes("S")) staged = true;
      if (x.includes("W")) worktree = true;
    }
  }
  return !staged || worktree;
}

function restoreOptionStep(x) {
  if (["-s", "--source", "--conflict"].includes(x)) return 2;
  if (!x.includes("=") && (abbrevMatch("source", x, 2) || abbrevMatch("conflict", x, 1))) return 2;
  return 0;
}

function evaluateRestore(ctx, words, subIdx) {
  if (!scanRestoreTargets(words, subIdx)) return;
  const counts = { excl: 0, pos: 0 };
  const wideMsg = "BLOCKED: a worktree-wide git restore pathspec discards every unstaged change.";
  const wideFix = "Restore specific paths or stash first";
  for (let k = subIdx + 1; k < words.length && !ctx.hardStop; ) {
    const x = words[k];
    if (x === "--") {
      scanTrailingPathspecs(ctx, words, k + 1, "restore-dot", wideMsg, wideFix, counts);
      break;
    }
    const skip = checkPathspecFromFile(ctx, x, "restore-dot", "restore") || restoreOptionStep(x);
    if (skip) {
      k += skip;
      continue;
    }
    if (isTreeWidePathspec(x)) recordFinding(ctx, "restore-dot", wideMsg, wideFix);
    if (!x.startsWith("-")) {
      if (isExcludePathspec(x)) counts.excl++;
      else counts.pos++;
    }
    k += 1;
  }
  if (!ctx.hardStop && counts.excl > 0 && counts.pos === 0) {
    recordFinding(
      ctx,
      "restore-dot",
      "BLOCKED: an exclude-only git restore pathspec discards everything outside the excluded set.",
      "Add positive paths to scope the restore",
    );
  }
}

function admitAliasWork(ctx, kind, payloadWords) {
  const key = JSON.stringify([kind, ctx.effectiveBase, ctx.aliasSeen, payloadWords]);
  if (ctx.aliasMemo.has(key)) return "duplicate";
  ctx.aliasMemo.add(key);
  ctx.aliasWork += 1;
  if (ctx.aliasWork > ctx.aliasWorkMax) {
    ctx.hardStop = {
      decision: "deny",
      reason: `BLOCKED: checking this git alias chain needs over ${ctx.aliasWorkMax} re-expansions. Run the subcommand directly.`,
      ruleId: "alias-traversal-cap",
      form: "alias-traversal-cap",
    };
    return "cap";
  }
  return "ok";
}

function expandAliases(ctx, inv, locatingOpts) {
  if (inv.aliasTerm === "config-env") {
    ctx.hardStop = {
      decision: "deny",
      reason: `BLOCKED: git alias '${inv.sub}' is defined via --config-env, so its expansion cannot be checked. Define it in git config or run the subcommand directly.`,
      ruleId: "config-env-alias",
      form: "config-env-alias",
    };
    return;
  }
  if (inv.aliasTerm !== "inline" || ctx.aliasSeen.includes(inv.sub)) return;
  if (ctx.aliasDepth >= ctx.aliasDepthMax) {
    ctx.hardStop = {
      decision: "deny",
      reason: `BLOCKED: checking this git alias chain needs over ${ctx.aliasWorkMax} re-expansions. Run the subcommand directly.`,
      ruleId: "alias-depth-cap",
      form: "alias-depth-cap",
    };
    return;
  }
  const savedSeen = [...ctx.aliasSeen];
  const savedBase = ctx.effectiveBase;
  ctx.aliasDepth += 1;
  ctx.aliasSeen = [...savedSeen, inv.sub];

  for (const exp of inv.aliasExpansions) {
    if (!exp || ctx.hardStop) continue;
    if (exp.startsWith("!")) {
      const reparse = gitAliasReparseCommand(exp, inv.words.slice(inv.subIdx + 1));
      const savedInherited = [...ctx.inheritedLocatingOpts];
      ctx.aliasSeen = [];
      ctx.inheritedLocatingOpts = extractInheritedLocatingOpts(inv.gi, inv.subIdx, inv.words);
      ctx.effectiveBase = composeGitEffectiveDir(savedBase, locatingOpts.slice(2));
      if (admitAliasWork(ctx, "shell", [reparse]) === "ok") {
        evaluateCommandText(ctx, reparse);
      }
      ctx.effectiveBase = savedBase;
      ctx.inheritedLocatingOpts = savedInherited;
      ctx.aliasSeen = [...savedSeen, inv.sub];
    } else {
      const expWords = envSSplit(exp);
      const nextWords = [
        ...inv.words.slice(0, inv.subIdx),
        ...expWords,
        ...inv.words.slice(inv.subIdx + 1),
      ];
      if (admitAliasWork(ctx, "git", nextWords) === "ok") {
        evaluateSegment(ctx, nextWords);
      }
    }
  }
  ctx.aliasDepth -= 1;
  ctx.aliasSeen = savedSeen;
  ctx.effectiveBase = savedBase;
}

function evaluateSegment(ctx, words) {
  if (ctx.hardStop || words.length === 0) return;
  const subCmd = shellCOperand(words, ctx.platform);
  if (subCmd !== null) {
    evaluateCommandText(ctx, subCmd);
    return;
  }
  const inv = resolveGitInvocation(words, ctx.varState, ctx.platform);
  if (!inv) return;
  const locatingOpts = collectGitLocatingOpts(
    inv.gi,
    inv.subIdx,
    inv.words,
    ctx.effectiveBase,
    inv.wrapperDirs,
    ctx.inheritedLocatingOpts,
  );
  expandAliases(ctx, inv, locatingOpts);
  if (ctx.hardStop) return;

  switch (inv.sub) {
    case "push":
      evaluatePush(ctx, inv.words, inv.subIdx, locatingOpts);
      break;
    case "reset":
      evaluateReset(ctx, inv.words, inv.subIdx, locatingOpts, inv);
      break;
    case "clean":
      evaluateClean(ctx, inv.words, inv.subIdx, locatingOpts, inv);
      break;
    case "checkout":
      evaluateCheckout(ctx, inv.words, inv.subIdx);
      break;
    case "switch":
      evaluateSwitch(ctx, inv.words, inv.subIdx);
      break;
    case "restore":
      evaluateRestore(ctx, inv.words, inv.subIdx);
      break;
    default:
      break;
  }
}

function evaluateCommandText(ctx, commandText) {
  if (ctx.hardStop) return;
  const parsed = ctx.parseSegments(commandText);
  if (!parsed.ok) {
    ctx.hardStop = {
      decision: "deny",
      reason: parsed.reason,
      ruleId: "shfmt-unparsable",
      form: "",
    };
    return;
  }
  for (const seg of parsed.segments) {
    evaluateSegment(ctx, seg);
    if (ctx.hardStop) return;
  }
}

/**
 * Evaluate a shell command for irreversible git operations.
 * Pure, harness-agnostic entry point usable from any editor, agent harness, or CI script.
 */
export function evaluateDangerousGitCommand(input) {
  const command = String(input?.command ?? "");
  if (!command) {
    return { decision: "allow", reason: "", ruleId: "", form: "", findings: [], warnings: [] };
  }
  if (command.includes("\0")) {
    const reason = "BLOCKED: the payload carries a NUL byte. Reissue the call without it.";
    return {
      decision: "deny",
      reason,
      ruleId: "nul-byte",
      form: "nul-byte",
      findings: [{ form: "nul-byte", ruleId: "nul-byte", reason }],
      warnings: [],
    };
  }
  if (command.length > MAX_COMMAND_LEN) {
    const reason = `BLOCKED: command over ${MAX_COMMAND_LEN} chars is too long to check. Split it into shorter commands.`;
    return {
      decision: "deny",
      reason,
      ruleId: "too-long",
      form: "too-long",
      findings: [{ form: "too-long", ruleId: "too-long", reason }],
      warnings: [],
    };
  }
  const ctx = createEvalContext(input);
  evaluateCommandText(ctx, command);

  if (ctx.hardStop) {
    return {
      decision: ctx.hardStop.decision,
      reason: ctx.hardStop.reason,
      ruleId: ctx.hardStop.ruleId,
      form: ctx.hardStop.form,
      findings: ctx.findings.length > 0 ? ctx.findings : [ctx.hardStop],
      warnings: ctx.warnings,
    };
  }
  if (ctx.findings.length > 0) {
    return {
      decision: "ask",
      reason: ctx.findings.map((f) => f.reason).join("\n\n"),
      ruleId: ctx.findings[0].ruleId,
      form: ctx.findings[0].form,
      findings: ctx.findings,
      warnings: ctx.warnings,
    };
  }
  return {
    decision: "allow",
    reason: "",
    ruleId: "",
    form: "",
    findings: [],
    warnings: ctx.warnings,
  };
}

export function parseCliArgs(argv) {
  const opts = {
    command: null,
    stdin: false,
    cwd: process.cwd(),
    tool: "Bash",
    allow: "",
    unpinnedLease: "allow",
    attended: false,
    unwatched: false,
  };
  for (let i = 0; i < argv.length; i++) {
    const arg = argv[i];
    if (arg === "--command") opts.command = argv[++i] ?? "";
    else if (arg === "--stdin") opts.stdin = true;
    else if (arg === "--cwd") opts.cwd = argv[++i] ?? process.cwd();
    else if (arg === "--tool") opts.tool = argv[++i] ?? "Bash";
    else if (arg === "--allow") opts.allow = argv[++i] ?? "";
    else if (arg === "--unpinned-lease") opts.unpinnedLease = argv[++i] ?? "allow";
    else if (arg === "--attended") opts.attended = true;
    else if (arg === "--unwatched") opts.unwatched = true;
    else if (arg === "-h" || arg === "--help") return { help: true };
    else return { error: `unknown option: ${arg}` };
  }
  if (!opts.stdin && opts.command === null) {
    return { error: "missing required --command <cmd> or --stdin" };
  }
  return opts;
}

async function readAllStdin() {
  const chunks = [];
  for await (const chunk of process.stdin) chunks.push(chunk);
  return Buffer.concat(chunks).toString("utf8");
}

async function main() {
  const parsed = parseCliArgs(process.argv.slice(2));
  if (parsed.help) {
    process.stdout.write(
      "usage: node dangerous-git-policy.mjs --command <cmd> [--cwd <dir>] [--tool Bash|PowerShell] [--allow <csv>] [--unpinned-lease allow|block] [--attended] [--unwatched]\n",
    );
    process.exit(0);
  }
  if (parsed.error) {
    process.stderr.write(`dangerous-git-policy: ${parsed.error}\n`);
    process.exit(1);
  }
  let input = parsed;
  if (parsed.stdin) {
    try {
      const body = JSON.parse(await readAllStdin());
      input = { ...parsed, ...body };
    } catch (err) {
      process.stderr.write(`dangerous-git-policy: invalid JSON on stdin: ${err.message}\n`);
      process.exit(1);
    }
  }
  const result = evaluateDangerousGitCommand(input);
  process.stdout.write(
    `${JSON.stringify({
      decision: result.decision,
      reason: result.reason,
      ruleId: result.ruleId,
      form: result.form,
      findings: result.findings,
    })}\n`,
  );
  process.exit(result.decision === "deny" ? 2 : 0);
}

function invokedDirectly() {
  const arg = process.argv[1];
  if (!arg) return false;
  try {
    return realpathSync(arg) === realpathSync(fileURLToPath(import.meta.url));
  } catch {
    return path.resolve(arg) === fileURLToPath(import.meta.url);
  }
}

if (invokedDirectly()) {
  main();
}
