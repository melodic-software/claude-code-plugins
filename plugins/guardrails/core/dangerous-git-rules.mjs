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

// Separate-word value options, exact spellings only: an abbreviation is read as a flag.
const FETCH_VALUE_LONGS = [
  "depth",
  "deepen",
  "shallow-since",
  "shallow-exclude",
  "refmap",
  "server-option",
  "upload-pack",
  "jobs",
  "negotiation-tip",
  "filter",
  "recurse-submodules-default",
  "submodule-prefix",
];
const TRANSFER_VALUE_OPTIONS = {
  clone: {
    longs: new Set([
      "origin",
      "branch",
      "upload-pack",
      "reference",
      "reference-if-able",
      "separate-git-dir",
      "depth",
      "shallow-since",
      "shallow-exclude",
      "config",
      "server-option",
      "jobs",
      "filter",
      "template",
      "bundle-uri",
      "ref-format",
      "revision",
    ]),
    shorts: "obucj",
  },
  fetch: { longs: new Set(FETCH_VALUE_LONGS), shorts: "oj" },
  pull: { longs: new Set([...FETCH_VALUE_LONGS, "strategy", "strategy-option"]), shorts: "ojsX" },
};

function scanTransferOperands(sub, words, subIdx) {
  const { longs, shorts } = TRANSFER_VALUE_OPTIONS[sub];
  const scan = { operands: [], all: false, multiple: false };
  for (let k = subIdx + 1; k < words.length; k++) {
    const x = words[k];
    if (x === "--") {
      scan.operands.push(...words.slice(k + 1));
      break;
    }
    if (x === "--all") scan.all = true;
    else if (x === "--no-all") scan.all = false;
    else if (x === "--multiple") scan.multiple = true;
    else if (x.startsWith("--") && x.includes("=")) continue;
    else if (x.startsWith("--") && x.length > 2) {
      if (longs.has(x.slice(2))) k += 1;
    } else if (x.startsWith("-") && x.length > 1) {
      for (let i = 1; i < x.length; i++) {
        if (shorts.includes(x[i])) {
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

export function localSourcePath(src, home) {
  if (!src) return null;
  if (/^[A-Za-z0-9._~-]+::/.test(src) || src.startsWith("\\\\") || src.startsWith("//")) return null;
  let p;
  if (src.startsWith("file://")) {
    p = src.slice("file://".length);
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
  if (sourcePath === null) return;
  const kind = ctx.readLocalSourceState(chdirOptsOf(locatingOpts), sourcePath, locatingOpts);
  if (!kind) return;
  recordFinding(
    ctx,
    "local-partial-source",
    `BLOCKED: git ${sub} reads from ${src}, a local ${kind} clone. A clone or fetch served from a shallow or partial local clone nests on-demand fetches that can run for hours; one ran over 5 hours and starved the host of memory on 2026-12-18.`,
    "Clone or fetch from the forge URL (https:// or ssh://) instead",
  );
}

export function evaluateClone(ctx, words, subIdx, locatingOpts) {
  const scan = scanTransferOperands("clone", words, subIdx);
  if (scan.operands.length > 0) checkTransferSource(ctx, "clone", scan.operands[0], locatingOpts);
}

export function evaluateFetch(ctx, sub, words, subIdx, locatingOpts) {
  const scan = scanTransferOperands(sub, words, subIdx);
  let names;
  if (scan.all) names = ctx.listRemotes(locatingOpts);
  else if (scan.multiple && scan.operands.length > 0) names = scan.operands;
  else names = [scan.operands[0] ?? ""];
  for (const name of names) {
    if (ctx.hardStop) return;
    checkTransferSource(ctx, sub, ctx.readRemoteUrl(locatingOpts, name), locatingOpts);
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
