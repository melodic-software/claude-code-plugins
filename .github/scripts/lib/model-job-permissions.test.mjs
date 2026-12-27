// test-scope: .github/workflows/*.yml .github/actions/*/action.yml .github/scripts/**/*.sh scripts/ci-deps/package.json scripts/plugin-bundles/package.json
import assert from "node:assert/strict";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { test } from "node:test";

import { ciDepsRequire, REPO_ROOT_URL as ROOT } from "./github-test-helpers.mjs";

const { parse } = ciDepsRequire()("yaml");

const LAUNCHER =
  /^(melodic-software\/ci-workflows\/\.github\/actions\/run-claude-cli|anthropics\/claude-code-action)@/;
const ADAPTER = /^melodic-software\/ci-workflows\/\.github\/actions\/run-automation-core@/;
const runsModel = (step) =>
  LAUNCHER.test(String(step.uses ?? "")) ||
  (ADAPTER.test(String(step.uses ?? "")) &&
    String(step.with?.command ?? "").trim() === "invoke-agent-adapter") ||
  /\bclaude\s+(-p|--print|plugin eval)\b/.test(String(step.run ?? ""));
const MODEL_SECRET = /claude[-_](api[-_]key|code[-_]oauth[-_]token)$/i;
const OFF = [undefined, "", false, "false"];

const isCallerModelSecret = (name, callerSecrets) => {
  const passed = callerSecrets?.get(name);
  if (!Array.isArray(passed) || passed.length === 0) return false;
  return passed.every((expr) => {
    const match = /^\$\{\{\s*secrets\.([\w-]+)\s*\}\}$/.exec(String(expr ?? "").trim());
    return match !== null && MODEL_SECRET.test(match[1]);
  });
};

function checkJobPermissions(permissions, bad) {
  if (typeof permissions === "string") {
    if (permissions !== "read-all") bad("write scope", permissions);
    return;
  }
  for (const [scope, level] of Object.entries(permissions)) {
    if (level === "write") bad("write scope", `${scope}: write`);
  }
}

