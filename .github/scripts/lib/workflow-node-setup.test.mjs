// test-scope: .github/workflows/*.yml .github/actions/**/action.yml .github/scripts/**/*.sh scripts/*.sh scripts/ci-deps/package.json
import assert from "node:assert/strict";
import { existsSync, mkdirSync, readdirSync, readFileSync, writeFileSync } from "node:fs";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { ciDepsRequire, REPO_ROOT_URL, tempDir } from "./github-test-helpers.mjs";

const { parse } = ciDepsRequire()("yaml");
const ROOT = fileURLToPath(REPO_ROOT_URL);
const WORKFLOWS = ".github/workflows";
const PREPARE = "scripts/prepare-shared-files.sh";
const SETS_UP_NODE = /\/setup-pinned-node@|^actions\/setup-node@/;
const LOCAL_ACTION = /^(?:\$\/|\.\/(?:\.base\/)?)(\.github\/actions\/[^@]+)$/;
const COMMENT_LINE = /^\s*#.*$/gm;
const CALLED_SCRIPT =
  /(?:^|[|&;(!]|\b(?:bash|sh|if|then|do)\b|(?<!\S)\.)[ \t]*"?((?:\$SCRIPT_DIR|\$SELF_DIR|(?:\.github\/)?scripts)\/[\w./-]+\.sh)\b(?=(?<options>[^\n]*))/gm;
const RUNS_NO_HOOK = /^"? --scope-only\b/;

const scriptsIn = (text, folder) =>
  [...text.replace(COMMENT_LINE, "").matchAll(CALLED_SCRIPT)]
    .filter(({ groups }) => !RUNS_NO_HOOK.test(groups.options))
    .map(([, path]) => path.replace(/^\$(?:SCRIPT|SELF)_DIR/, folder));

function preparesSharedFiles(root, script, seen = new Set()) {
  if (script === PREPARE) return true;
  if (seen.has(script) || !existsSync(join(root, script))) return false;
  seen.add(script);
  const text = readFileSync(join(root, script), "utf8");
  return scriptsIn(text, dirname(script)).some((next) => preparesSharedFiles(root, next, seen));
}

function stepsOf(root, steps = []) {
  return steps.flatMap((step) => {
    if (step.parallel) return stepsOf(root, step.parallel);
    const action = LOCAL_ACTION.exec(step.uses ?? "")?.[1];
    if (!action) return [step];
    const file = join(root, action, "action.yml");
    return stepsOf(root, parse(readFileSync(file, "utf8")).runs.steps);
  });
}

function jobsWithoutNode(root) {
  return readdirSync(join(root, WORKFLOWS))
    .filter((file) => /\.ya?ml$/.test(file))
    .flatMap((file) => {
      const { jobs = {} } = parse(readFileSync(join(root, WORKFLOWS, file), "utf8"));
      return Object.entries(jobs).flatMap(([id, job]) => {
        const steps = stepsOf(root, job.steps);
        const setUp = steps.findIndex(({ uses }) => SETS_UP_NODE.test(uses ?? ""));
        return steps
          .slice(0, setUp === -1 ? undefined : setUp)
          .flatMap(({ run }) => scriptsIn(run ?? "", "scripts"))
          .filter((script) => preparesSharedFiles(root, script))
          .map((script) => `${file} ${id}: ${script}`);
      });
    });
}

test("each job sets up Node before a script that prepares the shared plugin files", () => {
  assert.deepEqual(
    jobsWithoutNode(ROOT),
    [],
    "set up the Node of .node-version before the step: a runner image can have an older one",
  );
});

test("a script that prepares them is found through an action and other scripts", () => {
  const root = tempDir("workflow-node-setup-");
  const put = (path, text) => {
    mkdirSync(dirname(join(root, path)), { recursive: true });
    writeFileSync(join(root, path), text);
  };
  put("scripts/outer.sh", "# comment\nbash scripts/inner.sh\n");
  put("scripts/inner.sh", 'sh "$SCRIPT_DIR/prepare-shared-files.sh"\n');
  put("scripts/help.sh", "echo 'create it with scripts/inner.sh'\n");
  put(
    ".github/actions/check/action.yml",
    "runs: { using: composite, steps: [{ run: scripts/outer.sh }] }",
  );
  const node = "{ uses: owner/repo/setup-pinned-node@main }";
  const check = "{ uses: $/.github/actions/check }";
  put(
    `${WORKFLOWS}/sample.yml`,
    `jobs:
  bare: { steps: [${check}] }
  late: { steps: [${check}, ${node}] }
  ready: { steps: [${node}, ${check}] }
  help: { steps: [{ run: scripts/help.sh }] }
  scope: { steps: [{ run: scripts/outer.sh --scope-only }] }
`,
  );
  assert.deepEqual(jobsWithoutNode(root), [
    "sample.yml bare: scripts/outer.sh",
    "sample.yml late: scripts/outer.sh",
  ]);
});
