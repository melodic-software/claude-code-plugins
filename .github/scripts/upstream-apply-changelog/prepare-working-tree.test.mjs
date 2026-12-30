// test-scope: .github/scripts/upstream-apply-changelog/prepare-working-tree.sh plugins/harness-ops/skills/changelog/**
import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { cpSync, existsSync, mkdirSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { repoPath } from "../lib/github-repo-root.mjs";
import { tempDir } from "../lib/github-test-helpers.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const SCRIPT = repoPath(".github/scripts/upstream-apply-changelog/prepare-working-tree.sh");
const SKILL = "plugins/harness-ops/skills/changelog";

test("the prompt gives a value for every variable of the changelog skill and names only files that the copy holds", (t) => {
  const dir = tempDir("uac-prepare-");
  const [stage, checkout] = [join(dir, "stage"), join(dir, "checkout")];
  cpSync(repoPath(SKILL), join(stage, SKILL), { recursive: true });
  mkdirSync(checkout);
  spawnSync("git", ["init", "--quiet", checkout]);
  t.after(() => spawnSync("chmod", ["-R", "u+w", checkout]));

  const run = spawnSync("bash", [SCRIPT], {
    cwd: checkout,
    env: {
      ...process.env,
      MODEL: "m",
      RELEASE: "2.1.300",
      STAGE: stage,
      RUNNER_TEMP: dir,
    },
    encoding: "utf8",
  });
  assert.equal(run.status, 0, run.stderr);
  const prompt = readFileSync(join(dir, "upstream-apply-changelog-prompt.md"), "utf8");

  const named = prompt.match(/\/\S+\.(?:md|sh)\b/g);
  assert.ok(named.length > 0);
  for (const file of named) assert.ok(existsSync(file), file);

  const instructions = ["SKILL.md", "context/ci-mode.md"]
    .map((file) => readFileSync(join(stage, SKILL, file), "utf8"))
    .join("\n");
  const variables = new Set(instructions.match(/\$(?:ARGUMENTS\b|\{CLAUDE_[A-Z_]+\})/g));
  assert.ok(variables.size > 0);
  for (const variable of variables)
    assert.ok(prompt.includes(`\`${variable}\` stands for `), variable);
});
