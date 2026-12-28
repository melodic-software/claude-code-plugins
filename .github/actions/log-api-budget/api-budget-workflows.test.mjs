// test-scope: shared-files.json shared-files.mjs .github/scripts/lib/pipeline-libraries.mjs .github/workflows/*.yml
// test-scope: .github/actions/log-api-budget/action.yml .github/actions/log-api-budget/api-budget.bash scripts/plugin-bundles/package.json
// test-scope: .github/scripts/post-merge-demotion-alert/read-failed-run.sh .github/scripts/post-merge-demotion-alert/file-demotion-issue.sh .github/capabilities/demotion-revert/issue-publisher.ts .github/capabilities/demotion-revert/github-runs.ts
import assert from "node:assert/strict";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { test } from "node:test";

import { repoUrl } from "../../scripts/lib/github-test-helpers.mjs";
import { apiLimits } from "./rate-guard.mjs";

const LIB = new URL("./api-budget.bash", import.meta.url);
const ACTION = readFileSync(new URL("./action.yml", import.meta.url), "utf8");
const CI = readFileSync(new URL("../../workflows/pr-require-checks.yml", import.meta.url), "utf8");

const jobBlock = (text, job) =>
  new RegExp(`\\n  ${job}:\\n([\\s\\S]*?)(?=\\n  [a-z0-9-]+:\\n|$)`).exec(text)?.[1] ?? "";
