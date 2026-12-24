import { execFileSync } from "node:child_process";
import { appendFileSync, existsSync, readFileSync } from "node:fs";
import path from "node:path";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { parseMergeGroupRef, provenMergeGroupExit } from "./merge-group-exit.mjs";

const REPO_RE = /^[A-Za-z0-9._-]+\/[A-Za-z0-9._-]+$/u;
const SHA40_RE = /^[0-9a-f]{40}$/u;
const POSITIVE_INT_RE = /^[1-9][0-9]*$/u;
const NON_NEGATIVE_INT_RE = /^[0-9]+$/u;

const RELEASE_BOT_LOGIN = "melodic-release[bot]";
const STANDARDS_SYNC_BOT_LOGIN = "melodic-standards-sync[bot]";
const DEPENDABOT_LOGIN = "dependabot[bot]";
const DEPENDABOT_GRAPHQL_LOGIN = "dependabot";

const REFERENCED_REVIEW_WORKFLOW =
  "melodic-software/ci-workflows/.github/workflows/review-pull-request.yml@main";
const REFERENCED_VERIFY_WORKFLOW =
  "melodic-software/ci-workflows/.github/workflows/verify-trigger.yml@main";

const STANDARDS_SYNC_EXEMPTIONS_FILE = ".github/standards-sync-review-exempt.json";

const MERGE_QUEUE_AUTHORS_QUERY = `query($o: String!, $r: String!, $b: String!) {
  repository(owner: $o, name: $r) {
    mergeQueue(branch: $b) {
      entries(first: 100) {
        totalCount
        nodes {
          position
          pullRequest {
            number
            author {
              __typename
              login
            }
          }
        }
      }
    }
  }
}`;

function isPlainObject(value) {
  return value !== null && typeof value === "object" && !Array.isArray(value);
}

function isPositiveInt(value) {
  return typeof value === "number" && Number.isInteger(value) && value > 0;
}

