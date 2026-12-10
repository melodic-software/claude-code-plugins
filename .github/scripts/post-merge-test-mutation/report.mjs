import { appendFileSync, readFileSync, writeFileSync } from "node:fs";
import process from "node:process";
import { pathToFileURL } from "node:url";

import { commitPulls, createGitHub, graphQLReader, paginate } from "../lib/github-client.mjs";
import { violations as validateSchema } from "./schema-check.mjs";

export const MARKER = "<!-- post-merge-test-mutation -->";
export const SCHEMA = JSON.parse(readFileSync(new URL("./result.schema.json", import.meta.url), "utf8"));
const SHA = /^[0-9a-f]{40}$/;
const STATES = SCHEMA.properties.mutants.items.properties.state.enum;

export const violations = (value, schema = SCHEMA, at = "$") => validateSchema(value, schema, at);

export function parseResult(text) {
  let value;
  try {
    value = JSON.parse(text ?? "");
  } catch {
    return { error: "the audit returned no JSON result" };
  }
  const bad = violations(value);
  if (!bad.length) {
    value.mutants.forEach((m, index) => {
      if (m.path.split("/").some((part) => part === "." || part === "..")) bad.push(`$.mutants[${index}].path: has a . or .. segment`);
    });
  }
  return bad.length ? { error: `the audit's result does not match result.schema.json: ${bad.slice(0, 5).join("; ")}` } : { result: value };
}

export function scores(mutants) {
  const count = Object.fromEntries(STATES.map((state) => [state, mutants.filter((m) => m.state === state).length]));
  const detected = count.killed + count.timeout;
  const covered = detected + count.survived;
  const valid = covered + count["no-coverage"];
  const percent = (part, whole) => (whole ? `${Math.round((part / whole) * 100)}%` : "n/a");
  return { count, coveredScore: percent(detected, covered), mutationScore: percent(detected, valid) };
}

export async function mergedPulls({ github, repository, sha }) {
  try {
    const pulls = await commitPulls({
      repository,
      sha,
      readRest: () => github("GET", `/repos/${repository}/commits/${sha}/pulls?per_page=100`),
      readGraphQL: graphQLReader(github),
    });
    return pulls.filter((pull) => pull?.base?.ref === "main" && pull.state === "closed" && Boolean(pull.merged_at) && Number.isSafeInteger(pull.number)).map((pull) => pull.number);
  } catch {
    return null;
  }
}

export async function rangePulls({ github, repository, before, after }) {
  let commits;
  try {
    const compare = await github("GET", `/repos/${repository}/compare/${before}...${after}`);
    commits = (compare?.commits ?? []).map((c) => c?.sha).filter((sha) => SHA.test(sha ?? ""));
    if (!commits.length || commits.length !== compare.total_commits) return null;
  } catch {
    return null;
  }
  const numbers = new Set();
  for (const sha of commits) {
    const pulls = await mergedPulls({ github, repository, sha });
    if (pulls === null) return null;
    pulls.forEach((n) => numbers.add(n));
  }
  return [...numbers].sort((a, b) => a - b);
}

async function pullFiles({ github, repository, pull }) {
  try {
    const files = await paginate(github, `/repos/${repository}/pulls/${pull}/files`, 10);
    return new Set(files.map((file) => file?.filename).filter((name) => typeof name === "string" && name.length > 0));
  } catch {
    return null;
  }
}

async function scopedPullComments({ github, repository, pulls, parsed, context, runId }) {
  const matched = [];
  for (const pull of pulls) {
    const files = await pullFiles({ github, repository, pull });
    if (files === null) {
      console.log(`::notice::no pull request comment for #${pull}: could not read changed files`);
      continue;
    }
    const scopedMutants = parsed.result.mutants.filter((m) => files.has(m.path));
    const { count } = scores(scopedMutants);
    if (count.survived + count["no-coverage"] === 0) continue;
    matched.push({
      pull,
      body: commentBody({
        ...parsed,
        result: { ...parsed.result, mutants: scopedMutants },
        ...context,
        pulls: [pull],
        runId,
      }),
    });
  }
  return matched;
}

