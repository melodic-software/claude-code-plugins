// test-scope: .github/scripts/post-merge-demotion-alert/file-demotion-issue.sh scripts/ci-deps/package.json scripts/plugin-bundles/package.json
// test-scope: .github/workflows/*.yml .github/actions/*.yml .github/actions/*.sh .github/actions/*.mjs .github/actions/*.py
// test-scope: .github/capabilities/*.ts
// test-scope: scripts/*.sh scripts/*.mjs scripts/*.py scripts/*.ts
// test-scope: .github/scripts/*.sh .github/scripts/*.bash .github/scripts/*.mjs .github/scripts/*.ts
// test-scope: plugins/work-items/tools/work-item-tracker/work-item-tracker.sh
// test-scope: plugins/formal-verification/scripts/check.mjs .github/scripts/plugin-bundles.ts
// test-scope: scripts/plugin-bundles/adapters.ts scripts/plugin-bundles/assembler.ts scripts/plugin-bundles/bundle-manifest.ts scripts/plugin-bundles/regular-file.ts scripts/plugin-bundles/shared-sources.ts
// test-scope: scripts/plugin-bundles/cli.ts scripts/plugin-bundles/ports.ts scripts/plugin-bundles/tree-digest.ts
import assert from "node:assert/strict";
import { existsSync, readdirSync, readFileSync } from "node:fs";
import { dirname, join } from "node:path/posix";
import { test } from "node:test";

import { ciDepsRequire, REPO_ROOT_URL } from "../../scripts/lib/github-test-helpers.mjs";

const { parse } = ciDepsRequire()("yaml");

const ROOT = REPO_ROOT_URL;
const WORKFLOWS = new URL(".github/workflows/", ROOT);

const NO_LOG = "no job-end log-api-budget step";
const DECIDE_REBUILD =
  ".github/scripts/release-publish-plugins/decide-rebuild.sh does not wrap its gh calls";
const ALLOWED = new Map([
  [
    "file-demotion-issues.yml:close-cleared",
    `${NO_LOG}; .github/scripts/post-merge-demotion-alert/close-cleared-records.sh does not wrap its gh calls`,
  ],
  [
    "release-generate-dependabot-changelog-fragments.yml:generate-changelog-fragments",
    ".github/scripts/release/write-dependabot-fragments-pr.sh does not wrap its gh calls",
  ],
  [
    "release-publish-plugins.yml:build",
    `${DECIDE_REBUILD}; .github/scripts/release-publish-plugins/write-release-commit.sh does not wrap its gh calls; .github/scripts/release-publish-plugins/open-or-update-pr.sh does not wrap its gh calls; .github/scripts/release-publish-plugins/note-skipped-plugins.sh does not wrap its gh calls`,
  ],
  [
    "release-publish-plugins.yml:merge",
    `${DECIDE_REBUILD}; .github/scripts/release-publish-plugins/queue-checked-head.sh does not wrap its gh calls`,
  ],
  [
    "file-demotion-issues.yml:file-demotion-issue",
    ".github/scripts/post-merge-demotion-alert/failing-checks.mjs runs gh outside a counted helper (1 call site)",
  ],
]);