function normalizeBranch(branch) {
  return String(branch ?? "").replace(/^refs\/heads\//u, "");
}

function escapeRegExp(text) {
  return String(text).replace(/[.*+?^${}()|[\]\\]/gu, "\\$&");
}

function escapeAnnotation(text) {
  return String(text).replaceAll("%", "%25").replaceAll("\r", "%0D").replaceAll("\n", "%0A");
}

function flattenPages(pages) {
  if (!Array.isArray(pages)) {
    throw new Error("expected array from paginated GitHub API response");
  }
  if (pages.length === 0) return [];
  if (pages.every(Array.isArray)) return pages.flat();
  return pages;
}

function createDefaultGh() {
  return {
    rest(endpoint, { paginate = false } = {}) {
      const args = ["api", endpoint];
      if (paginate) args.push("--paginate", "--slurp");
      const out = execFileSync("gh", args, {
        encoding: "utf8",
        maxBuffer: 32 * 1024 * 1024,
      });
      return JSON.parse(out);
    },
    queryMergeQueue(vars) {
      const args = ["api", "graphql", "-f", `query=${MERGE_QUEUE_AUTHORS_QUERY}`];
      for (const [key, val] of Object.entries(vars)) {
        args.push("-F", `${key}=${val}`);
      }
      const out = execFileSync("gh", args, {
        encoding: "utf8",
        maxBuffer: 16 * 1024 * 1024,
      });
      return JSON.parse(out);
    },
  };
}

function readTrustedActors(standardsDir) {
  const actorsFile = path.join(
    standardsDir,
    "components",
    "trusted-actors",
    "trusted-actors.json",
  );
  if (!standardsDir || !existsSync(actorsFile)) {
    throw new Error(
      `trusted-actors.json could not be read at '${actorsFile}'; refusing fail-closed.`,
    );
  }
  let doc;
  try {
    doc = JSON.parse(readFileSync(actorsFile, "utf8"));
  } catch {
    throw new Error(
      `trusted-actors.json at '${actorsFile}' is not valid JSON; refusing fail-closed.`,
    );
  }
  const actors = Array.isArray(doc?.actors) ? doc.actors : [];
  const humans = actors.filter(
    (a) => isPlainObject(a) && a.kind === "human" && isPositiveInt(a.id),
  );
  if (humans.length === 0) {
    throw new Error(
      `trusted-actors.json at '${actorsFile}' lists no human actors; refusing fail-closed.`,
    );
  }
  const botIdByLogin = new Map();
  for (const actor of actors) {
    if (isPlainObject(actor) && typeof actor.login === "string" && isPositiveInt(actor.id)) {
      botIdByLogin.set(actor.login, actor.id);
    }
  }
  const releaseBotId = botIdByLogin.get(RELEASE_BOT_LOGIN);
  const standardsSyncBotId = botIdByLogin.get(STANDARDS_SYNC_BOT_LOGIN);
  const dependabotId = botIdByLogin.get(DEPENDABOT_LOGIN);
  if (!releaseBotId || !standardsSyncBotId || !dependabotId) {
    throw new Error(
      `trusted-actors.json at '${actorsFile}' is missing required bot ID(s); refusing fail-closed.`,
    );
  }
  return { actorsFile, releaseBotId, standardsSyncBotId, dependabotId };
}

function loadJsonStatus(filePath) {
  if (!filePath || !existsSync(filePath)) return { status: "missing" };
  try {
    return { status: "ok", value: JSON.parse(readFileSync(filePath, "utf8")) };
  } catch (error) {
    return {
      status: "error",
      error: error instanceof Error ? error.message : String(error),
    };
  }
}

function loadRepoDependabotConfig(baseDir) {
  const cfgPath = path.join(baseDir, "automation.json");
  const loaded = loadJsonStatus(cfgPath);
  if (loaded.status === "missing") {
    return { repoConfig: undefined, automationConfigError: "automation-config-missing" };
  }
  if (loaded.status === "error") {
    return { repoConfig: undefined, automationConfigError: loaded.error };
  }
  if (!isPlainObject(loaded.value)) {
    return { repoConfig: undefined, automationConfigError: "automation-config-not-object" };
  }
  const dep = loaded.value.dependabot;
  if (dep !== undefined && !isPlainObject(dep)) {
    return {
      repoConfig: undefined,
      automationConfigError: "automation-config-dependabot-invalid",
    };
  }
  return { repoConfig: dep ?? {}, automationConfigError: "" };
}

function readStandardsSyncExemptPaths(baseDir, log) {
  const loaded = loadJsonStatus(path.join(baseDir, STANDARDS_SYNC_EXEMPTIONS_FILE));
  const pattern = loaded.value?.exemptPathsPattern;
  try {
    if (typeof pattern !== "string" || pattern === "") throw new Error("no exemptPathsPattern");
    RegExp(pattern, "u");
    return `^(?:${pattern})$`;
  } catch (error) {
    const reason = loaded.status === "missing" ? "the file is missing" : (loaded.error ?? error.message);
    log(
      `::warning file=${STANDARDS_SYNC_EXEMPTIONS_FILE}::Every standards sync pull request needs the Review Pull Request verdict, because this file on the base branch cannot be read (${escapeAnnotation(reason)}). Fix: on the base branch, make it a JSON object whose exemptPathsPattern is a non-empty string that new RegExp(pattern, "u") accepts. Not a fix: widening the pattern, or deleting the file.`,
    );
    return "";
  }
}

function buildStaticExemptBots({ releaseBotId, standardsSyncBotId, webFlowId, standardsSyncExemptPaths }) {
  const bots = [
    {
      login: RELEASE_BOT_LOGIN,
      userId: releaseBotId,
      branchPrefix: "release/",
      allowedCommitterIds: [releaseBotId, webFlowId],
      requireVerifiedCommits: true,
      label: "melodic-release[bot] release PR",
      branchFileRules: {
        "release/dependabot-fragments": [
          {
            statuses: ["added"],
            filePatterns: ["^\\.changes/[^/]+/dependabot-[0-9]+-[0-9a-f]{8}\\.md$"],
          },
        ],
      },
      fileRules: [
        {
          statuses: ["modified"],
          filePatterns: [
            "^plugins/[^/]+/\\.claude-plugin/plugin\\.json$",
            "^(?:plugins|docs/contracts|docs/conventions)/[^/]+/CHANGELOG\\.md$",
            "^\\.claude-plugin/marketplace\\.json$",
          ],
        },
        {
          statuses: ["removed"],
          filePatterns: ["^\\.changes/[^/]+/[^/]+\\.md$"],
        },
      ],
    },
  ];
  if (standardsSyncExemptPaths) {
    bots.push({
      login: STANDARDS_SYNC_BOT_LOGIN,
      userId: standardsSyncBotId,
      branchExact: "chore/standards-sync",
      allowedCommitterIds: [standardsSyncBotId, webFlowId],
      requireVerifiedCommits: true,
      label: "melodic-standards-sync[bot] sync PR",
      fileRules: [{ filePatterns: [standardsSyncExemptPaths] }],
    });
  }
  return bots;
}

function validateDependabotEnvelope({
  pr,
  prNumber,
  repo,
  expectedHeadSha,
  expectedChangedFiles,
}) {
  if (!isPlainObject(pr)) {
    throw new Error(`could not read Dependabot PR #${prNumber} details; refusing fail-closed.`);
  }
  const headSha = expectedHeadSha || String(pr.head?.sha ?? "");
  const headRepo = String(pr.head?.repo?.full_name ?? "");
  const headRef = String(pr.head?.ref ?? "");
  if (headRepo !== repo) {
    throw new Error(
      `head repository '${headRepo}' does not match '${repo}' (fork PR); refusing fail-closed.`,
    );
  }
  if (!SHA40_RE.test(headSha)) {
    throw new Error(`head SHA '${headSha}' is not a 40-hex commit SHA; refusing fail-closed.`);
  }
  const changedFiles =
    expectedChangedFiles === undefined ? Number(pr.changed_files) : expectedChangedFiles;
  if (!isPositiveInt(changedFiles) || pr.changed_files !== changedFiles) {
    throw new Error(
      `#${prNumber} by dependabot[bot] has invalid changed_files count '${String(expectedChangedFiles ?? pr.changed_files)}'; refusing fail-closed.`,
    );
  }
  return { headSha, headRef, changedFiles };
}

function resolveDependabotTierRule({ decision, files, headRef, prNumber, log }) {
  if (decision.tier === "auto") {
    const filePatterns = files
      .map((f) => String(f?.filename ?? ""))
      .filter(Boolean)
      .map((name) => `^${escapeRegExp(name)}$`);
    if (!headRef || filePatterns.length !== files.length) {
      throw new Error(
        `#${prNumber} by dependabot[bot] had empty head ref or filename; refusing fail-closed.`,
      );
    }
    log(
      `#${prNumber} by dependabot[bot] verified auto-tier (${files.length} file(s) checked); AI review is not required.`,
    );
    return { headRef, filePatterns };
  }
  const reasons =
    Array.isArray(decision.reasons) && decision.reasons.length > 0
      ? decision.reasons.join(", ")
      : "policy";
  log(
    `#${prNumber} by dependabot[bot] classified review-tier (${reasons}); requiring Review Pull Request verdict.`,
  );
  return null;
}

function evaluateDependabotPr({
  gh,
  repo,
  prNumber,
  prDetail,
  expectedHeadSha,
  expectedChangedFiles,
  standardsDir,
  baseDir,
  classifyDependabotPolicy,
  log,
}) {
  const pr = prDetail ?? gh.rest(`repos/${repo}/pulls/${prNumber}`);
  const { headSha, headRef, changedFiles } = validateDependabotEnvelope({
    pr,
    prNumber,
    repo,
    expectedHeadSha,
    expectedChangedFiles,
  });
  const files = flattenPages(
    gh.rest(`repos/${repo}/pulls/${prNumber}/files?per_page=100`, { paginate: true }),
  );
  if (files.length !== changedFiles) {
    throw new Error(
      `#${prNumber} by dependabot[bot] returned ${files.length} file(s) vs changed_files=${changedFiles} (truncated); refusing fail-closed.`,
    );
  }

  const policyFile = path.join(standardsDir, "components", "dependabot-policy", "policy.json");
  const loadedPolicy = loadJsonStatus(policyFile);
  if (loadedPolicy.status === "missing") {
    log(
      `#${prNumber} by dependabot[bot] has no local policy checkout; requiring Review Pull Request verdict.`,
    );
    return null;
  }

  const commits = flattenPages(
    gh.rest(`repos/${repo}/pulls/${prNumber}/commits?per_page=100`, { paginate: true }),
  );
  const { repoConfig, automationConfigError } = loadRepoDependabotConfig(baseDir);
  const decision = classifyDependabotPolicy({
    repository: repo,
    pr: {
      authorLogin: String(pr.user?.login ?? ""),
      authorId: pr.user?.id ?? null,
      title: String(pr.title ?? ""),
      body: String(pr.body ?? ""),
      headSha,
      headRef,
    },
    commits,
    commitsTruncated: commits.length !== pr.commits,
    files,
    filesTruncated: false,
    policy: loadedPolicy.status === "ok" ? loadedPolicy.value : undefined,
    policyError: loadedPolicy.status === "error" ? loadedPolicy.error : "",
    repoConfig,
    automationConfigError,
  });
  return resolveDependabotTierRule({ decision, files, headRef, prNumber, log });
}

function isGraphqlDependabot(author) {
  return (
    author?.__typename === "Bot" && author?.login === DEPENDABOT_GRAPHQL_LOGIN
  );
}

function readQueueEntries(queuePayload) {
  if (!isPlainObject(queuePayload) || (queuePayload.errors?.length ?? 0) > 0) {
    throw new Error("merge queue GraphQL response returned errors; refusing fail-closed.");
  }
  const entries = queuePayload.data?.repository?.mergeQueue?.entries;
  if (
    !isPlainObject(entries) ||
    !Array.isArray(entries.nodes) ||
    !Number.isInteger(entries.totalCount) ||
    entries.totalCount < 0 ||
    entries.totalCount !== entries.nodes.length
  ) {
    throw new Error("merge queue entries unreadable or truncated; refusing fail-closed.");
  }
  const valid = entries.nodes.every(
    (n) =>
      isPlainObject(n) &&
      isPositiveInt(n.position) &&
      isPlainObject(n.pullRequest) &&
      isPositiveInt(n.pullRequest.number),
  );
  if (!valid) {
    throw new Error("merge queue entries malformed; refusing fail-closed.");
  }
  return entries.nodes;
}

function selectQueueDependabotPrs(entries, ownPr) {
  const ownMatches = entries.filter((n) => n.pullRequest.number === ownPr);
  if (ownMatches.length !== 1) {
    throw new Error(
      `merge queue does not uniquely contain #${ownPr}; refusing fail-closed.`,
    );
  }
  const ownPos = ownMatches[0].position;
  return entries
    .filter(
      (n) => n.position <= ownPos && isGraphqlDependabot(n.pullRequest.author),
    )
    .sort((a, b) => a.position - b.position || a.pullRequest.number - b.pullRequest.number)
    .map((n) => n.pullRequest.number);
}

async function loadDependabotPolicyModule(baseDir, dependabotId) {
  const policyModPath = path.join(
    baseDir,
    ".github",
    "scripts",
    "pr-pipeline",
    "dependabot-policy.mjs",
  );
  if (!existsSync(policyModPath)) {
    throw new Error(
      `dependabot-policy.mjs not found at '${policyModPath}'; refusing fail-closed.`,
    );
  }
  const policyMod = await import(pathToFileURL(policyModPath).href);
  if (
    typeof policyMod.classifyDependabotPolicy !== "function" ||
    !isPositiveInt(policyMod.WEB_FLOW_ID) ||
    policyMod.DEPENDABOT_ID !== dependabotId
  ) {
    throw new Error(
      "dependabot-policy.mjs exports or Dependabot ID disagree with trusted-actors.json; refusing fail-closed.",
    );
  }
  return policyMod;
}

function validatePullRequestInputs(env, repo, baseRef) {
  const prRaw = String(env.PR_NUMBER ?? "");
  const headSha = String(env.PR_HEAD_SHA ?? "");
  const headRepo = String(env.PR_HEAD_REPO ?? "");
  const prAuthor = String(env.PR_AUTHOR ?? "");
  const changedFilesRaw = String(env.PR_CHANGED_FILES ?? "");

  if (!POSITIVE_INT_RE.test(prRaw)) {
    throw new Error(`pull request number '${prRaw}' is not numeric; refusing fail-closed.`);
  }
  if (headRepo !== repo) {
    throw new Error(
      `head repository '${headRepo}' does not match '${repo}' (fork PR); refusing merge without trusted Review Pull Request verdict.`,
    );
  }
  if (!SHA40_RE.test(headSha)) {
    throw new Error(`head SHA '${headSha}' is not a 40-hex commit SHA; refusing fail-closed.`);
  }
  if (!baseRef) {
    throw new Error(`EVENT_BASE_REF is empty for #${prRaw}; refusing fail-closed.`);
  }
  return { prNumber: Number(prRaw), headSha, headRepo, prAuthor, changedFilesRaw };
}

function resolvePullRequestContext({ env, repo, standardsDir, baseDir, policyMod, gh, log }) {
  const baseRef = normalizeBranch(env.EVENT_BASE_REF);
  const { prNumber, headSha, headRepo, prAuthor, changedFilesRaw } =
    validatePullRequestInputs(env, repo, baseRef);

  const livePr = gh.rest(`repos/${repo}/pulls/${prNumber}`);
  const liveBase = normalizeBranch(livePr?.base?.ref);
  if (!liveBase) {
    throw new Error(
      `${headSha}: could not read #${prNumber}'s live base branch; refusing fail-closed. Re-run CI Status.`,
    );
  }
  if (liveBase !== baseRef) {
    throw new Error(
      `${headSha}: this CI Status run is for base branch '${baseRef}', and #${prNumber}'s base branch is now '${liveBase}'; refusing merge. Re-run the newest CI Status run of #${prNumber}.`,
    );
  }

  const dependabotBranchFileRules = {};
  if (prAuthor === DEPENDABOT_LOGIN) {
    if (!POSITIVE_INT_RE.test(changedFilesRaw)) {
      throw new Error(
        `#${prNumber} by dependabot[bot] has invalid changed_files count '${changedFilesRaw}'; refusing fail-closed.`,
      );
    }
    const auto = evaluateDependabotPr({
      gh,
      repo,
      prNumber,
      prDetail: livePr,
      expectedHeadSha: headSha,
      expectedChangedFiles: Number(changedFilesRaw),
      standardsDir,
      baseDir,
      classifyDependabotPolicy: policyMod.classifyDependabotPolicy,
      log,
    });
    if (auto) {
      dependabotBranchFileRules[auto.headRef] = [{ filePatterns: auto.filePatterns }];
    }
  }

  const extraOptions = { "head-repo": headRepo };
  if (prAuthor) extraOptions["pr-author"] = prAuthor;
  if (NON_NEGATIVE_INT_RE.test(changedFilesRaw)) {
    extraOptions["changed-files"] = Number(changedFilesRaw);
  }
  return { baseRef, extraOptions, dependabotBranchFileRules };
}

function resolveMergeGroupContext({ env, repo, standardsDir, baseDir, policyMod, gh, log }) {
  const githubRef = String(env.GITHUB_REF ?? "");
  const mergeGroup = parseMergeGroupRef(githubRef);
  if (!mergeGroup) {
    throw new Error(
      `cannot read a pull request number from the merge-group ref '${githubRef}'; refusing fail-closed.`,
    );
  }
  const { queueBranch, prNumber: ownPr } = mergeGroup;
  const eventBase = normalizeBranch(env.EVENT_BASE_REF);
  if (eventBase && eventBase !== queueBranch) {
    throw new Error(
      `merge-group base '${eventBase}' disagrees with queue branch '${queueBranch}'; refusing fail-closed.`,
    );
  }
  const [owner, name] = repo.split("/");
  const entries = readQueueEntries(gh.queryMergeQueue({ o: owner, r: name, b: queueBranch }));
  if (!entries.some((n) => n.pullRequest.number === ownPr)) {
    const exit = provenMergeGroupExit({
      repo,
      prNumber: ownPr,
      log,
      queryPullRequestState: gh.queryPullRequestState,
    });
    if (exit) return { mergeGroupExit: exit };
  }
  const dependabotPrs = selectQueueDependabotPrs(entries, ownPr);
  const dependabotBranchFileRules = {};
  for (const prNumber of dependabotPrs) {
    const auto = evaluateDependabotPr({
      gh,
      repo,
      prNumber,
      standardsDir,
      baseDir,
      classifyDependabotPolicy: policyMod.classifyDependabotPolicy,
      log,
    });
    if (!auto) continue;
    if (Object.hasOwn(dependabotBranchFileRules, auto.headRef)) {
      throw new Error(
        `duplicate dependabot head branch '${auto.headRef}' in merge queue; refusing fail-closed.`,
      );
    }
    dependabotBranchFileRules[auto.headRef] = [{ filePatterns: auto.filePatterns }];
  }
  return { baseRef: queueBranch, extraOptions: {}, dependabotBranchFileRules };
}

export async function resolveReviewVerdictOptions(env = process.env, deps = {}) {
  const gh = deps.gh ?? createDefaultGh();
  const log = deps.log ?? ((line) => process.stdout.write(`${line}\n`));
  const repo = String(env.GITHUB_REPOSITORY ?? "");
  const eventName = String(env.EVENT_NAME ?? "");
  const baseDir = String(env.BASE_DIR ?? "");
  const standardsDir = String(env.STANDARDS_DIR ?? "");

  if (!REPO_RE.test(repo)) {
    throw new Error(`invalid GITHUB_REPOSITORY '${repo}'; refusing fail-closed.`);
  }
  if (!baseDir) {
    throw new Error("BASE_DIR is required; refusing fail-closed.");
  }
  if (eventName !== "pull_request" && eventName !== "merge_group") {
    throw new Error(`unsupported event '${eventName}'; refusing fail-closed.`);
  }

  const { actorsFile, releaseBotId, standardsSyncBotId, dependabotId } =
    readTrustedActors(standardsDir);
  const policyMod = await loadDependabotPolicyModule(baseDir, dependabotId);
  const exemptBots = buildStaticExemptBots({
    releaseBotId,
    standardsSyncBotId,
    webFlowId: policyMod.WEB_FLOW_ID,
    standardsSyncExemptPaths: readStandardsSyncExemptPaths(baseDir, log),
  });

  const ctxArgs = { env, repo, standardsDir, baseDir, policyMod, gh, log };
  const { mergeGroupExit = "", baseRef, extraOptions, dependabotBranchFileRules } =
    eventName === "pull_request"
      ? resolvePullRequestContext(ctxArgs)
      : resolveMergeGroupContext(ctxArgs);
  if (mergeGroupExit) return { mergeGroupExit, options: null, optionsJson: "" };

  if (Object.keys(dependabotBranchFileRules).length > 0) {
    exemptBots.push({
      login: DEPENDABOT_LOGIN,
      userId: dependabotId,
      branchPrefix: "dependabot",
      allowedCommitterIds: [policyMod.WEB_FLOW_ID],
      requireVerifiedCommits: true,
      label: "Dependabot auto-tier",
      fileRules: [],
      branchFileRules: dependabotBranchFileRules,
    });
  }

  const options = {
    repository: repo,
    "github-ref": String(env.GITHUB_REF ?? ""),
    "base-ref": baseRef,
    "referenced-review-workflow": REFERENCED_REVIEW_WORKFLOW,
    "referenced-verify-workflow": REFERENCED_VERIFY_WORKFLOW,
    "trusted-actors-file": actorsFile,
    "exempt-bots": exemptBots,
    "allow-carried-forward": true,
    "poll-attempts": 3,
    "poll-interval-seconds": 5,
    "wait-budget-seconds": 240,
    ...extraOptions,
  };

  return { mergeGroupExit, options, optionsJson: JSON.stringify(options) };
}

export function writeGithubOutputs(outputFile, values) {
  if (!outputFile) return;
  const lines = Object.entries(values).map(([key, value]) => {
    const text = String(value);
    if (text.includes("\n") || text.includes("\r")) {
      throw new Error(`refusing multiline GITHUB_OUTPUT value for ${key}`);
    }
    return `${key}=${text}`;
  });
  appendFileSync(outputFile, `${lines.join("\n")}\n`, "utf8");
}

async function main() {
  try {
    const resolved = await resolveReviewVerdictOptions(process.env);
    writeGithubOutputs(process.env.GITHUB_OUTPUT, {
      "merge-group-exit": resolved.mergeGroupExit,
      "options-json": resolved.optionsJson,
    });
  } catch (error) {
    const msg = error instanceof Error ? error.message : String(error);
    process.stdout.write(`::error::${escapeAnnotation(msg)}\n`);
    process.exitCode = 1;
  }
}

if (
  process.argv[1] &&
  import.meta.url === pathToFileURL(path.resolve(process.argv[1])).href
) {
  await main();
}