const stepsOf = (block) => block.split(/\n {6}- name: /);
const lastStep = (steps) => steps.at(-1).replace(/(\n *(#[^\n]*)?)+$/, "");

function ciStatusLogStep() {
  const start = CI.indexOf("\n  ci-status:\n");
  const next = CI.slice(start + 1).search(/\n {2}[a-z][a-z0-9-]*:/);
  const job = CI.slice(start, next < 0 ? undefined : start + 1 + next);
  const last = lastStep(stepsOf(job));
  assert.match(
    last,
    /^Log the API budget at the end\n {8}if: always\(\)\n/,
    "ci-status ends with the log step",
  );
  return { job, last };
}

test("log-api-budget delegates reporting to setup-api-budget@main without a duplicate local script", () => {
  assert.equal(
    existsSync(new URL("./log-api-budget.sh", import.meta.url)),
    false,
    "duplicate local log-api-budget.sh is removed",
  );
  assert.match(
    ACTION,
    /uses: melodic-software\/ci-workflows\/\.github\/actions\/setup-api-budget@main\n/,
  );
  assert.match(
    ACTION,
    /\n {8}mode: report\n {8}tokens: \$\{\{ inputs\.tokens \}\}\n {8}outside: \$\{\{ inputs\.outside \}\}/,
  );
  assert.doesNotMatch(ACTION + readFileSync(LIB, "utf8"), /gh api[^\n]*rate_limit/);
});

test("ci-status delegates end-of-job API budget reporting to setup-api-budget in report mode", () => {
  const { last } = ciStatusLogStep();
  assert.match(
    last,
    /uses: melodic-software\/ci-workflows\/\.github\/actions\/setup-api-budget@main\n/,
  );
  assert.match(last, /with: \{ mode: report, tokens: github-token \}/);
});

test("each heavy lane job names its API_BUDGET_TOKEN and ends with the log-api-budget step", () => {
  const jobs = {
    "file-demotion-issues.yml": {
      "file-demotion-issue": "github-token",
    },
    "on-claude-code-release.yml": {
      "select-release": "github-token",
      "file-new-model-issues": "github-token",
    },
    "upstream-apply-changelog.yml": {
      publish: ["lanes-app", "lanes-app github-token"],
    },
    "_upstream-apply-changelog-select.yml": {
      "select-release": "github-token",
    },
    "_upstream-apply-changelog-scan.yml": {
      scan: "github-token",
    },
  };
  for (const [file, tokens] of Object.entries(jobs)) {
    const text = readFileSync(new URL(`../../workflows/${file}`, import.meta.url), "utf8");
    for (const [job, names] of Object.entries(tokens)) {
      const [token, logged = token] = [names].flat();
      const block = jobBlock(text, job);
      assert.match(
        block,
        new RegExp(`\\n {6,10}API_BUDGET_TOKEN: ${token}\\n`),
        `${file} ${job} names ${token}`,
      );
      const last = lastStep(
        stepsOf(block).filter((s) => !s.startsWith("Fail without a verdict\n")),
      );
      assert.match(
        last,
        /^Log the API budget[^\n]*\n {8}if: always\(\)\n/,
        `${file} ${job} ends with the log step`,
      );
      assert.match(
        last,
        /uses: melodic-software\/ci-workflows\/\.github\/actions\/setup-api-budget@main\n/,
      );
      assert.match(
        last,
        new RegExp(
          `\\n {8}with:(?: \\{ mode: report, tokens: ${logged} \\}|\\n {10}mode: report\\n {10}tokens: ${logged})\\n?\\s*$`,
        ),
        `${file} ${job} logs ${logged} in report mode`,
      );
    }
  }
});

test("each shell step in the file-demotion-issue job that calls gh wraps it first", () => {
  const text = readFileSync(
    new URL("../../workflows/file-demotion-issues.yml", import.meta.url),
    "utf8",
  );
  const block = jobBlock(text, "file-demotion-issue");
  const wrap =
    "{ . .base/.github/actions/log-api-budget/api-budget.bash 2>/dev/null && api_budget_wrap_gh github-token; } || true";
  const calling = stepsOf(block).filter((step) => /^ {10}[^#\n]*\bgh api\b/m.test(step));
  for (const step of calling) {
    const run = step.indexOf("        run: |\n");
    assert.ok(run > 0, `${step.split("\n")[0]} is a run step`);
    const at = step.indexOf(wrap);
    assert.ok(
      at > run && at < step.search(/^ {10}[^#\n]*\bgh api\b/m),
      `${step.split("\n")[0]} wraps gh before its first call`,
    );
  }
  const selfWrap = `[[ -z "\${RUNNER_TEMP:-}" ]] || ! . "\${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token`;
  for (const rel of [
    ".github/scripts/post-merge-demotion-alert/read-failed-run.sh",
    ".github/scripts/post-merge-demotion-alert/file-demotion-issue.sh",
  ]) {
    assert.ok(
      block.includes(`\n        run: bash .base/${rel}\n`),
      `the file-demotion-issue job runs ${rel}`,
    );
    const script = readFileSync(repoUrl(rel), "utf8");
    const at = script.indexOf(selfWrap);
    const firstCall = script.search(/^[^#\n]*\b(?:gh api|exec node)\b/m);
    assert.ok(at > 0 && at < firstCall, `${rel} wraps gh before its first call`);
  }
  const publisher = readFileSync(
    repoUrl(".github/capabilities/demotion-revert/issue-publisher.ts"),
    "utf8",
  );
  assert.match(publisher, /\bapi_budget_wrap_gh\b/, "issue-publisher.ts wraps gh under API budget");
  const runs = readFileSync(repoUrl(".github/capabilities/demotion-revert/github-runs.ts"), "utf8");
  assert.match(runs, /\brunWrappedBash\b/, "github-runs.ts runs newer-green under API budget");
});

test("each job that holds the job token and calls no guarded client ends with the log-api-budget step", () => {
  const jobs = {
    "pr-test-platforms.yml": ["select-tests-windows", "test-windows", "test-macos-planning-shared"],
    "release-generate-dependabot-changelog-fragments.yml": ["generate-changelog-fragments"],
    "release-publish-plugins.yml": ["merge", "build"],
    "pr-require-checks.yml": [
      "lint-repo",
      "lint-shell",
      "check-plugins",
      "check-catalog",
      "check-skills",
    ],
  };
  for (const [file, jobNames] of Object.entries(jobs)) {
    const text = readFileSync(new URL(`../../workflows/${file}`, import.meta.url), "utf8");
    const isPrChecks = file === "pr-require-checks.yml" || file.startsWith("_pr-");
    for (const job of jobNames) {
      const last = lastStep(stepsOf(jobBlock(text, job)));
      assert.match(
        last,
        new RegExp(
          `^Log the API budget at the end\\n {8}if: always\\(\\)\\n${isPrChecks ? "" : "(?: {8}continue-on-error: true\\n)?"} {8}timeout-minutes: 1\\n {8}uses: melodic-software\\/ci-workflows\\/\\.github\\/actions\\/setup-api-budget@main\\n {8}with:(?: \\{ mode: report, tokens: github-token \\}|\\n {10}mode: report\\n {10}tokens: github-token)$`,
        ),
        `${file} ${job}`,
      );
    }
  }
});

test("ci-status sets the shell read floor to the read-floor default", () => {
  const floor = /\n {6}API_BUDGET_READ_FLOOR: "?([0-9.]+)"?\n/.exec(CI);
  assert.ok(floor, "ci-status sets API_BUDGET_READ_FLOOR");
  assert.equal(Number(floor[1]), apiLimits()["github-token"]["read-floor"]);
});

const tip = "steps.tip.outputs.sha";
const resolved = "needs.resolve-unblock.outputs.tip";
const sparseJobs = [
  ["on-pull-request-merge", "resolve-merge", tip],
  ["on-pull-request-unblock", "resolve-unblock", tip],
  ["on-pull-request-unblock", "report-merge-queue-escalation", resolved],
  ["on-pull-request-unblock", "dispatch-release-blocker", resolved],
  ["pr-require-checks", "ci-status", tip],
  [
    "release-publish-plugins",
    "file-release-blocker",
    "needs.merge.outputs['main-sha'] || needs.build.outputs['main-sha'] || github.sha",
  ],
];

function assertLibraries(step, label) {
  const list = /^ {10}sparse-checkout: \|\n((?: {12}.*\n)+)/m.exec(step)?.[1];
  assert.ok(list, label);
  const paths = list
    .trim()
    .split(/\s+/)
    .map((path) => path.replace(/\/$/, ""));
  for (const path of [
    "/.gitignore",
    "/shared-files.json",
    "/shared-files.mjs",
    "/.github/scripts/lib/pipeline-libraries.mjs",
    "/.github/actions/log-api-budget/rate-guard.mjs",
    "/.github/scripts/pr-pipeline/dependabot-policy.mjs",
  ]) {
    assert.ok(
      paths.some((p) => path === p || path.startsWith(`${p}/`)),
      `${label} needs ${path}`,
    );
  }
}

test("sparse gates check out the library loader and pin alongside the trusted scripts", () => {
  for (const [file, job, ref] of sparseJobs) {
    const text = readFileSync(repoUrl(`.github/workflows/${file}.yml`), "utf8");
    const step = stepsOf(jobBlock(text, job)).find((s) => /uses: actions\/checkout@/.test(s));
    assert.ok(step, job);
    assert.equal(/^ +ref: (.*)$/m.exec(step)?.[1], `\${{ ${ref} }}`, job);
    if (job !== "file-release-blocker") assert.match(step, /^ +path: \.base$/m);
    assert.match(step, /^ +persist-credentials: false$/m);
    assertLibraries(step, job);
  }
});

test("every sparse checkout naming the rate guard includes the pinned libraries", () => {
  const dir = repoUrl(".github/workflows/");
  const guarded = readdirSync(dir)
    .filter((name) => name.endsWith(".yml"))
    .flatMap((file) =>
      stepsOf(readFileSync(new URL(file, dir), "utf8")).map((step) => ({ file, step })),
    )
    .filter(({ step }) =>
      /^ +\/?\.github\/actions\/log-api-budget\/(?:rate-guard\.mjs)?$/m.test(step),
    );
  assert.notEqual(guarded.length, 0);
  for (const { file, step } of guarded) assertLibraries(step, file);
});

test("ci-status sources api-budget.bash instead of carrying inline API_BUDGET_SH copies", () => {
  assert.equal(
    [...CI.matchAll(/API_BUDGET_SH/g)].length,
    0,
    "pr-require-checks.yml carries no inline API_BUDGET_SH copies",
  );
  const ciStatus = CI.slice(CI.indexOf("\n  ci-status:\n"));
  assert.match(
    ciStatus,
    /\n {12}\/\.github\/actions\/log-api-budget\/api-budget\.bash\n/,
    "ci-status checks out api-budget.bash into .base",
  );
  assert.match(
    ciStatus,
    /\n {12}\/\.github\/scripts\/pr-require-checks\/ci-gh-read\.sh\n/,
    "ci-status checks out ci-gh-read.sh into .base",
  );
});
