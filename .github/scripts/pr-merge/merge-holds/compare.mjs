import { DIFF } from "./github-transport.mjs";
import { diffFiles } from "./unified-diff.mjs";

export function sameNetChange(decided, current, diffs = null) {
  const net = (files, capped) => {
    if (!Array.isArray(files) || (capped && files.length >= COMPARE_FILES)) return null;
    const byName = new Map();
    for (const f of files) {
      if (typeof f?.filename !== "string" || typeof f.patch !== "string" || byName.has(f.filename))
        return null;
      byName.set(
        f.filename,
        JSON.stringify([f.status ?? null, f.previous_filename ?? null, f.patch, f.modes ?? null]),
      );
    }
    return byName;
  };
  let [then, now] = [net(decided?.files, true), net(current?.files, true)];
  if (Array.isArray(diffs) && diffs.length === 2) {
    const parsed = diffs.map(diffFiles);
    if (!diffCovers(decided, parsed[0]) || !diffCovers(current, parsed[1])) return false;
    [then, now] = parsed.map((files) => net(files, false));
  }
  return (
    then !== null &&
    now !== null &&
    then.size === now.size &&
    [...then].every(([name, value]) => now.get(name) === value)
  );
}

// https://docs.github.com/en/rest/commits/commits#compare-two-commits
export const COMPARE_FILES = 300;

export const needsDiff = (compare) =>
  Array.isArray(compare?.files) &&
  (compare.files.length >= COMPARE_FILES ||
    compare.files.some((f) => typeof f?.patch !== "string"));

export function diffCovers(compare, files) {
  if (
    !Array.isArray(files) ||
    !Array.isArray(compare?.files) ||
    files.length < compare.files.length
  )
    return false;
  const byName = new Map(files.map((f) => [f.filename, f]));
  return compare.files.every(
    (f) =>
      byName.has(f?.filename) &&
      (f.previous_filename ?? null) === (byName.get(f.filename).previous_filename ?? null),
  );
}

export async function wholeCompare(read, readDiff, path) {
  const whole = { ...(await read(`${path}?per_page=100&page=1`)) };
  if (Array.isArray(whole.commits)) {
    whole.commits = [...whole.commits];
    for (
      let page = 2;
      whole.commits.length < whole.total_commits && whole.commits.length === (page - 1) * 100;
      page += 1
    ) {
      const more = (await read(`${path}?per_page=100&page=${page}`))?.commits;
      if (Array.isArray(more)) whole.commits.push(...more);
    }
  }
  if (readDiff && Array.isArray(whole.files) && whole.files.length >= COMPARE_FILES) {
    const files = diffFiles(await readDiff(path));
    if (files === null) throw new Error(`the diff of ${path} does not parse`);
    if (!diffCovers(whole, files))
      throw new Error(`the diff of ${path} names fewer files than its listing`);
    whole.files = files;
  }
  return whole;
}

// https://docs.github.com/en/rest/commits/commits#compare-two-commits
export const wholeCommits = async (read, path, answer) =>
  Array.isArray(answer?.commits) &&
  Number.isInteger(answer.total_commits) &&
  answer.commits.length < answer.total_commits
    ? wholeCompare(read, null, path)
    : answer;

export const capDiffs = async (github, repo, ranges, compares) =>
  compares.some(needsDiff)
    ? Promise.all(
        ranges.map((range) =>
          github("GET", `/repos/${repo}/compare/${range}`, undefined, { Accept: DIFF }),
        ),
      )
    : null;

export const listedCommits = (compare) =>
  Array.isArray(compare?.commits) &&
  Number.isInteger(compare.total_commits) &&
  compare.total_commits === compare.commits.length
    ? compare.commits
    : null;
