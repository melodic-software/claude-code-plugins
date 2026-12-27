import process from "node:process";
import { pathToFileURL } from "node:url";

import { setOutputs } from "../../scripts/lib/step-runtime.mjs";
import { readFilerRecords } from "./github-records.ts";
import { createIssue, setIssueFields } from "./issue-publisher.ts";
import { buildFilerLogins, collectListedRevertCommits } from "./record-matcher.ts";
import { recordMarker } from "./record-renderer.ts";
import { runDemotionFiler } from "./run-demotion-filer.ts";
import { BOT_LOGIN_PATTERN, SHA40_PATTERN } from "./run-gate.ts";

export { BOT_LOGIN_PATTERN };

export function validateRevertHandoff(env: NodeJS.ProcessEnv): number {
  const runSha = env.RUN_SHA ?? "";
  const revertTitle = env.REVERT_TITLE ?? "";
  const revertBody = env.REVERT_BODY ?? "";
  const revertCommits = (env.REVERT_COMMITS ?? "").trim().split(/\s+/u).filter(Boolean);

  if (!SHA40_PATTERN.test(runSha)) {
    process.stdout.write(`::error::head SHA '${runSha}' is not a full commit SHA\n`);
    return 1;
  }
  for (const commit of revertCommits) {
    if (!SHA40_PATTERN.test(commit)) {
      process.stdout.write(`::error::revert commit '${commit}' is not a full commit SHA\n`);
      return 1;
    }
  }
  const shortSha = runSha.slice(0, 12);
  const titleRe = new RegExp(
    `^Re-land or confirm the revert( of #[1-9][0-9]*(, #[1-9][0-9]*)*)? at ${shortSha}$`,
    "u",
  );
  const firstBodyLine = revertBody.split("\n")[0] ?? "";
  const expectedMarker = recordMarker("babysit-merge-demotion", runSha, "revert");
  if (
    revertCommits.length === 0 ||
    !titleRe.test(revertTitle) ||
    firstBodyLine !== expectedMarker
  ) {
    process.stdout.write(
      `::error::the file-demotion-issue job handed over no well-formed revert record for ${shortSha}\n`,
    );
    return 1;
  }
  return 0;
}

export function checkExistingRevertRecords(env: NodeJS.ProcessEnv): number {
  const runSha = env.RUN_SHA ?? "";
  const repo = env.GITHUB_REPOSITORY ?? "";
  const revertFiler = env.REVERT_FILER ?? "";
  const commits = (env.REVERT_COMMITS ?? "").trim().split(/\s+/u).filter(Boolean);

  const { filers } = buildFilerLogins(revertFiler);
  const allRecords = [];
  for (const filer of filers) {
    const res = readFilerRecords(repo, filer, env);
    if (!res.ok) {
      process.stdout.write(
        `::warning::could not read ${filer}'s records: filing without that re-check\n`,
      );
      continue;
    }
    allRecords.push(...res.records);
  }

  const listed = collectListedRevertCommits(allRecords);
  const hasFresh = commits.some((c) => !listed.has(c));
  if (!hasFresh) {
    process.stdout.write(
      `every revert commit at ${runSha.slice(0, 12)} is already listed on a revert record: nothing to file\n`,
    );
    setOutputs({ "already-listed": "true" }, env.GITHUB_OUTPUT);
  }
  return 0;
}

export function fileRevertDemotionIssue(env: NodeJS.ProcessEnv): number {
  const runSha = env.RUN_SHA ?? "";
  const repo = env.GITHUB_REPOSITORY ?? "";
  const revertTitle = env.REVERT_TITLE ?? "";
  const revertBody = env.REVERT_BODY ?? "";

  const created = createIssue({
    repo,
    type: "Bug",
    labels: ["recurring"],
    title: revertTitle,
    body: revertBody,
    env,
  });

  if (!created.ok) {
    process.stdout.write("::error::the revert demotion issue was not filed\n");
    return 1;
  }
  if (created.returnedType !== "Bug") {
    process.stdout.write(
      `::warning::revert record #${created.number} came back without Issue Type Bug\n`,
    );
  }

  const fieldsOk = setIssueFields({
    repo,
    issueNumber: created.number,
    fields: { workStatus: "needs-triage", priority: "critical" },
    env,
  });
  if (!fieldsOk) {
    process.stdout.write(
      `::error::revert record #${created.number} was filed without Work status needs-triage\n`,
    );
    return 1;
  }

  process.stdout.write(`filed the revert demotion issue for ${runSha.slice(0, 12)}\n`);
  return 0;
}

if (process.argv[1] && import.meta.url === pathToFileURL(process.argv[1]).href) {
  const cmd = process.argv[2] ?? "";
  if (cmd === "validate") {
    process.exitCode = validateRevertHandoff(process.env);
  } else if (cmd === "check") {
    process.exitCode = checkExistingRevertRecords(process.env);
  } else if (cmd === "file") {
    process.exitCode = fileRevertDemotionIssue(process.env);
  } else if (cmd === "demotion") {
    runDemotionFiler(process.env)
      .then((code) => {
        process.exitCode = code;
      })
      .catch((error) => {
        process.stderr.write(`${error instanceof Error ? error.message : String(error)}\n`);
        process.exitCode = 1;
      });
  } else {
    throw new Error(`Unknown run-revert-filer subcommand '${cmd}'`);
  }
}
