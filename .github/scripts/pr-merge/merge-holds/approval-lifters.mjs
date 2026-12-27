import { approvalCarry, baseMergesOnly, mergedParents } from "./approval-carry.mjs";
import { autoDismissed, byLogin, fromRest, liftsOf } from "./approving-reviews.mjs";
import { capDiffs, sameNetChange, wholeCommits } from "./compare.mjs";
import { BRANCH, isSha } from "./github-syntax.mjs";
import { pages } from "./github-transport.mjs";
import { diffFiles } from "./unified-diff.mjs";

export async function baseParents(compare, tip, then, now) {
  const inBase = new Set();
  for (const sha of mergedParents(then, now)) {
    if (["ahead", "identical"].includes((await compare(`${sha}...${tip}`))?.status))
      inBase.add(sha);
  }
  return inBase;
}

export async function baseTip(github, repo, base, mainTip = undefined) {
  if (base === "main" && isSha(mainTip)) return mainTip;
  const sha = (await github("GET", `/repos/${repo}/git/ref/heads/${base}`))?.object?.sha;
  if (!isSha(sha)) throw new Error(`the base branch ${base} did not resolve`);
  return sha;
}

function parseLiftersOptions(rest) {
  if (rest.length === 1 && !(rest[0] instanceof Set) && rest[0] && typeof rest[0] === "object") {
    return {
      humans: rest[0].humans,
      holdPaths: rest[0].holdPaths,
      mainTip: rest[0].mainTip,
      carryRefuses: rest[0].carryRefuses,
    };
  }
  const [humans, holdPaths, opts = {}] = rest;
  return { humans, holdPaths, mainTip: opts?.mainTip, carryRefuses: opts?.carryRefuses };
}

export function makeLiftReaders(github, repo) {
  const compares = new Map();
  const compare = async (range) => {
    if (!compares.has(range))
      compares.set(range, await github("GET", `/repos/${repo}/compare/${range}`));
    return compares.get(range);
  };
  const whole = async (range) =>
    wholeCommits(
      (path) => github("GET", path),
      `/repos/${repo}/compare/${range}`,
      await compare(range),
    );
  const treeReads = new Map();
  const tree = async (sha) => {
    if (!treeReads.has(sha))
      treeReads.set(sha, await github("GET", `/repos/${repo}/git/trees/${sha}?recursive=1`));
    return treeReads.get(sha);
  };
  return { compare, whole, tree };
}

async function evaluateCarryLift({
  github,
  repo,
  pull,
  head,
  tip,
  sha,
  dismissal,
  holdPaths,
  carryRefuses,
  readers,
}) {
  const sha40 = (value) => (isSha(value) ? value : null);
  const [then, now] = [
    await readers.whole(`${tip}...${sha}`),
    await readers.whole(`${tip}...${head}`),
  ];
  const diffs = await capDiffs(github, repo, [`${tip}...${sha}`, `${tip}...${head}`], [then, now]);
  const listed = diffs ? diffFiles(diffs[1])?.length : now?.files?.length;
  if (!Array.isArray(now?.files) || listed !== pull.changed_files) return false;
  const inBase = await baseParents(readers.compare, tip, then, now);
  let [merges, based, trees, mergeDiffs] = [null, null, null, null];
  const [from, to] = [sha40(then?.merge_base_commit?.sha), sha40(now?.merge_base_commit?.sha)];
  if (baseMergesOnly(then, now, sha, inBase) && !sameNetChange(then, now, diffs) && from && to) {
    [merges, based] = [
      await readers.whole(`${sha}...${head}`),
      await readers.whole(`${from}...${to}`),
    ];
    mergeDiffs = await capDiffs(
      github,
      repo,
      [`${sha}...${head}`, `${from}...${to}`],
      [merges, based],
    );
    trees = [await readers.tree(head), await readers.tree(to)];
  }
  if (
    approvalCarry(then, now, sha, inBase, {
      merges,
      based,
      dismissal,
      trees,
      diffs,
      mergeDiffs,
      carryRefuses,
    })
  )
    return true;
  if (holdPaths === undefined || carryRefuses === null) return false;
  if (merges === null) merges = await readers.whole(`${sha}...${head}`).catch(() => null);
  if (mergeDiffs === null && merges !== null)
    mergeDiffs = await capDiffs(github, repo, [`${sha}...${head}`], [merges]).catch(() => null);
  return approvalCarry(then, now, sha, inBase, {
    merges,
    based,
    dismissal,
    trees,
    holdPaths,
    diffs,
    mergeDiffs,
    carryRefuses,
  });
}

export async function liftersOf(github, repo, number, head, ...rest) {
  const { humans, holdPaths, mainTip, carryRefuses } = parseLiftersOptions(rest);
  try {
    const pull = await github("GET", `/repos/${repo}/pulls/${number}`);
    const base = pull?.base?.ref;
    if (
      pull?.head?.sha !== head ||
      pull?.head?.repo?.full_name !== repo ||
      !BRANCH.test(String(base))
    )
      return { lifters: [] };
    const reviews = (await pages(github, `/repos/${repo}/pulls/${number}/reviews`)).map(fromRest);
    const dismissed = reviews.some(
      (r) => r.isUser && humans.has(r.userId) && r.state === "DISMISSED",
    )
      ? await pages(github, `/repos/${repo}/issues/${number}/timeline`).then(
          autoDismissed,
          () => new Map(),
        )
      : new Map();
    const lifts = liftsOf(reviews, humans, dismissed);
    const carrying =
      lifts.some(({ sha }) => sha !== head) &&
      (await github("GET", `/repos/${repo}`))?.default_branch === base;
    const tip = carrying ? await baseTip(github, repo, base, mainTip) : null;
    const readers = makeLiftReaders(github, repo);
    const lifters = new Set();
    for (const { login, sha, dismissal } of lifts) {
      if (sha === head) {
        if (dismissal === null) lifters.add(login);
      } else if (
        carrying &&
        (await evaluateCarryLift({
          github,
          repo,
          pull,
          head,
          tip,
          sha,
          dismissal,
          holdPaths,
          carryRefuses,
          readers,
        }))
      ) {
        lifters.add(login);
      }
    }
    return { lifters: [...lifters].sort(byLogin) };
  } catch {
    return { lifters: [] };
  }
}
