import { Buffer } from "node:buffer";

import {
  abbrevMatch,
  isExcludePathspec,
  isTreeWidePathspec,
  TEAM_CONFIG_REL,
} from "./git-probes.mjs";

const PUSH_FORCE_FIX = "--force-with-lease=<ref>:<full-sha>";
const UNSAFE_TEMP_SCRATCH_RE = /[[\];&|\n\r$\\'"`(){}<>*?#]/;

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

export function recordFinding(ctx, form, msg, fix) {
  if (ctx.allowSet.has(form)) return;
  const reason = `${msg} ${fix}; or the user adds ${form} to block_dangerous_git_allow.`;
  if (!ctx.findings.some((f) => f.reason === reason)) {
    ctx.findings.push({ form, ruleId: form, reason });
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

function applyPushNegation(state, negated) {
  if (abbrevMatch("dry-run", negated, 2)) state.dry = false;
  if (abbrevMatch("delete", negated, 2)) state.deleteFlag = false;
  if (abbrevMatch("prune", negated, 3)) state.pruneFlag = false;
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
  if (x === "-d" || abbrevMatch("delete", x, 2) || (/^-[A-Za-z]+$/.test(x) && x.includes("d"))) {
    state.deleteFlag = true;
  }
  if (abbrevMatch("prune", x, 2)) {
    state.pruneFlag = true;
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

function scanPushLeaseOptions(ctx, words, subIdx, locatingOpts) {
  const state = {
    dry: false,
    deleteFlag: false,
    pruneFlag: false,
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

export function evaluatePush(ctx, words, subIdx, locatingOpts) {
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
  if (lease.deleteFlag) {
    recordFinding(
      ctx,
      "push-delete",
      "BLOCKED: git push --delete/-d deletes remote refs.",
      "Leave the remote ref, or ask the user to delete it",
    );
    if (ctx.hardStop) return;
  }
  if (lease.pruneFlag) {
    recordFinding(
      ctx,
      "push-delete",
      "BLOCKED: git push --prune deletes remote refs absent locally.",
      "Push specific refs without --prune, or ask the user to prune them",
    );
    if (ctx.hardStop) return;
  }
  scanPushForceAndRefspecs(ctx, words, subIdx);
}

export function evaluateReset(ctx, words, subIdx, locatingOpts, inv) {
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

export function evaluateClean(ctx, words, subIdx, locatingOpts, inv) {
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

function scanTrailingPathspecs(ctx, words, startIdx, { form, msg, fix }, counts) {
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

function recordCheckoutOperand(counts, x) {
  if (x.startsWith("-")) return;
  if (isExcludePathspec(x)) {
    counts.excl++;
  } else if (counts.opseen || x.startsWith(":")) {
    counts.pos++;
  }
  counts.opseen = true;
}

export function evaluateCheckout(ctx, words, subIdx) {
  const counts = { excl: 0, pos: 0, opseen: false };
  const wideMsg = "BLOCKED: a worktree-wide git checkout pathspec discards every unstaged change.";
  const wideFix = "Check out specific paths or stash first";
  for (let k = subIdx + 1; k < words.length && !ctx.hardStop; ) {
    const x = words[k];
    if (x === "--") {
      scanTrailingPathspecs(ctx, words, k + 1, { form: "checkout-dot", msg: wideMsg, fix: wideFix }, counts);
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

export function evaluateSwitch(ctx, words, subIdx) {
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

export const REMOTE_PROBE_CAP = 32;

const FETCH_VALUE_LONG_SPECS = [
  ["depth", 3],
  ["deepen", 3],
  ["shallow-since", 9],
  ["shallow-exclude", 9],
  ["refmap", 4],
  ["server-option", 3],
  ["upload-pack", 3],
  ["jobs", 1],
  ["negotiation-tip", 9],
  ["filter", 2],
  ["recurse-submodules-default", 19],
  ["submodule-prefix", 2],
];
const TRANSFER_VALUE_OPTIONS = {
  clone: {
    longs: [
      ["origin", 1],
      ["branch", 2],
      ["upload-pack", 1],
      ["reference", 4],
      ["reference-if-able", 10],
      ["separate-git-dir", 3],
      ["depth", 2],
      ["shallow-since", 10],
      ["shallow-exclude", 9],
      ["config", 2],
      ["server-option", 3],
      ["jobs", 1],
      ["filter", 1],
      ["template", 2],
      ["bundle-uri", 2],
      ["ref-format", 4],
      ["revision", 3],
    ],
    shorts: "obucj",
  },
  fetch: { longs: FETCH_VALUE_LONG_SPECS, shorts: "oj" },
  pull: {
    longs: [...FETCH_VALUE_LONG_SPECS, ["strategy", 3], ["strategy-option", 9], ["cleanup", 2]],
    shorts: "ojsX",
  },
};

function isTransferValueLong(longs, word) {
  if (!word.startsWith("--") || word.length <= 2 || word.includes("=")) return false;
  for (const [full, min] of longs) {
    if (abbrevMatch(full, word, min)) return true;
  }
  return false;
}

function scanTransferOperands(sub, words, subIdx) {
  const { longs, shorts } = TRANSFER_VALUE_OPTIONS[sub];
  const scan = { operands: [], all: -1, multiple: false };
  for (let k = subIdx + 1; k < words.length; k++) {
    const x = words[k];
    if (x === "--") {
      scan.operands.push(...words.slice(k + 1));
      break;
    }
    if (x.startsWith("--") && x.includes("=")) continue;
    if (x.startsWith("--") && x.length > 2) {
      if (sub === "fetch" && abbrevMatch("all", x, 2)) scan.all = 1;
      else if (sub === "fetch" && abbrevMatch("no-all", x, 5)) scan.all = 0;
      else if (sub === "fetch" && abbrevMatch("multiple", x, 1)) scan.multiple = true;
      else if (sub === "fetch" && abbrevMatch("no-multiple", x, 4)) scan.multiple = false;
      else if (x === "--all") scan.all = 1;
      else if (x === "--no-all") scan.all = 0;
      else if (x === "--multiple") scan.multiple = true;
      else if (isTransferValueLong(longs, x)) k += 1;
    } else if (x.startsWith("-") && x.length > 1) {
      for (let i = 1; i < x.length; i++) {
        if (sub === "fetch" && x[i] === "m") {
          scan.multiple = true;
        } else if (shorts.includes(x[i])) {
          if (i === x.length - 1) k += 1;
          break;
        }
      }
    } else {
      scan.operands.push(x);
    }
  }
  return scan;
}

function percentDecodeFilePath(raw) {
  const bytes = [];
  for (let i = 0; i < raw.length; ) {
    if (raw[i] === "%" && i + 2 < raw.length) {
      const hex = raw.slice(i + 1, i + 3);
      if (/^[0-9A-Fa-f]{2}$/.test(hex) && hex !== "00") {
        bytes.push(Number.parseInt(hex, 16));
        i += 3;
        continue;
      }
    }
    const cp = raw.codePointAt(i);
    const step = cp > 0xffff ? 2 : 1;
    const chBytes = Buffer.from(raw.slice(i, i + step), "utf8");
    for (const b of chBytes) bytes.push(b);
    i += step;
  }
  return Buffer.from(bytes).toString("utf8");
}

export function localSourcePath(src, home) {
  if (!src) return null;
  if (/^[A-Za-z0-9._~-]+::/.test(src) || src.startsWith("\\\\") || src.startsWith("//")) return null;
  let p;
  if (src.startsWith("file://")) {
    let raw = src.slice("file://".length);
    if (/^localhost\//i.test(raw)) raw = raw.slice("localhost".length);
    p = percentDecodeFilePath(raw);
  } else if (/^[A-Za-z][A-Za-z0-9+.-]*:\/\//.test(src)) {
    return null;
  } else if (src.includes(":") && !/^[A-Za-z]:[\\/]/.test(src)) {
    if (!src.slice(0, src.indexOf(":")).includes("/")) return null;
    p = src;
  } else {
    p = src;
  }
  if (!p) return null;
  if (home) {
    if (p === "~") p = home;
    else if (p.startsWith("~/")) p = `${home}/${p.slice(2)}`;
  }
  return p;
}

function chdirOptsOf(locatingOpts) {
  const out = [];
  for (let j = 0; j + 1 < locatingOpts.length; j++) {
    if (locatingOpts[j] === "-C") {
      out.push("-C", locatingOpts[j + 1]);
      j += 1;
    }
  }
  return out;
}

function checkTransferSource(ctx, sub, src, locatingOpts) {
  const sourcePath = localSourcePath(src, ctx.env.HOME);
  if (sourcePath === null) return false;
  const kind = ctx.readLocalSourceState(chdirOptsOf(locatingOpts), sourcePath, locatingOpts, sub);
  if (!kind) return false;
  recordFinding(
    ctx,
    "local-partial-source",
    `BLOCKED: git ${sub} reads from ${src}, a local ${kind} clone. A clone or fetch served from a shallow or partial local clone nests on-demand fetches that can run for hours and exhaust the host's memory.`,
    "Clone or fetch from the forge URL (https:// or ssh://) instead",
  );
  return true;
}

export function evaluateClone(ctx, words, subIdx, locatingOpts) {
  const scan = scanTransferOperands("clone", words, subIdx);
  if (scan.operands.length > 0) checkTransferSource(ctx, "clone", scan.operands[0], locatingOpts);
}

function expandFetchTargets(ctx, sub, scan, locatingOpts) {
  const useAll =
    scan.all === 1 || (scan.all === -1 && scan.operands.length === 0 && ctx.readFetchAll(locatingOpts));
  if (useAll) return ctx.listRemotes(locatingOpts);
  const rawNames =
    scan.multiple && scan.operands.length > 0 ? scan.operands : [scan.operands[0] ?? ""];
  if (sub !== "fetch") return rawNames;
  const expanded = [];
  for (const name of rawNames) {
    if (!name) {
      expanded.push("");
      continue;
    }
    const members = ctx.readRemoteGroup(locatingOpts, name);
    if (members.length > 0) {
      expanded.push(...members);
      if (members.length === 1 && members[0] !== name) expanded.push(name);
    } else {
      expanded.push(name);
    }
  }
  return expanded;
}

export function evaluateFetch(ctx, sub, words, subIdx, locatingOpts) {
  const scan = scanTransferOperands(sub, words, subIdx);
  const targets = expandFetchTargets(ctx, sub, scan, locatingOpts);
  const cap = ctx.remoteProbeCap ?? REMOTE_PROBE_CAP;
  const seen = new Set();
  let probed = 0;
  let hit = false;
  for (const name of targets) {
    if (ctx.hardStop) return;
    if (name) {
      if (seen.has(name)) continue;
      seen.add(name);
    }
    if (probed >= cap) {
      if (!hit) {
        recordFinding(
          ctx,
          "local-partial-source",
          `BLOCKED: git ${sub} spans over ${cap} remotes, too many to probe for local shallow or partial clones.`,
          "Fetch one remote by name instead",
        );
      }
      return;
    }
    probed += 1;
    if (checkTransferSource(ctx, sub, ctx.readRemoteUrl(locatingOpts, name), locatingOpts)) {
      hit = true;
    }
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

export function evaluateRestore(ctx, words, subIdx) {
  if (!scanRestoreTargets(words, subIdx)) return;
  const counts = { excl: 0, pos: 0 };
  const wideMsg = "BLOCKED: a worktree-wide git restore pathspec discards every unstaged change.";
  const wideFix = "Restore specific paths or stash first";
  for (let k = subIdx + 1; k < words.length && !ctx.hardStop; ) {
    const x = words[k];
    if (x === "--") {
      scanTrailingPathspecs(ctx, words, k + 1, { form: "restore-dot", msg: wideMsg, fix: wideFix }, counts);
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