function checkJobSecrets(text, callerSecrets, bad) {
  if (/toJSON\(\s*secrets\s*\)/.test(text)) bad("write credential", "toJSON(secrets)");
  for (const [, dotted, bracketed] of text.matchAll(/secrets(?:\.([\w-]+)|\[\s*'([^']+)'\s*\])/g)) {
    const name = dotted ?? bracketed;
    if (
      !MODEL_SECRET.test(name) &&
      name !== "GITHUB_TOKEN" &&
      !isCallerModelSecret(name, callerSecrets)
    ) {
      bad("write credential", `secrets.${name}`);
    }
  }
}

function checkSingleStepViolations(step, bad) {
  const uses = String(step.uses ?? "");
  const input = step.with ?? {};
  if (/create-github-app-token/.test(uses)) bad("write credential", uses);
  if (/\/request-lane-token$/.test(uses.split("@")[0]))
    bad("write credential", "request-lane-token");
  if (runsModel(step) && ("github_token" in input || "github-token" in input))
    bad("write credential", "a GitHub token input to the model");
  if (/^actions\/cache(\/(restore|save))?@/.test(uses)) bad("dependency cache", uses);
  if (/\/setup-[\w-]+(@|$)/.test(uses) && !OFF.includes(input.cache))
    bad("dependency cache", `${uses} cache: ${input.cache}`);
  if (/^actions\/setup-node@/.test(uses) && String(input["package-manager-cache"]) !== "false")
    bad("dependency cache", `${uses} package-manager-cache on`);
}

function modelJobViolations(workflow, expand = (step) => [step], callerSecrets = null) {
  const found = [];
  for (const [id, job] of Object.entries(workflow.jobs ?? {})) {
    const steps = (job.steps ?? []).flatMap(expand);
    if (!steps.some(runsModel)) continue;
    const bad = (rule, what) => found.push(`${id}: ${rule}: ${what}`);
    checkJobPermissions(job.permissions ?? workflow.permissions ?? "the repository default", bad);
    checkJobSecrets(JSON.stringify({ env: workflow.env, job }), callerSecrets, bad);
    for (const step of steps) checkSingleStepViolations(step, bad);
  }
  return found;
}

const rulesOf = (violations) => violations.map((v) => v.split(": ")[1]);

const expr = (body) => `$${`{{ ${body} }}`}`;
const LAUNCH = {
  uses: "melodic-software/ci-workflows/.github/actions/run-automation-core@abc",
  env: { ISSUE_LANE_CLAUDE_API_KEY: expr("secrets.X_CLAUDE_API_KEY") },
  with: { command: "invoke-agent-adapter" },
};
const NODE = { uses: "actions/setup-node@abc", with: { "package-manager-cache": false } };
const flow = (job = {}, top = {}) => ({
  permissions: { contents: "read" },
  ...top,
  jobs: { j: { steps: [NODE, LAUNCH], ...job } },
});
const withStep = (step, model = LAUNCH) => flow({ steps: [step, model] });

const CASES = {
  "a read-only model job": [flow(), []],
  "a write job that runs no model": [
    flow({ permissions: { contents: "write" }, steps: [NODE] }),
    [],
  ],
  "a job read-all overriding workflow write-all": [
    flow({ permissions: "read-all" }, { permissions: "write-all" }),
    [],
  ],
  "a lane token request with a stale mode input": [
    withStep({ uses: "./.base/.github/actions/request-lane-token", with: { mode: "check" } }),
    ["write credential"],
  ],
  "a quoted package-manager-cache false": [
    withStep({ uses: "actions/setup-node@abc", with: { "package-manager-cache": "false" } }),
    [],
  ],
  "a job write scope": [
    flow({ permissions: { contents: "read", "pull-requests": "write" } }),
    ["write scope"],
  ],
  "a claude -p step with a write scope": [
    flow({ permissions: { issues: "write" }, steps: [{ run: "claude -p hi" }] }),
    ["write scope"],
  ],
  "a claude-code-action step with a write scope": [
    flow({
      permissions: { contents: "write" },
      steps: [{ uses: "anthropics/claude-code-action@abc" }],
    }),
    ["write scope"],
  ],
  "workflow write-all": [flow({}, { permissions: "write-all" }), ["write scope"]],
  "no permissions anywhere": [flow({}, { permissions: undefined }), ["write scope"]],
  "an App token step": [
    withStep({ uses: "actions/create-github-app-token@abc" }),
    ["write credential"],
  ],
  "a lane-token mint": [
    withStep({ uses: "./.base/.github/actions/request-lane-token", with: { lane: "x" } }),
    ["write credential"],
  ],
  "a PAT in step env": [
    withStep({ run: "true", env: { GH_TOKEN: "${{ secrets.LANE_PAT }}" } }),
    ["write credential"],
  ],
  "a PAT in workflow env": [
    flow({}, { env: { GH_TOKEN: "${{ secrets['LANE_PAT'] }}" } }),
    ["write credential"],
  ],
  "every secret at once": [
    withStep({ run: "true", env: { ALL: "${{ toJSON(secrets) }}" } }),
    ["write credential"],
  ],
  "a github_token input to the model": [
    flow({
      steps: [{ ...LAUNCH, with: { ...LAUNCH.with, github_token: expr("github.token") } }],
    }),
    ["write credential"],
  ],
  "a github-token input to the model": [
    flow({
      steps: [{ ...LAUNCH, with: { ...LAUNCH.with, "github-token": expr("github.token") } }],
    }),
    ["write credential"],
  ],
  "actions/cache": [withStep({ uses: "actions/cache@abc" }), ["dependency cache"]],
  "actions/cache/restore": [withStep({ uses: "actions/cache/restore@abc" }), ["dependency cache"]],
  "actions/cache/save": [withStep({ uses: "actions/cache/save@abc" }), ["dependency cache"]],
  "a setup action with cache set": [
    withStep({ uses: "actions/setup-python@abc", with: { cache: "pip" } }),
    ["dependency cache"],
  ],
  "setup-node with its default cache": [
    flow({ steps: [{ uses: "actions/setup-node@abc" }, LAUNCH] }),
    ["dependency cache"],
  ],
  "a cache inside a composite": [
    flow({ steps: [{ uses: "./x" }, LAUNCH] }),
    ["dependency cache"],
    (s) => (s.uses === "./x" ? [s, { uses: "actions/cache@abc" }] : [s]),
  ],
};

for (const [name, [workflow, rules, expand]] of Object.entries(CASES)) {
  test(`model job rules: ${name}`, () => {
    assert.deepEqual(rulesOf(modelJobViolations(workflow, expand)), rules);
  });
}

test("model job rules: workflow_call secret passes only when every caller passes a Claude model secret", () => {
  const leg = flow({
    steps: [
      NODE,
      {
        uses: LAUNCH.uses,
        env: { ISSUE_LANE_CLAUDE_API_KEY: expr("secrets.credential") },
        with: LAUNCH.with,
      },
    ],
  });
  assert.deepEqual(
    modelJobViolations(
      leg,
      undefined,
      new Map([
        [
          "credential",
          [
            "${{ secrets.REVIEWS_CLAUDE_API_KEY }}",
            "${{ secrets.FALLBACK_CLAUDE_CODE_OAUTH_TOKEN }}",
          ],
        ],
      ]),
    ),
    [],
  );
  assert.deepEqual(
    rulesOf(
      modelJobViolations(
        leg,
        undefined,
        new Map([
          ["credential", ["${{ secrets.REVIEWS_CLAUDE_API_KEY }}", "${{ secrets.LANE_PAT }}"]],
        ]),
      ),
    ),
    ["write credential"],
  );
  assert.deepEqual(
    rulesOf(modelJobViolations(leg, undefined, new Map([["credential", ["inherit"]]]))),
    ["write credential"],
  );
  assert.deepEqual(rulesOf(modelJobViolations(leg, undefined, new Map([["credential", []]]))), [
    "write credential",
  ]);
});

const LOCAL_SCRIPT = /(?:^|[\s;&|])(?:bash\s+)?(?:\.base\/)?(\.github\/scripts\/[\w./-]+\.sh)\b/gm;

const localSteps = new Map();
const stepsOfLocalAction = (file) => {
  if (!localSteps.has(file.href)) {
    localSteps.set(
      file.href,
      existsSync(file) ? (parse(readFileSync(file, "utf8")).runs?.steps ?? []).flatMap(expand) : [],
    );
  }
  return localSteps.get(file.href);
};

const expand = (step) => {
  const expanded = [step];
  const local = /^\.\/(?:\.base\/)?(\.github\/actions\/[\w-]+)$/.exec(String(step.uses ?? ""));
  if (local) expanded.push(...stepsOfLocalAction(new URL(`${local[1]}/action.yml`, ROOT)));
  const runText = String(step.run ?? "");
  for (const [, scriptPath] of runText.matchAll(LOCAL_SCRIPT)) {
    const scriptFile = new URL(scriptPath, ROOT);
    if (existsSync(scriptFile)) {
      expanded.push({ run: readFileSync(scriptFile, "utf8") });
    }
  }
  return expanded;
};

function recordCallerJobSecrets(job, refs, bySecret) {
  if (!refs.has(job?.uses)) return;
  if (job.secrets === "inherit") {
    for (const list of bySecret.values()) list.push("inherit");
    return;
  }
  for (const [name, expr] of Object.entries(job.secrets ?? {})) {
    if (bySecret.has(name)) bySecret.get(name).push(expr);
  }
}

function callerSecretsFor(file, workflow, allWorkflows) {
  const triggers = Object.keys(workflow.on ?? {});
  if (triggers.length !== 1 || triggers[0] !== "workflow_call") return null;
  const declared = Object.keys(workflow.on.workflow_call?.secrets ?? {});
  const bySecret = new Map(declared.map((name) => [name, []]));
  const refs = new Set([`./.github/workflows/${file}`, `$/.github/workflows/${file}`]);
  for (const caller of allWorkflows.values()) {
    for (const job of Object.values(caller.jobs ?? {})) {
      recordCallerJobSecrets(job, refs, bySecret);
    }
  }
  return bySecret;
}

test("every model job in this repository's workflows holds no write scope, credential or cache", (t) => {
  const dir = new URL(".github/workflows/", ROOT);
  const allWorkflows = new Map(
    readdirSync(dir)
      .filter((name) => /\.ya?ml$/.test(name))
      .map((file) => [file, parse(readFileSync(new URL(file, dir), "utf8"))]),
  );
  let jobs = 0;
  const files = new Set();
  const violations = [];
  for (const [file, workflow] of allWorkflows) {
    for (const job of Object.values(workflow.jobs ?? {})) {
      if (!(job.steps ?? []).flatMap(expand).some(runsModel)) continue;
      jobs++;
      files.add(file);
    }
    const callerSecrets = callerSecretsFor(file, workflow, allWorkflows);
    violations.push(
      ...modelJobViolations(workflow, expand, callerSecrets).map((v) => `${file}#${v}`),
    );
  }
  t.diagnostic(`${jobs} model jobs in ${files.size} workflow files`);
  assert.deepEqual(violations, []);
  assert.ok(
    jobs >= 3 && files.size >= 3,
    `only ${jobs} model jobs in ${files.size} files: the detector lost them`,
  );
});
