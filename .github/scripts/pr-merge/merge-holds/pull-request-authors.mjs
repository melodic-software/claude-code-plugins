export const LANES_APP_LOGIN = "melodic-automation-lanes[bot]";
const isSingleBaselineFile = (author, files, baselineFile) =>
  typeof baselineFile === "string" &&
  baselineFile !== "" &&
  author?.type === "Bot" &&
  Array.isArray(files) &&
  files.length === 1 &&
  files[0] === baselineFile;
export const baselineOnly = (author, files, appId, baselineFile) =>
  isSingleBaselineFile(author, files, baselineFile) &&
  String(author.login).toLowerCase() === LANES_APP_LOGIN &&
  /^[1-9][0-9]*$/.test(String(appId)) &&
  String(author.id) === String(appId);
export const baselineOnlyFor = (author, files, login, baselineFile) =>
  isSingleBaselineFile(author, files, baselineFile) &&
  loginKey(login) !== "" &&
  loginKey(author.login) === loginKey(login);
export const syncedCopy = (pull, config) =>
  pull?.user?.type === "Bot" &&
  Array.isArray(config?.apps) &&
  config.apps.includes(pull.user.id) &&
  typeof config.branch === "string" &&
  config.branch !== "" &&
  pull.head?.ref === config.branch &&
  typeof pull.head?.repo?.full_name === "string" &&
  pull.head.repo.full_name === pull.base?.repo?.full_name;
export const syncedCopyNote = (branch) =>
  `a merge.synced-copy App's pull request from ${branch}, whose files the managed-files guard holds to the standards sync manifest, merges with no pr-verify verdict or merge-risk hold`;
export const DEPENDENCY_MANAGERS = Object.freeze([
  "dependabot",
  "dependabot-preview",
  "renovate",
  "renovate-bot",
]);
export const isDependencyManager = (user) =>
  user?.type === "Bot" &&
  DEPENDENCY_MANAGERS.includes(
    String(user.login ?? "")
      .toLowerCase()
      .replace(/^app\//, "")
      .replace(/\[bot\]$/, ""),
  );
export const loginKey = (login) =>
  String(login ?? "")
    .trim()
    .toLowerCase()
    .replace(/\[bot\]$/, "");
export const VERIFY_AUTHORS = Object.freeze(["lane", "lane-or-owner", "any"]);
export function authorSkip(user, verifyAuthors, laneIdentity, ownerIds) {
  const lane = () =>
    loginKey(laneIdentity) !== "" &&
    user?.type === "Bot" &&
    loginKey(user.login) === loginKey(laneIdentity);
  const owner = () => (user?.type === "User" || user?.type === "Bot") && ownerIds.includes(user.id);
  if (isDependencyManager(user)) return "dependency-manager";
  if (!VERIFY_AUTHORS.includes(verifyAuthors)) return "verify-authors-invalid";
  if (verifyAuthors === "lane" && !lane()) return "author-not-lane";
  if (verifyAuthors === "lane-or-owner" && !lane() && !owner()) return "author-not-lane-or-owner";
  return null;
}
const JUDGED_AUTHOR_HOLDS = Object.freeze([
  "verify:fail",
  "verify:earlier-fail",
  "verify:repeated-fail",
]);
export const judgedAuthorHolds = (refusal) => JUDGED_AUTHOR_HOLDS.includes(refusal);
export const baselineNote = (baselineFile) =>
  `the lanes App's pull request changes only ${baselineFile} (merge.baseline-file), which merges with no linked issue or pr-verify verdict`;
