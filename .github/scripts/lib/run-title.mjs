const UNBLOCK_PREFIXES = Object.freeze(["PR Unblock"]);

export const PREFIXES = Object.freeze({
  "on-pull-request-merge.yml": Object.freeze(["PR Merge"]),
  "pr-rate-merge-risk.yml": Object.freeze(["PR Rate Merge Risk"]),
  ...Object.fromEntries(
    ["resolve-conflicts", "address-feedback", "review-dependency", "fix-ci", "sync-shared-copies", "fix-test-scope"].map((activity) => [`pr-unblock-${activity}.yml`, UNBLOCK_PREFIXES]),
  ),
});

const withPrefix = (prefixes, rest) => prefixes.map((prefix) => `${prefix}${rest}`);
const each = (workflow, rest) => withPrefix(PREFIXES[workflow], rest);
const anchored = (workflow, rest, flags = "") => new RegExp(`^(?:${PREFIXES[workflow].join("|")})${rest}$`, flags);

export const prMergeTitle = (pr) => each("on-pull-request-merge.yml", `: arm #${pr}`)[0];
export const PR_MERGE_TITLE = anchored("on-pull-request-merge.yml", ": arm #(.*)", "s");

export const mergeRiskTitle = (pr, head) => each("pr-rate-merge-risk.yml", ` #${pr} ${head}`)[0];
export const isMergeRiskTitle = (title, pr, head) => each("pr-rate-merge-risk.yml", ` #${pr} ${head}`).includes(title);

export const prUnblockTitle = (activity, number) => withPrefix(UNBLOCK_PREFIXES, ` ${activity} #${number}`)[0];
export const isPrUnblockTitle = (title, activity, number) => withPrefix(UNBLOCK_PREFIXES, ` ${activity} #${number}`).includes(title);
export const PR_UNBLOCK_TITLE = new RegExp(`^(?:${UNBLOCK_PREFIXES.join("|")}) ([a-z]+(?:-[a-z]+)*) #([1-9][0-9]{0,9})$`);
