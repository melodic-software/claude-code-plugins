// test-scope: .github/workflows/*.yml
// test-scope: .github/actions/log-api-budget/action.yml .github/actions/log-api-budget/api-budget.bash
// test-scope: .github/actions/run-upstream-write/action.yml
// test-scope: .github/scripts/post-merge-demotion-alert/read-failed-run.sh .github/scripts/post-merge-demotion-alert/file-demotion-issue.sh
import assert from "node:assert/strict";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { test } from "node:test";
import { repoUrl } from "../../scripts/lib/github-test-helpers.mjs";
import { apiLimits } from "./rate-guard.mjs";

const LIB = new URL("./api-budget.bash", import.meta.url);
const ACTION = readFileSync(new URL("./action.yml", import.meta.url), "utf8");
const RUN_UPSTREAM_WRITE = readFileSync(new URL("../run-upstream-write/action.yml", import.meta.url), "utf8");
const CI = readFileSync(new URL("../../workflows/pr-require-checks.yml", import.meta.url), "utf8");

function ciStatusLogStep() {
  const start = CI.indexOf("\n  ci-status:\n");
  const next = CI.slice(start + 1).search(/\n {2}[a-z][a-z0-9-]*:/);
  const job = CI.slice(start, next < 0 ? undefined : start + 1 + next);
  const last = job
    .split(/\n {6}- name: /)
    .at(-1)
    .replace(/(\n *(#[^\n]*)?)+$/, "");
  assert.match(last, /^Log the API budget at the end\n {8}if: always\(\)\n/, "ci-status ends with the log step");
  return { job, last };
}

test("log-api-budget and run-upstream-write delegate reporting to setup-api-budget@main without a duplicate local script", () => {
  assert.equal(existsSync(new URL("./log-api-budget.sh", import.meta.url)), false, "duplicate local log-api-budget.sh is removed");
  assert.match(ACTION, /uses: melodic-software\/ci-workflows\/\.github\/actions\/setup-api-budget@main\n/);
  assert.match(ACTION, /\n {8}mode: report\n {8}tokens: \$\{\{ inputs\.tokens \}\}\n {8}outside: \$\{\{ inputs\.outside \}\}/);
  assert.match(RUN_UPSTREAM_WRITE, /uses: melodic-software\/ci-workflows\/\.github\/actions\/setup-api-budget@main\n/);
  assert.match(RUN_UPSTREAM_WRITE, /\n {8}mode: report\n {8}tokens: lanes-app github-token/);
  assert.doesNotMatch(ACTION + readFileSync(LIB, "utf8"), /gh api[^\n]*rate_limit/);
});

test("ci-status delegates end-of-job API budget reporting to setup-api-budget in report mode", () => {
  const { last } = ciStatusLogStep();
  assert.match(last, /uses: melodic-software\/ci-workflows\/\.github\/actions\/setup-api-budget@main\n/);
  assert.match(last, /with: \{ mode: report, tokens: github-token \}/);
});

test("each heavy lane job names its API_BUDGET_TOKEN and ends with the log-api-budget step", () => {
  const jobs = {
    "file-demotion-issues.yml": {
      "file-demotion-issue": "github-token",
      "report-red-main": "github-token",
      "push-red-main-revert": ["lanes-app", "lanes-app github-token"],
      "open-red-main-revert-pr": ["lanes-app", "lanes-app github-token"],
      "report-red-main-revert-failure": "github-token",
    },
    "upstream-apply-changelog.yml": {
      "push-branches": ["lanes-app", "lanes-app github-token"],
      publish: ["lanes-app", "lanes-app github-token"],
    },
    "_upstream-apply-changelog-select.yml": {
      "select-release": "github-token",
    },
    "_upstream-apply-changelog-scan.yml": {
      scan: "github-token",
    },
    "measure-skill-edit.yml": {
      "check-inputs": "github-token",
      "push-branch": ["lanes-app", "lanes-app github-token"],
      publish: ["lanes-app", "lanes-app github-token"],
    },
    "_measure-skill-edit-propose.yml": {
      "generate-edit": "github-token",
    },
  };
  for (const [file, tokens] of Object.entries(jobs)) {
    const text = readFileSync(new URL(`../../workflows/${file}`, import.meta.url), "utf8");
    for (const [job, names] of Object.entries(tokens)) {
      const [token, logged = token] = [names].flat();
      const block = new RegExp(`\\n  ${job}:\\n([\\s\\S]*?)(?=\\n  [a-z0-9-]+:\\n|$)`).exec(text)?.[1] ?? "";
      assert.match(block, new RegExp(`\\n {6,10}API_BUDGET_TOKEN: ${token}\\n`), `${file} ${job} names ${token}`);
      const steps = block.split(/\n {6}- name: /).filter((s) => !s.startsWith("Fail without a verdict\n"));
      const last = steps.at(-1).replace(/(\n *(#[^\n]*)?)+$/, "");
      assert.match(last, /^Log the API budget[^\n]*\n {8}if: always\(\)\n/, `${file} ${job} ends with the log step`);
      assert.match(last, /uses: melodic-software\/ci-workflows\/\.github\/actions\/setup-api-budget@main\n/);
      assert.match(
        last,
        new RegExp(`\\n {8}with:(?: \\{ mode: report, tokens: ${logged} \\}|\\n {10}mode: report\\n {10}tokens: ${logged})\\n?\\s*$`),
        `${file} ${job} logs ${logged} in report mode`,
      );
    }
  }
});

test("each shell step in the file-demotion-issue job that calls gh wraps it first", () => {
  const text = readFileSync(new URL("../../workflows/file-demotion-issues.yml", import.meta.url), "utf8");
  const block = /\n {2}file-demotion-issue:\n([\s\S]*?)(?=\n {2}[a-z0-9-]+:\n|$)/.exec(text)?.[1] ?? "";
  const wrap = "{ . .base/.github/actions/log-api-budget/api-budget.bash 2>/dev/null && api_budget_wrap_gh github-token; } || true";
  const calling = block.split(/\n {6}- name: /).filter((step) => /^ {10}[^#\n]*\bgh api\b/m.test(step));
  for (const step of calling) {
    const run = step.indexOf("        run: |\n");
    assert.ok(run > 0, `${step.split("\n")[0]} is a run step`);
    const at = step.indexOf(wrap);
    assert.ok(at > run && at < step.search(/^ {10}[^#\n]*\bgh api\b/m), `${step.split("\n")[0]} wraps gh before its first call`);
  }
  const selfWrap = '[[ -z "${RUNNER_TEMP:-}" ]] || ! . "${BASH_SOURCE[0]%/*}/../../actions/log-api-budget/api-budget.bash" 2>/dev/null || api_budget_wrap_gh github-token';
  for (const rel of [
    ".github/scripts/post-merge-demotion-alert/read-failed-run.sh",
    ".github/scripts/post-merge-demotion-alert/file-demotion-issue.sh",
  ]) {
    assert.ok(block.includes(`\n        run: bash .base/${rel}\n`), `the file-demotion-issue job runs ${rel}`);
    const script = readFileSync(repoUrl(rel), "utf8");
    const at = script.indexOf(selfWrap);
    assert.ok(at > 0 && at < script.search(/^[^#\n]*\bgh api\b/m), `${rel} wraps gh before its first call`);
  }
});

test("each job that holds the job token and calls no guarded client ends with the log-api-budget step", () => {
  const jobs = {
    "pr-test-platforms.yml": ["select-tests-windows", "test-windows", "test-macos-planning-shared"],
    "release-generate-dependabot-changelog-fragments.yml": ["generate-changelog-fragments"],
    "release-publish-plugins.yml": ["merge", "build"],
    "pr-require-checks.yml": ["lint-repo", "lint-shell", "check-plugins", "check-catalog", "check-skills"],
  };
  for (const [file, jobNames] of Object.entries(jobs)) {
    const text = readFileSync(new URL(`../../workflows/${file}`, import.meta.url), "utf8");
    const isPrChecks = file === "pr-require-checks.yml" || file.startsWith("_pr-");
    for (const job of jobNames) {
      const block = new RegExp(`\\n  ${job}:\\n([\\s\\S]*?)(?=\\n  [a-z0-9-]+:\\n|$)`).exec(text)?.[1] ?? "";
      const last = block
        .split(/\n {6}- name: /)
        .at(-1)
        .replace(/(\n *(#[^\n]*)?)+$/, "");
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
  assert.equal(Number(floor[1]), apiLimits({ resolvedPath: "" })["github-token"]["read-floor"]);
});

test("every path list naming rate-guard.mjs also names rate-limits.json", () => {
  const dir = new URL("../../workflows/", import.meta.url);
  let lists = 0;
  for (const file of readdirSync(dir).filter((name) => name.endsWith(".yml"))) {
    const lines = readFileSync(new URL(file, dir), "utf8").split("\n");
    lines.forEach((line, at) => {
      const [, pad] = /^( +)\/?\.github\/actions\/log-api-budget\/rate-guard\.mjs$/.exec(line) ?? [];
      if (pad === undefined) return;
      const inList = (other) => other.startsWith(pad) && other[pad.length] !== " " && other.trim() !== "";
      let start = at;
      let end = at;
      while (start > 0 && inList(lines[start - 1])) start -= 1;
      while (end + 1 < lines.length && inList(lines[end + 1])) end += 1;
      lists += 1;
      assert.ok(
        lines.slice(start, end + 1).some((other) => /log-api-budget\/rate-limits\.json$/.test(other)),
        `${file}:${at + 1} lists rate-guard.mjs without rate-limits.json`,
      );
    });
  }
  assert.ok(lists >= 1, `found ${lists} lists naming rate-guard.mjs`);
});

test("ci-status sources api-budget.bash instead of carrying inline API_BUDGET_SH copies", () => {
  assert.equal([...CI.matchAll(/API_BUDGET_SH/g)].length, 0, "pr-require-checks.yml carries no inline API_BUDGET_SH copies");
  const ciStatus = CI.slice(CI.indexOf("\n  ci-status:\n"));
  assert.match(ciStatus, /\n {12}\/\.github\/actions\/log-api-budget\/api-budget\.bash\n/, "ci-status checks out api-budget.bash into .base");
  assert.match(ciStatus, /\n {12}\/\.github\/scripts\/pr-require-checks\/ci-gh-read\.sh\n/, "ci-status checks out ci-gh-read.sh into .base");
});
