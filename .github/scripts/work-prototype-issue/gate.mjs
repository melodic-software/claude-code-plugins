import { appendFileSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import process from "node:process";
import { fileURLToPath } from "node:url";

import { selectTrustedIssueComments } from "../../actions/select-trusted-text/select-trusted-text.mjs";
import { createGitHub, paginate } from "../lib/github-client.mjs";
import { loadTrustedList } from "../lib/trusted-actors.mjs";
import { OUTSIDE_ACTOR_LABEL, UNTRUSTED_LABELS } from "../pr-merge/merge-holds.mjs";
import { branchFor, dossierPrefix, folderOf, LANE, MAX_TOTAL_BYTES, STATE } from "./lane.mjs";

const NUMBER = /^[1-9][0-9]{0,14}$/;
const PROMPT_TEMPLATE = fileURLToPath(new URL("./prompt.md", import.meta.url));
const MODEL_TOOLS = fileURLToPath(new URL("./model-tools.json", import.meta.url));

const REASONS = {
  "lane-off": `the lane is off (lanes.${LANE}.enabled in docs/conventions/pr-pipeline.yaml)`,
  "unmapped-state": `models.issue-status maps no option to \`${STATE}\``,
  "untrusted-sender": "the field change's sender is neither a listed human nor the lanes App",
  "untrusted-rerunner": "a rerun was started by someone who is not a listed human",
  "not-open": "the item is not an open issue",
  "untrusted-label": `the issue carries an untrusted-provenance hold (${[...UNTRUSTED_LABELS, OUTSIDE_ACTOR_LABEL].join(", ")}), which a person lifts`,
  "untrusted-author": "the issue's author is neither a listed human nor the lanes App, so its body never reaches the model",
  "other-option": `the field change set an option other than \`${STATE}\``,
  "other-state": `the issue's counted Work status is not \`${STATE}\``,
  start: "a listed human or intake set the Work status, so the run builds or updates the prototype",
};
export const explain = (reason) => REASONS[reason];

const appIdOf = (env) => (NUMBER.test(env.LANES_APP_ID ?? "") ? Number(env.LANES_APP_ID) : null);
const HOLDS = new Set([...UNTRUSTED_LABELS, OUTSIDE_ACTOR_LABEL]);

export function issueStop(issue, humans, app) {
  if ((issue?.labels ?? []).some((label) => HOLDS.has(typeof label === "string" ? label : label?.name))) return "untrusted-label";
  const author = issue?.user?.id;
  return humans.has(author) || (app !== null && author === app) ? null : "untrusted-author";
}

export function triggerStop(env, { humans, logins }) {
  const sender = Number(env.SENDER_ID);
  const app = appIdOf(env);
  const senderOk = humans.has(sender) || (app !== null && sender === app);
  if (!NUMBER.test(env.SENDER_ID ?? "") || !senderOk) return "untrusted-sender";
  if (env.RUN_ATTEMPT !== "1") {
    const rerunner = logins.get(String(env.TRIGGERING_ACTOR ?? "").toLowerCase());
    if (rerunner === undefined || !humans.has(rerunner)) return "untrusted-rerunner";
  }
  return null;
}

async function prototypeFiles(github, repository, tip, folder) {
  const commit = await github("GET", `/repos/${repository}/git/commits/${tip}`);
  const tree = await github("GET", `/repos/${repository}/git/trees/${commit.tree.sha}?recursive=1`);
  if (tree?.truncated) throw new Error("the dossier branch's tree is too large to read in one call");
  const blobs = (tree?.tree ?? []).filter((entry) => entry.type === "blob" && entry.path.startsWith(`${folder}/`));
  const files = [];
  let total = 0;
  for (const blob of blobs) {
    if (total + (blob.size ?? 0) > MAX_TOTAL_BYTES) {
      throw new Error(`the existing prototype under ${folder} is over ${MAX_TOTAL_BYTES} bytes`);
    }
    total += blob.size ?? 0;
    const read = await github("GET", `/repos/${repository}/git/blobs/${blob.sha}`);
    files.push({ path: blob.path.slice(folder.length + 1), content: Buffer.from(read.content, "base64").toString("utf8") });
  }
  return files;
}

export async function gate({ env, github, config, readStatus, selectComments = selectTrustedIssueComments }) {
  const stop = (reason, extra = {}) => ({ run: false, reason, ...extra });
  if (config.lanes?.[LANE]?.enabled === false) return stop("lane-off");
  const statusConfig = config.models?.["issue-status"];
  if (!Object.values(statusConfig?.options ?? {}).includes(STATE)) return stop("unmapped-state");
  const list = loadTrustedList(env.TRUSTED_ACTORS_PATH);
  const untrusted = triggerStop(env, list);
  if (untrusted) return stop(untrusted);
  if (statusConfig.options[String(env.OPTION_ID ?? "")] !== STATE) return stop("other-option");
  if (!NUMBER.test(env.ISSUE_NUMBER ?? "")) throw new Error(`ISSUE_NUMBER must be a positive number, not '${env.ISSUE_NUMBER}'`);
  const number = Number(env.ISSUE_NUMBER);
  const repository = env.REPOSITORY;
  const issue = await github("GET", `/repos/${repository}/issues/${number}`);
  if (issue?.pull_request || issue?.state !== "open") return stop("not-open");
  const held = issueStop(issue, list.humans, appIdOf(env));
  if (held) return stop(held);
  const { state } = await readStatus(number);
  if (state !== STATE) return stop("other-state", { state });
  const prefix = dossierPrefix(env.BASE_DIR);
  const refs = await paginate(github, `/repos/${repository}/git/matching-refs/heads/${prefix}${number}-`);
  const { branch, created } = branchFor(
    prefix,
    number,
    issue.title,
    refs.map((ref) => String(ref.ref).replace(/^refs\/heads\//, "")),
  );
  const folder = folderOf(prefix, branch);
  const tip = refs.find((ref) => ref.ref === `refs/heads/${branch}`)?.object?.sha;
  const files = created ? [] : await prototypeFiles(github, repository, tip, folder);
  const { kept } = await selectComments({ github, repository, issueNumber: number, ids: list.humans });
  const context = {
    number,
    title: issue.title,
    body: issue.body ?? "",
    comments: kept.map(({ comment }) => ({ author: comment.user?.login, created_at: comment.created_at, body: comment.body ?? "" })),
    round: files.length > 0 ? "update" : "create",
    branch,
    folder,
    files,
  };
  return { run: true, reason: "start", branch, folder, created, round: context.round, context };
}

export function promptText(context) {
  return readFileSync(PROMPT_TEMPLATE, "utf8").replaceAll("ROUND", context.round).replaceAll("ISSUE_NUMBER", String(context.number));
}

export function modelTools(workspace) {
  if (!/^\/[^\s*()]+$/.test(workspace ?? "")) throw new Error(`the workspace ${JSON.stringify(workspace)} is no absolute path without spaces, stars or parentheses`);
  const { allowed, disallowed } = JSON.parse(readFileSync(MODEL_TOOLS, "utf8"));
  const fill = (rules) => rules.map((rule) => rule.replaceAll("WORKSPACE", workspace));
  return { allowed: fill(allowed), disallowed: fill(disallowed) };
}

const ECOSYSTEM_FILES = new Set(["package.json", "pyproject.toml", "Cargo.toml", "go.mod"]);
const ECOSYSTEM_INJECTION = /!`[^`]*detect-ecosystems\.sh[^`]*`/g;
const INJECTION = /!`/;

export function ecosystemsOf(root) {
  const found = readdirSync(root).filter((name) => ECOSYSTEM_FILES.has(name) || /\.(slnx|sln)$/.test(name)).sort();
  return found.length > 0 ? found.join(", ") : "none detected";
}

export function precomputeSkills(stage, root) {
  const ecosystems = ecosystemsOf(root);
  const left = [];
  for (const file of readdirSync(join(stage, "plugins"), { recursive: true })) {
    if (!/(^|\/)SKILL\.md$/.test(file)) continue;
    const path = join(stage, "plugins", file);
    const text = readFileSync(path, "utf8").replaceAll(ECOSYSTEM_INJECTION, () => ecosystems);
    writeFileSync(path, text);
    if (INJECTION.test(text)) left.push(file);
  }
  return left;
}

const multiline = (name, lines) => `${name}<<TOOLS_EOF\n${lines.join("\n")}\nTOOLS_EOF\n`;

async function main(argv, env) {
  const [command] = argv;
  if (command === "prompt") {
    const left = precomputeSkills(env.STAGE, env.BASE_DIR);
    if (left.length > 0) {
      for (const file of left) console.log(`::error::plugins/${file} runs a command when it loads, which the no-Bash build cannot`);
      return 1;
    }
    const context = JSON.parse(readFileSync(env.CONTEXT_FILE, "utf8"));
    writeFileSync(env.PROMPT_FILE, promptText(context));
    const { allowed, disallowed } = modelTools(env.GITHUB_WORKSPACE);
    appendFileSync(env.GITHUB_OUTPUT, multiline("allowed-tools", allowed) + multiline("disallowed-tools", disallowed));
    return 0;
  }
  if (command !== "gate") {
    console.error("usage: gate.mjs gate | prompt");
    return 2;
  }
  const { configFromBase } = await import("../../actions/resolve-config/resolve-config.mjs");
  const { fieldStatusSetter, loadTrustedActors } = await import("../../actions/resolve-config/read-status.mjs");
  const config = configFromBase({ BASE_PATH: env.BASE_DIR, STANDARDS_DIR: env.STANDARDS_DIR });
  const github = createGitHub({ token: env.GITHUB_TOKEN, apiUrl: env.GITHUB_API_URL });
  const readStatus = (number) =>
    fieldStatusSetter({ github, repository: env.REPOSITORY, number, config: config.models["issue-status"], trustedActors: loadTrustedActors(env) });
  const result = await gate({ env, github, config, readStatus });
  if (result.run) {
    mkdirSync(dirname(env.CONTEXT_FILE), { recursive: true });
    writeFileSync(env.CONTEXT_FILE, `${JSON.stringify(result.context)}\n`);
  }
  const line = `${result.run ? "run" : "stop"} ${result.reason}: ${explain(result.reason)}${result.branch ? ` (${result.round} on ${result.branch})` : ""}`;
  console.log(`::notice::${line}`);
  if (env.GITHUB_STEP_SUMMARY) appendFileSync(env.GITHUB_STEP_SUMMARY, `### ${LANE} / gate\n\n${line}\n`);
  if (env.GITHUB_OUTPUT) {
    appendFileSync(env.GITHUB_OUTPUT, `run=${result.run}\nreason=${result.reason}\nbranch=${result.branch ?? ""}\nfolder=${result.folder ?? ""}\nround=${result.round ?? ""}\n`);
  }
  return 0;
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2), process.env).then(
    (code) => {
      process.exitCode = code;
    },
    (error) => {
      console.log(`::error::${LANE} gate: ${String(error.message).split("\n")[0]}`);
      process.exitCode = 1;
    },
  );
}