const fenced = (text) => {
  const fence = "`".repeat(Math.max(3, ...[...text.matchAll(/`+/g)].map((m) => m[0].length + 1)));
  return `${fence}text\n${text}\n${fence}`;
};

export function render({ result, error, stop, before, after, mode, pulls, repository }) {
  const short = (sha) => (SHA.test(sha ?? "") ? sha.slice(0, 12) : "unknown");
  const range =
    mode === "range"
      ? `${short(before)}..${short(after)}`
      : mode === "commit"
        ? `${short(after)} only (the push had no usable previous head)`
        : `${short(before)}..${short(after)} pushed; the audit chose no diff mode`;
  const merged =
    pulls === null
      ? "unknown (the lookup failed)"
      : pulls.length
        ? pulls.map((n) => `[#${n}](https://github.com/${repository}/pull/${n})`).join(", ")
        : "none (a direct push)";
  const lines = ["## Post-merge mutation testing", "", `- Range: ${range}`, `- Merged pull request: ${merged}`];
  if (stop) return [...lines, `- Outcome: stopped on class ${stop}, a usage or capacity limit; the next push runs again.`, ""].join("\n");
  if (error) return [...lines, `- Outcome: no result. ${error}`, ""].join("\n");
  const { count, coveredScore, mutationScore } = scores(result.mutants);
  lines.push(`- Outcome: ${result.outcome}`);
  if (result.detail) lines.push("", fenced(result.detail));
  if (!result.mutants.length) return [...lines, ""].join("\n");
  lines.push(
    "",
    `Killed ${count.killed}, survived ${count.survived}, timeout ${count.timeout}, no coverage ${count["no-coverage"]}, invalid ${count.invalid}, not run ${count["not-run"]}.`,
    `Covered-code score ${coveredScore}; mutation score ${mutationScore}.`,
    "",
    "| File | Killed | Survived | Timeout | No coverage | Invalid | Not run |",
    "|---|---|---|---|---|---|---|",
  );
  const files = [...new Set(result.mutants.map((m) => m.path))].sort();
  for (const file of files) {
    const { count: c } = scores(result.mutants.filter((m) => m.path === file));
    lines.push(`| \`${file}\` | ${c.killed} | ${c.survived} | ${c.timeout} | ${c["no-coverage"]} | ${c.invalid} | ${c["not-run"]} |`);
  }
  const survivors = result.mutants.filter((m) => m.state === "survived");
  if (survivors.length) {
    lines.push("", "### Surviving mutants", "", "| Location | Operator | Disposition | Cause |", "|---|---|---|---|");
    for (const m of survivors) lines.push(`| \`${m.path}:${m.line}\` | ${m.operator} | ${m.disposition} | ${m.cause} |`);
  }
  return [...lines, ""].join("\n");
}

export function commentBody({ result, error, stop, before, after, mode, pulls, repository, runId }) {
  const report = render({
    result: result && { ...result, detail: "" },
    stop,
    error: error && "The run's summary says why.",
    before,
    after,
    mode,
    pulls,
    repository,
  });
  const run = /^[1-9][0-9]*$/.test(runId ?? "") ? `[The run's summary](https://github.com/${repository}/actions/runs/${runId}) has the full report.` : "The run's summary has the full report.";
  return `${MARKER}\n${report}\n${run}\n`;
}

const STOPS = new Set(["rate-limit", "overloaded"]);

function outcomeOf(env) {
  if (env.RESTORED === "false") return { error: "the checkout differs from the pushed head after the audit, so no result is reported" };
  if (STOPS.has(env.STOP_CLASS)) return { stop: env.STOP_CLASS };
  if (env.AUDIT_RESULT !== "success") return { error: `the audit job ended ${env.AUDIT_RESULT || "without a result"}` };
  return parseResult(env.STRUCTURED_OUTPUT);
}

export async function main(env = process.env, { github } = {}) {
  const parsed = outcomeOf(env);
  const client = github ?? createGitHub({ token: env.GITHUB_TOKEN });
  const pulls = !SHA.test(env.AFTER ?? "")
    ? null
    : env.RANGE_MODE === "range" && SHA.test(env.BEFORE ?? "")
      ? await rangePulls({ github: client, repository: env.REPOSITORY, before: env.BEFORE, after: env.AFTER })
      : await mergedPulls({ github: client, repository: env.REPOSITORY, sha: env.AFTER });
  const context = { before: env.BEFORE, after: env.AFTER, mode: env.RANGE_MODE, pulls, repository: env.REPOSITORY };
  appendFileSync(env.GITHUB_STEP_SUMMARY, render({ ...parsed, ...context }));
  const { result } = parsed;
  const audited =
    !parsed.error &&
    !parsed.stop &&
    Boolean(result) &&
    result.outcome !== "refused" &&
    (result.outcome !== "restore-failed" || env.RESTORED === "true");
  if (env.GITHUB_OUTPUT) appendFileSync(env.GITHUB_OUTPUT, `audited=${audited ? "true" : "false"}\n`);
  let actionable = false;
  if (result) {
    const { count } = scores(result.mutants);
    actionable = count.survived + count["no-coverage"] > 0;
  }
  if (!actionable) {
    console.log("::notice::no pull request comment: no surviving or uncovered mutant needs action");
  } else if (!pulls?.length) {
    console.log(`::notice::no pull request comment: ${pulls === null ? "the merged pull request lookup failed" : `0 pull requests merged the ${env.RANGE_MODE === "range" ? "range" : "head"}`}`);
  } else if (pulls.length === 1) {
    if (env.COMMENT_PATH && env.GITHUB_OUTPUT) {
      writeFileSync(env.COMMENT_PATH, commentBody({ ...parsed, ...context, runId: env.GITHUB_RUN_ID }));
      appendFileSync(env.GITHUB_OUTPUT, `pull=${pulls[0]}\n`);
    }
  } else if (env.COMMENT_PATH && env.GITHUB_OUTPUT) {
    const matched = await scopedPullComments({ github: client, repository: env.REPOSITORY, pulls, parsed, context, runId: env.GITHUB_RUN_ID });
    if (matched.length === 0) {
      console.log(`::notice::no pull request comment: no surviving or uncovered mutant matched the changed files of ${pulls.length} merged pull requests`);
    } else if (matched.length === 1) {
      writeFileSync(env.COMMENT_PATH, matched[0].body);
      appendFileSync(env.GITHUB_OUTPUT, `pull=${matched[0].pull}\n`);
    } else {
      for (const item of matched) writeFileSync(`${env.COMMENT_PATH}.${item.pull}`, item.body);
      appendFileSync(env.GITHUB_OUTPUT, `pull=${matched.map((item) => item.pull).join(",")}\n`);
    }
  }
  if (result) {
    const { outcome, mutants } = result;
    if (outcome === "refused") console.log("::warning::the audit refused to run (a Phase 0 check stopped it); the run's summary has the report");
    else if (mutants.length && mutants.every((m) => m.state === "not-run")) console.log("::warning::the audit reported no mutant run; every mutant is not-run");
  }
  if (parsed.error) {
    console.log(`::error::${parsed.error}`);
    return 1;
  }
  if (parsed.stop) {
    console.log(`::notice::the audit stopped on class ${parsed.stop}; no defect`);
    return 0;
  }
  if (result.outcome === "restore-failed") {
    if (env.RESTORED !== "true") {
      console.log("::error::the audit could not restore the checkout after a mutant; its result describes an edited tree");
      return 1;
    }
    console.log("::warning::the audit reported restore-failed, but the workflow's check found the checkout equal to the pushed head; mutants after the stop did not run");
  }
  return 0;
}

if (import.meta.url === pathToFileURL(process.argv[1] ?? "").href) {
  process.exitCode = await main();
}