const GH_CALL =
  /(?:^|[\s;&|({`$])gh (?:api|issue|pr|run|workflow|release|label|search|repo)\b|handoff-evidence\.sh|dispatcher-current\.sh/m;
const GH_ACTION = /\/actions\/check-trusted-trigger(?:@|$)/;
const SCRIPT = /(?:^|[\s"'])(?:\.base\/)?((?:\.github\/)?scripts\/[\w./-]+\.(?:sh|bash))\b/g;
const WRAP = /\bapi_budget_wrap_gh\b/;
const BASH_RUN = /\bbash +(?:\.base\/)?((?:\.github\/)?scripts\/[\w./-]+\.(?:sh|bash))\b/g;
const NODE_SCRIPT = /(?:^|[\s;&|(])node +(?:\.base\/|\.lane-trusted\/)?([\w./-]+\.mjs)\b/gm;
const EXEC_NODE_TS = /\bexec\s+node\s+"\$script_dir\/([^"]+\.(?:mjs|ts))"/g;
const SPAWNED_NODE_SCRIPT = /["'](?:\.base\/|\.lane-trusted\/)?([\w./-]+\.mjs)["']/g;
const TS_RELATIVE_IMPORT = /\bfrom\s+["'](\.[^"']+\.(?:mjs|ts))["']/g;
const CHILD_PROCESS = /["'](?:node:)?child_process["']/;
const NODE_GH = /["'`]gh["'`]\s*[,)]/g;
const ENV_SCRIPT =
  /(?:^[ \t]*|[;&|({][ \t]*|\b(?:bash|sh)[ \t]+)"?\$\{?([A-Z_][A-Z0-9_]*)\}?"?(?=[\s;&|)]|$)/gm;
const LIB_SOURCE =
  /(?:^|[\s;{(])(?:\.|source) +(?:["']?([\w./-]*api-budget\.bash)\b|"\$\{?([A-Z_][A-Z0-9_]*)\}?")/gm;
const SELF_WRAP =
  /\.\s+"\$\{BASH_SOURCE\[0\]%\/\*\}\/([\w./-]*api-budget\.bash)"[^\n]*\bapi_budget_wrap_gh [a-z]/;
const LOADER = ".github/actions/log-api-budget/api-budget.bash";
const CALLERS_IN_PLUGINS = [
  "plugins/code-tidying/skills/tidy/scripts/open-pr-count.sh",
  "plugins/work-items/tools/work-item-tracker/work-item-tracker.sh",
];
const LOADERS = new Set([LOADER, ...CALLERS_IN_PLUGINS]);
const WALKED_TREES = /^(?:\.github|scripts)\//;
const LOADS_LIBRARY = /^[ \t]*\. "\$API_BUDGET_SCRIPT"$/m;
const LOCAL_ACTION = /^(?:\$\/|\.\/(?:\.base\/)?)(\.github\/actions\/[\w./-]+)$/;
const COMMENT_OR_VARIABLE = /^\s*(?:#|\/\/).*$|\$\w+|\$\{[^}]*\}/gm;
const PYTHON_DOCSTRING = /^[ \t]*(?:"""[\s\S]*?"""|'''[\s\S]*?''')/gm;
const FILE_REFERENCE = /[\w./-]*\w\.(?:sh|bash|mjs|ts|py)\b/g;
const TEST_FILE = /\.test\.|(?:^|\/)test_[^/]*\.py$/;
const CHECKOUT_PREFIX = /^(?:\/|\.\/|\.base\/)+/;
const ACTION_PATH = /\$GITHUB_ACTION_PATH\b/g;
const RUNS_SHELL_SUITES = /\brun-bash-partition\.ts\b/;
const SOURCES_LIBRARY = /(?:^|[\s;&|({])(?:\.|source) +"?\$\{?API_BUDGET_SCRIPT\b/m;
const ALWAYS_TRUE = new Set(["", "true", "always()", "!cancelled()", "success()"]);
const RUNS_AFTER_FAILURE = /\b(?:always|cancelled|failure)\(\)/;
const CHECKOUT = /^actions\/checkout@/;
const GUARDED_PATH_LIST = /(?:^|\/)merge-holds\.mjs$/;

const repoFs = {
  read: (path) => {
    const file = new URL(path, ROOT);
    return existsSync(file) ? readFileSync(file, "utf8") : "";
  },
  exists: (path) => existsSync(new URL(path, ROOT)),
};

const detector = ({ read, exists }) => {
  const actionOf = (step) =>
    step.uses?.split("@")[0].split(" ")[0].match(GH_ACTION)?.[0].slice("/actions/".length);
  const envScripts = ({ run = "", env = {} }) =>
    [...run.matchAll(ENV_SCRIPT)]
      .map(([, name]) => /^(?:\.base\/)?([\w./-]+\.(?:sh|bash))$/.exec(env[name] ?? "")?.[1])
      .filter((path) => path && exists(path));
  const scriptsOf = (step) =>
    [...[...(step.run ?? "").matchAll(SCRIPT)].map(([, path]) => path), ...envScripts(step)].filter(
      (path) => GH_CALL.test(read(path)),
    );
  const scriptWraps = (path) => {
    const rel = read(path).match(SELF_WRAP)?.[1];
    if (!rel) return false;
    const wrapper = join(dirname(path), rel);
    return exists(wrapper) && LOADS_LIBRARY.test(read(wrapper));
  };
  const nodeGh = (path) => {
    const text = read(path);
    let counted = 0;
    let uncounted = 0;
    if (!CHILD_PROCESS.test(text)) return { counted, uncounted };
    for (const block of text.split(/^(?=\S)/m)) {
      const n = block.match(NODE_GH)?.length ?? 0;
      const code = block.replace(/^\s*\/\/.*$/gm, "");
      if (WRAP.test(code)) counted += n;
      else uncounted += n;
    }
    return { counted, uncounted };
  };
  const spawnedNodeScriptsFromTs = (entryPaths) => {
    const found = [];
    const seen = new Set();
    const queue = [...entryPaths];
    for (let i = 0; i < queue.length; i += 1) {
      const current = queue[i];
      if (!current || seen.has(current) || !exists(current)) continue;
      seen.add(current);
      const text = read(current);
      const imports = [...text.matchAll(TS_RELATIVE_IMPORT)].map(([, rel]) =>
        join(dirname(current), rel),
      );
      queue.push(...imports);
      const spawned = [...text.matchAll(SPAWNED_NODE_SCRIPT)].map(([, ref]) => ref).filter(exists);
      found.push(...spawned);
    }
    return found;
  };
  const nodeScriptsOf = (step) => {
    const bashPaths = [...(step.run ?? "").matchAll(BASH_RUN)].map(([, path]) => path);
    const direct = [step.run ?? "", ...bashPaths.map((path) => read(path))]
      .join("\n")
      .matchAll(NODE_SCRIPT);
    const tsEntries = bashPaths.flatMap((shPath) =>
      [...read(shPath).matchAll(EXEC_NODE_TS)].map(([, rel]) => join(dirname(shPath), rel)),
    );
    const roots = [...[...direct].map(([, path]) => path), ...spawnedNodeScriptsFromTs(tsEntries)];
    return [...new Set(roots)].filter((path) => {
      const { counted, uncounted } = nodeGh(path);
      return counted + uncounted > 0;
    });
  };
  const stepCallsGitHub = (step) =>
    Boolean(actionOf(step)) ||
    GH_CALL.test(step.run ?? "") ||
    scriptsOf(step).length > 0 ||
    nodeScriptsOf(step).length > 0;
  const sources = (run, path) =>
    new RegExp(
      `(?:^|[\\s;{(])(?:\\.|source) ["']?(?:\\.base/)?${path.replaceAll(".", "\\.")}`,
      "m",
    ).test(run);
  const recordsOwn = ({ run = "", env = {} }) => {
    const code = run.replace(/^\s*#.*$/gm, "");
    return (
      /\bapi_budget_read\b/.test(code) &&
      [...code.matchAll(LIB_SOURCE)].some(
        ([, path, name]) => path || /api-budget\.bash$/.test(env[name] ?? ""),
      )
    );
  };
  const ownCallsUnwrapped = (step) => {
    const run = step.run ?? "";
    return (
      GH_CALL.test(run.replaceAll(SCRIPT, " ")) &&
      !WRAP.test(run) &&
      !recordsOwn(step) &&
      ![...run.matchAll(SCRIPT)].some(([, path]) => sources(run, path) && scriptWraps(path))
    );
  };

  const covered = (job) => {
    const { steps } = job;
    const logs = steps.some(
      (s) =>
        (/\/actions\/(?:log|report|setup)-api-budget(?:@|$)/u.test(s.uses?.split(" ")[0] ?? "") &&
          /always\(\)/.test(s.if ?? "")) ||
        /\bapi_budget_emit\b/.test(s.run ?? ""),
    );
    const sourcedUnderWrap = (path) =>
      steps.some((s) => WRAP.test(s.run ?? "") && sources(s.run, path));
    const scripts = steps.flatMap(scriptsOf);
    const unwrapped = scripts.filter((path) => !scriptWraps(path) && !sourcedUnderWrap(path));
    const actionGaps = steps
      .filter((s) => {
        const name = actionOf(s);
        if (!name) return false;
        return !(job.env?.API_BUDGET_TOKEN || s.env?.API_BUDGET_TOKEN);
      })
      .map((s) => `${actionOf(s)} without API_BUDGET_TOKEN`);
    const stepGaps = steps
      .map((s, i) => [s, i])
      .filter(([s]) => ownCallsUnwrapped(s))
      .map(([s, i]) => `step "${s.name ?? i}" calls gh without api_budget_wrap_gh`);
    const nodeGaps = steps.flatMap((s) =>
      nodeScriptsOf(s).map((path) => {
        const { uncounted } = nodeGh(path);
        if (uncounted > 0)
          return `${path} runs gh outside a counted helper (${uncounted} call site${uncounted === 1 ? "" : "s"})`;
        return job.env?.API_BUDGET_TOKEN || s.env?.API_BUDGET_TOKEN
          ? null
          : `${path} counts its gh calls only under API_BUDGET_TOKEN`;
      }),
    );
    return [
      logs ? null : "no job-end log-api-budget step",
      ...new Set(actionGaps),
      ...stepGaps,
      ...[...new Set(unwrapped)].map((path) => `${path} does not wrap its gh calls`),
      ...new Set(nodeGaps),
    ].filter(Boolean);
  };

  const gaps = (workflows) =>
    Object.entries(workflows).flatMap(([file, wf]) =>
      Object.entries(wf?.jobs ?? {})
        .filter(([, job]) => job.steps?.some(stepCallsGitHub))
        .map(([id, job]) => [`${file}:${id}`, covered(job)])
        .filter(([, missing]) => missing.length)
        .map(([key, missing]) => `${key}: ${missing.join("; ")}`),
    );

  const referencesIn = (text, dir) =>
    [...text.replace(COMMENT_OR_VARIABLE, "").matchAll(FILE_REFERENCE)]
      .flatMap(([path]) => [path.replace(CHECKOUT_PREFIX, ""), join(dir, path)])
      .filter(
        (path) =>
          (LOADERS.has(path) || WALKED_TREES.test(path)) && !TEST_FILE.test(path) && exists(path),
      );
  const codeOf = (path) =>
    path.endsWith(".py") ? read(path).replace(PYTHON_DOCSTRING, "") : read(path);
  const loaders = new Map();
  const loaderFrom = (text, dir) => {
    const seen = new Set();
    const queue = referencesIn(text, dir);
    for (const path of queue) {
      if (LOADERS.has(path)) return true;
      if (seen.has(path) || GUARDED_PATH_LIST.test(path)) continue;
      seen.add(path);
      if (!loaders.has(path)) loaders.set(path, referencesIn(codeOf(path), dirname(path)));
      queue.push(...loaders.get(path));
    }
    return false;
  };
  const conditionsOf = (step) => {
    const condition = String(step.if ?? "").replace(/^\s*\$\{\{|\}\}\s*$/g, "");
    return (condition.includes("||") ? [condition] : condition.split("&&"))
      .map((part) => part.trim())
      .filter((part) => !ALWAYS_TRUE.has(part));
  };
  const expanded = (steps, inherited = [], outerNeedsSuccess = false, actionPath = "") =>
    steps.flatMap((step) => {
      const conditions = [...inherited, ...conditionsOf(step)];
      const needsSuccess = outerNeedsSuccess || !RUNS_AFTER_FAILURE.test(step.if ?? "");
      const action = step.uses?.split(" ")[0].match(LOCAL_ACTION)?.[1];
      const file = `${action}/action.yml`;
      const inner = action && exists(file) && parse(read(file)).runs.steps;
      return inner
        ? expanded(inner, conditions, needsSuccess, action)
        : [{ ...step, conditions, needsSuccess, actionPath }];
    });
  const setsUpLibrary = ({ uses = "", with: inputs }) =>
    /\/setup-api-budget@/.test(uses) && (inputs?.mode ?? "setup") === "setup";
  const loadsLibrary = ({ run = "", env = {}, actionPath, "working-directory": dir = "." }) =>
    RUNS_SHELL_SUITES.test(run) ||
    SOURCES_LIBRARY.test(run) ||
    loaderFrom(
      [run.replace(ACTION_PATH, actionPath), ...Object.values(env)].join("\n"),
      dir.replace(CHECKOUT_PREFIX, "") || ".",
    );
  const runsBeforeLibrary = (job) => {
    const steps = expanded(job.steps ?? []);
    const firstThatCanFail = steps.findIndex(
      ({ uses = "" }) => !CHECKOUT.test(uses) && !setsUpLibrary({ uses }),
    );
    const setups = steps.map((step, at) => ({ ...step, at })).filter(setsUpLibrary);
    const guards = (setup, step, at) =>
      setup.at < at &&
      setup.conditions.every((part) => step.conditions.includes(part)) &&
      (step.needsSuccess || !setup.needsSuccess || setup.at < firstThatCanFail);
    return steps
      .filter((step, at) => loadsLibrary(step) && !setups.some((setup) => guards(setup, step, at)))
      .map((step) => step.name ?? step.run.split("\n")[0]);
  };
  const missingSetup = (workflows) =>
    Object.entries(workflows).flatMap(([file, wf]) =>
      Object.entries(wf?.jobs ?? {}).flatMap(([id, job]) =>
        runsBeforeLibrary(job).map((name) => `${file}:${id}: "${name}"`),
      ),
    );
  return { stepCallsGitHub, covered, gaps, missingSetup };
};

const repo = detector(repoFs);
const repoWorkflows = Object.fromEntries(
  readdirSync(WORKFLOWS)
    .filter((f) => /\.ya?ml$/.test(f))
    .sort()
    .map((f) => [f, parse(readFileSync(new URL(f, WORKFLOWS), "utf8"))]),
);

test("every job that calls the GitHub API logs its api budget", () => {
  const byLex = (a, b) => (a < b ? -1 : a > b ? 1 : 0);
  assert.deepEqual(
    repo.gaps(repoWorkflows).sort(byLex),
    [...ALLOWED].map(([key, missing]) => `${key}: ${missing}`).sort(byLex),
  );
});

test("every job runs setup-api-budget before a step that loads the API budget library", () => {
  assert.deepEqual(
    repo.missingSetup(repoWorkflows),
    [],
    "these steps run with the API rate guard off. Fix: run melodic-software/ci-workflows/.github/actions/setup-api-budget@main in the same job, before the step named here. Not a fix: a copy of the library, or a caller that skips it",
  );
});

test("the detector sees each kind of GitHub call", () => {
  const { stepCallsGitHub } = repo;
  assert.equal(stepCallsGitHub({ run: 'sha=$(gh api "repos/x/pulls/1")' }), true);
  assert.equal(stepCallsGitHub({ run: "gh issue create --title t" }), true);
  for (const sub of ["run", "workflow", "release", "label", "search", "repo"]) {
    assert.equal(stepCallsGitHub({ run: `gh ${sub} list` }), true, `gh ${sub}`);
  }
  assert.equal(
    stepCallsGitHub({
      run: "bash .base/.github/scripts/lib/handoff-evidence.sh posted",
    }),
    true,
  );
  assert.equal(
    stepCallsGitHub({
      uses: "./.base/.github/actions/check-trusted-trigger # zizmor: ignore[self-repository]",
    }),
    true,
  );
  assert.equal(stepCallsGitHub({ uses: "./.github/actions/check-trusted-trigger" }), true);
  assert.equal(stepCallsGitHub({ run: "bash scripts/upstream-drift-issues.sh" }), true);
  assert.equal(stepCallsGitHub({ run: "gh auth status" }), false);
  assert.equal(stepCallsGitHub({ run: "npm test" }), false);
  assert.equal(stepCallsGitHub({ uses: "actions/checkout@v7" }), false);
});

const WRAPPER = LOADER;
const files = {
  [WRAPPER]: '. "$API_BUDGET_SCRIPT"\n',
  "scripts/wraps.sh": `[[ -z "\${RUNNER_TEMP:-}" ]] || ! . "\${BASH_SOURCE[0]%/*}/../${WRAPPER}" 2>/dev/null || api_budget_wrap_gh github-token\ngh api x\n`,
  "scripts/wrong-path.sh": `[[ -z "\${RUNNER_TEMP:-}" ]] || ! . "\${BASH_SOURCE[0]%/*}/../../${WRAPPER}" 2>/dev/null || api_budget_wrap_gh github-token\ngh api x\n`,
  "scripts/bare.sh": "gh issue list\n",
  "scripts/names-only.sh": "# api_budget_wrap_gh is defined elsewhere\ngh pr view 1\n",
  "scripts/counted.mjs": `import { execFileSync } from "node:child_process";\nexport function gh(args) {\n  if (!token) return execFileSync("gh", args);\n  return execFileSync("bash", ["-c", '. "$1" && api_budget_wrap_gh "$2" && shift 2 && gh "$@"', "gh", lib, token, ...args]);\n}\nconst x = gh(["pr", "list"]);\n`,
  "scripts/bare.mjs": `import { execFileSync } from "node:child_process";\nconst run = (file, args) => execFileSync(file, args);\nexecFileSync("gh", ["api", "x"]);\nrun("gh", ["pr", "list"]);\n`,
  "scripts/no-child.mjs": `const name = "gh";\nconsole.log(name, ["gh", 1]);\n`,
  "scripts/comment-only.mjs": `import { execFileSync } from "node:child_process";\nfunction gh(args) {\n  // api_budget_wrap_gh is not called here\n  return execFileSync("gh", args);\n}\n`,
};
const detectorOf = (tree) =>
  detector({ read: (path) => tree[path] ?? "", exists: (path) => path in tree });
const fixture = detectorOf(files);
const SETUP = { uses: "melodic-software/ci-workflows/.github/actions/setup-api-budget@main" };
const lateLoads =
  ({ missingSetup }) =>
  (steps) =>
    missingSetup({ "a.yml": { jobs: { j: { steps } } } });
const LOG = { uses: "./.base/.github/actions/log-api-budget", if: "always()" };
const env = { API_BUDGET_TOKEN: "github-token" };
const WRAPPED = {
  name: "Wrapped",
  run: `. .base/${WRAPPER}\napi_budget_wrap_gh github-token\ngh api x`,
};
const BARE = { name: "Bare", run: "gh api x" };

test("covered() names each missing piece", () => {
  const { covered } = fixture;
  assert.deepEqual(covered({ steps: [{ run: "bash scripts/wraps.sh" }, LOG] }), []);
  assert.deepEqual(covered({ steps: [WRAPPED, LOG] }), []);
  assert.deepEqual(covered({ steps: [WRAPPED] }), ["no job-end log-api-budget step"]);
  assert.deepEqual(covered({ steps: [WRAPPED, { ...LOG, if: "success()" }] }), [
    "no job-end log-api-budget step",
  ]);
  assert.deepEqual(covered({ env, steps: [BARE, LOG] }), [
    'step "Bare" calls gh without api_budget_wrap_gh',
  ]);
  assert.deepEqual(covered({ steps: [{ run: "gh pr view 1" }, LOG] }), [
    'step "0" calls gh without api_budget_wrap_gh',
  ]);
  assert.deepEqual(covered({ env, steps: [WRAPPED, BARE, LOG] }), [
    'step "Bare" calls gh without api_budget_wrap_gh',
  ]);
  const READ = 'out=$(gh api -i x)\napi_budget_read github-token /dev/stdin <<<"$out"';
  assert.deepEqual(covered({ steps: [{ run: `. .base/${WRAPPER} || true\n${READ}` }, LOG] }), []);
  assert.deepEqual(
    covered({
      steps: [{ env: { LIB: `.base/${WRAPPER}` }, run: `. "$LIB" || true\n${READ}` }, LOG],
    }),
    [],
  );
  assert.deepEqual(covered({ steps: [{ name: "Read", run: READ }, LOG] }), [
    'step "Read" calls gh without api_budget_wrap_gh',
  ]);
  assert.deepEqual(
    covered({
      steps: [{ name: "Src", run: `. .base/${WRAPPER} || true\ngh api x` }, LOG],
    }),
    ['step "Src" calls gh without api_budget_wrap_gh'],
  );
  assert.deepEqual(
    covered({
      steps: [
        {
          name: "Comment",
          run: `. .base/${WRAPPER} || true\n# api_budget_read keeps it\ngh api x`,
        },
        LOG,
      ],
    }),
    ['step "Comment" calls gh without api_budget_wrap_gh'],
  );
  assert.deepEqual(
    covered({
      steps: [{ name: "Env", env: { LIB: "other.sh" }, run: `. "$LIB"\n${READ}` }, LOG],
    }),
    ['step "Env" calls gh without api_budget_wrap_gh'],
  );
  assert.deepEqual(
    covered({
      steps: [{ env: { S: ".base/scripts/bare.sh" }, run: 'out="$(bash "$S" x)"' }, LOG],
    }),
    ["scripts/bare.sh does not wrap its gh calls"],
  );
  assert.deepEqual(covered({ steps: [{ env: { S: "scripts/bare.sh" }, run: '"$S" x' }, LOG] }), [
    "scripts/bare.sh does not wrap its gh calls",
  ]);
  assert.deepEqual(
    covered({
      steps: [{ env: { S: ".base/scripts/wraps.sh" }, run: 'bash "$S"' }, LOG],
    }),
    [],
  );
  assert.equal(
    fixture.stepCallsGitHub({
      env: { S: "scripts/bare.sh" },
      run: 'cat "$S"\n. "$S"',
    }),
    false,
  );
  assert.deepEqual(covered({ steps: [{ run: ". scripts/wraps.sh\ngh api y" }, LOG] }), []);
  assert.deepEqual(covered({ env, steps: [{ run: "bash scripts/bare.sh" }, LOG] }), [
    "scripts/bare.sh does not wrap its gh calls",
  ]);
  assert.deepEqual(covered({ env, steps: [{ run: "bash scripts/names-only.sh" }, LOG] }), [
    "scripts/names-only.sh does not wrap its gh calls",
  ]);
  assert.deepEqual(covered({ steps: [{ run: "bash scripts/wrong-path.sh" }, LOG] }), [
    "scripts/wrong-path.sh does not wrap its gh calls",
  ]);
  assert.deepEqual(
    covered({
      steps: [
        { uses: "./.github/actions/check-trusted-trigger" },
        { run: "bash scripts/wraps.sh" },
        LOG,
      ],
    }),
    ["check-trusted-trigger without API_BUDGET_TOKEN"],
  );
  assert.deepEqual(
    covered({
      steps: [{ uses: "./.github/actions/check-trusted-trigger", env }, LOG],
    }),
    [],
  );
});

test("a Node script's gh calls are counted only through a counted helper under API_BUDGET_TOKEN", () => {
  const { covered, stepCallsGitHub } = fixture;
  assert.deepEqual(
    covered({ env, steps: [{ run: "node .base/scripts/counted.mjs gate" }, LOG] }),
    [],
  );
  assert.deepEqual(
    covered({
      steps: [{ env, run: "node scripts/counted.mjs" }, LOG],
    }),
    [],
  );
  assert.deepEqual(covered({ steps: [{ run: "node scripts/counted.mjs" }, LOG] }), [
    "scripts/counted.mjs counts its gh calls only under API_BUDGET_TOKEN",
  ]);
  assert.deepEqual(covered({ env, steps: [{ run: "x=$(node .base/scripts/bare.mjs)" }] }), [
    "no job-end log-api-budget step",
    "scripts/bare.mjs runs gh outside a counted helper (2 call sites)",
  ]);
  assert.deepEqual(covered({ env, steps: [{ run: "node scripts/comment-only.mjs" }, LOG] }), [
    "scripts/comment-only.mjs runs gh outside a counted helper (1 call site)",
  ]);
  assert.equal(stepCallsGitHub({ run: "node scripts/no-child.mjs" }), false);
  assert.equal(stepCallsGitHub({ run: "node scripts/missing.mjs" }), false);
});

test("gaps() reports each uncovered job by file and id", () => {
  const workflows = {
    "a.yml": {
      jobs: {
        ok: { steps: [WRAPPED, LOG] },
        bare: { env, steps: [BARE, LOG] },
        split: { steps: [WRAPPED, BARE, LOG] },
        nolog: { steps: [WRAPPED] },
        quiet: { steps: [{ run: "npm test" }] },
      },
    },
    "b.yml": {
      jobs: { script: { steps: [{ run: "bash .base/scripts/bare.sh" }, LOG] } },
    },
  };
  assert.deepEqual(fixture.gaps(workflows), [
    'a.yml:bare: step "Bare" calls gh without api_budget_wrap_gh',
    'a.yml:split: step "Bare" calls gh without api_budget_wrap_gh',
    "a.yml:nolog: no job-end log-api-budget step",
    "b.yml:script: scripts/bare.sh does not wrap its gh calls",
  ]);
});

test("missingSetup() names each step that loads the library before setup-api-budget runs", () => {
  const REPORT = { ...SETUP, if: "always()", with: { mode: "report" } };
  const nested = {
    ...files,
    "scripts/outer.sh": 'bash "$SCRIPT_DIR/wraps.sh"\n',
    "scripts/mentions.sh": `# reads ${WRAPPER}\necho x\n`,
    ".github/capabilities/runner.ts": 'runner("scripts/outer.sh", []);\n',
    ".github/scripts/pr-merge/merge-holds.mjs": `export const PATHS = ["${WRAPPER}"];\n`,
    ".github/actions/bare/action.yml":
      "runs:\n  steps:\n    - name: Inner\n      run: bash scripts/outer.sh\n",
    ".github/actions/ready/action.yml": `runs:\n  steps:\n    - uses: ${SETUP.uses}\n    - name: Inner\n      run: bash scripts/outer.sh\n`,
    ".github/actions/own-script/action.yml":
      'runs:\n  steps:\n    - name: Own\n      run: bash "$GITHUB_ACTION_PATH/run.sh"\n',
    ".github/actions/own-script/run.sh": "bash scripts/outer.sh\n",
    "scripts/calls.py": '"""Runs a script."""\nsubprocess.run(["bash", "scripts/wraps.sh"])\n',
    ...Object.fromEntries(CALLERS_IN_PLUGINS.map((path) => [path, ""])),
    "scripts/describes.py": 'def f():\n    """Does what\n    scripts/wraps.sh does."""\n',
  };
  const jobs = lateLoads(detectorOf(nested));
  const loading = { name: "Load", run: "node .base/.github/capabilities/runner.ts" };
  assert.deepEqual(jobs([loading]), ['a.yml:j: "Load"']);
  assert.deepEqual(jobs([loading, SETUP]), ['a.yml:j: "Load"']);
  assert.deepEqual(jobs([loading, REPORT]), ['a.yml:j: "Load"']);
  assert.deepEqual(jobs([SETUP, loading, REPORT]), []);
  assert.deepEqual(jobs([{ name: "Inline", run: `. .base/${WRAPPER} && gh api x` }]), [
    'a.yml:j: "Inline"',
  ]);
  assert.deepEqual(
    jobs([{ name: "Env", env: { S: ".base/scripts/wraps.sh" }, run: 'bash "$S"' }]),
    ['a.yml:j: "Env"'],
  );
  assert.deepEqual(jobs([{ uses: "$/.github/actions/bare" }]), ['a.yml:j: "Inner"']);
  assert.deepEqual(jobs([{ uses: "$/.github/actions/ready" }, loading]), []);
  assert.deepEqual(
    jobs([
      { run: "bash scripts/mentions.sh" },
      { run: "node .github/scripts/pr-merge/merge-holds.mjs" },
    ]),
    [],
  );
  assert.deepEqual(jobs([{ uses: "$/.github/actions/own-script" }]), ['a.yml:j: "Own"']);
  assert.deepEqual(jobs([{ name: "Python", run: "python3 scripts/calls.py" }]), [
    'a.yml:j: "Python"',
  ]);
  assert.deepEqual(
    jobs([{ name: "Moved", "working-directory": "scripts", run: "bash ./wraps.sh" }]),
    ['a.yml:j: "Moved"'],
  );
  assert.deepEqual(
    jobs([{ name: "Moved", "working-directory": ".base/scripts", run: "bash wraps.sh" }]),
    ['a.yml:j: "Moved"'],
  );
  assert.deepEqual(jobs([{ run: "python3 scripts/describes.py" }]), []);
  for (const caller of CALLERS_IN_PLUGINS) {
    assert.deepEqual(jobs([{ name: "Plugin", run: `bash .base/${caller} x` }]), [
      'a.yml:j: "Plugin"',
    ]);
  }
  assert.deepEqual(
    jobs([{ name: "Direct", run: '. "${API_BUDGET_SCRIPT%/*}/api-budget.bash" && gh api x' }]),
    ['a.yml:j: "Direct"'],
  );
  const suites = {
    name: "Suites",
    run: "node .github/capabilities/pr-checks/run-bash-partition.ts",
  };
  assert.deepEqual(jobs([suites]), ['a.yml:j: "Suites"']);
  assert.deepEqual(jobs([SETUP, suites]), []);
});

test("missingSetup() counts a conditional setup only for a step under the same conditions", () => {
  const nested = {
    ...files,
    ".github/actions/ready/action.yml": `runs:\n  steps:\n    - uses: ${SETUP.uses}\n    - name: Inner\n      run: bash scripts/wraps.sh\n`,
  };
  const jobs = lateLoads(detectorOf(nested));
  const loading = { name: "Load", run: "bash scripts/wraps.sh" };
  const ready = { uses: "$/.github/actions/ready" };
  const scheduled = "github.event_name == 'schedule'";
  const unguarded = ['a.yml:j: "Load"'];
  assert.deepEqual(jobs([{ ...SETUP, if: "false" }, loading]), unguarded);
  assert.deepEqual(jobs([{ ...SETUP, if: false }, loading]), unguarded);
  assert.deepEqual(jobs([{ ...SETUP, if: scheduled }, loading]), unguarded);
  assert.deepEqual(jobs([{ ...ready, if: scheduled }, loading]), unguarded);
  assert.deepEqual(jobs([{ ...ready, if: scheduled }]), []);
  assert.deepEqual(
    jobs([
      { ...SETUP, if: scheduled },
      { ...loading, if: `\${{ ${scheduled} }}` },
    ]),
    [],
  );
  assert.deepEqual(
    jobs([
      { ...SETUP, if: scheduled },
      { ...loading, if: `${scheduled} && !cancelled()` },
    ]),
    [],
  );
  assert.deepEqual(
    jobs([
      { ...SETUP, if: scheduled },
      { ...loading, if: `${scheduled} || failure()` },
    ]),
    unguarded,
  );
  for (const always of ["always()", "!cancelled()", "${{ !cancelled() }}", true]) {
    assert.deepEqual(jobs([{ ...SETUP, if: always }, loading]), [], String(always));
  }
});

test("missingSetup() counts a setup that a failed step skips only for a step that is skipped too", () => {
  const { uses } = SETUP;
  const jobs = lateLoads(fixture);
  const checkout = { uses: "actions/checkout@v7" };
  const mayFail = { run: "npm test" };
  const loading = { name: "Load", run: "bash scripts/wraps.sh" };
  for (const condition of ["always()", "!cancelled()", "failure()", "${{ failure() }}"]) {
    const afterFailure = { ...loading, if: condition };
    assert.deepEqual(jobs([mayFail, { uses }, afterFailure]), ['a.yml:j: "Load"'], condition);
    assert.deepEqual(
      jobs([mayFail, { uses, if: "success()" }, afterFailure]),
      ['a.yml:j: "Load"'],
      condition,
    );
    assert.deepEqual(jobs([checkout, { uses }, mayFail, afterFailure]), [], condition);
    assert.deepEqual(jobs([mayFail, { uses, if: "!cancelled()" }, afterFailure]), [], condition);
  }
  assert.deepEqual(jobs([mayFail, { uses }, loading]), []);
});
