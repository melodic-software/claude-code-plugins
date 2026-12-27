import assert from "node:assert/strict";
import { execFileSync } from "node:child_process";
import { mkdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { test } from "node:test";

import { REPO_ROOT } from "../lib/repo-root.mjs";
import { tempDir } from "../lib/test-tmp.mjs";
import { evaluateBannedSuffixes, main, matchBannedSuffix } from "./check-banned-suffixes.mjs";

process.env.GIT_CONFIG_GLOBAL = process.env.GIT_CONFIG_GLOBAL || "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

function makeGitRepo(files) {
  const dir = tempDir("banned-suffix-");
  execFileSync("git", ["-C", dir, "init", "-q", "-b", "main"]);
  for (const [rel, content] of Object.entries(files)) {
    const full = join(dir, rel);
    mkdirSync(join(full, ".."), { recursive: true });
    writeFileSync(full, content);
  }
  execFileSync("git", ["-C", dir, "add", "."]);
  return dir;
}

test("matchBannedSuffix identifies banned noise words and ignores tests/fixtures/vendor", () => {
  assert.equal(matchBannedSuffix("plugins/demo/lib/foo_utils.py"), "utils");
  assert.equal(matchBannedSuffix("plugins/demo/lib/bar-helper.mjs"), "helper");
  assert.equal(matchBannedSuffix("plugins/demo/lib/registry_manager.py"), "manager");
  assert.equal(matchBannedSuffix("plugins/demo/lib/cli_handlers.py"), "handlers");
  assert.equal(matchBannedSuffix("plugins/demo/lib/common.sh"), "common");
  assert.equal(matchBannedSuffix("plugins/demo/lib/domain-model.mjs"), null);
  assert.equal(matchBannedSuffix("plugins/demo/lib/foo-test-helpers.sh"), null);
  assert.equal(matchBannedSuffix("plugins/demo/lib/foo_utils.test.mjs"), null);
  assert.equal(matchBannedSuffix("plugins/demo/fixtures/sample-utils.js"), null);
  assert.equal(matchBannedSuffix("plugins/demo/vendor/third-party/utils.js"), null);
  assert.equal(matchBannedSuffix("plugins/demo/evals/case/utils.sh"), null);
  assert.equal(matchBannedSuffix("plugins/evals/scripts/case_utils.py"), "utils");
});

test("evaluateBannedSuffixes fails on new banned-suffix files and stale baseline entries", () => {
  const repo = makeGitRepo({
    "scripts/banned-suffix-baseline.txt":
      "plugins/demo/lib/legacy-common.sh\nplugins/demo/lib/gone_util.py\n",
    "plugins/demo/lib/legacy-common.sh": "#!/usr/bin/env bash\n",
    "plugins/demo/lib/new_helper.py": "x = 1\n",
    "plugins/demo/lib/clean_parser.py": "x = 1\n",
  });
  try {
    const res = evaluateBannedSuffixes({
      rootDir: repo,
      baselinePath: join(repo, "scripts/banned-suffix-baseline.txt"),
    });
    assert.equal(res.ok, false);
    assert.deepEqual(res.violations, [
      { path: "plugins/demo/lib/new_helper.py", suffix: "helper" },
    ]);
    assert.deepEqual(res.stale, ["plugins/demo/lib/gone_util.py"]);
  } finally {
    rmSync(repo, { recursive: true, force: true });
  }
});

test("main passes when all banned-suffix files are cleanly baselined with no stale entries", () => {
  const repo = makeGitRepo({
    "scripts/banned-suffix-baseline.txt": "plugins/demo/lib/legacy-common.sh\n",
    "plugins/demo/lib/legacy-common.sh": "#!/usr/bin/env bash\n",
    "plugins/demo/lib/domain.mjs": "export const ok = true;\n",
  });
  try {
    let out = "";
    let err = "";
    const rc = main(["--root", repo, "--check"], {
      stdout: { write: (s) => (out += s) },
      stderr: { write: (s) => (err += s) },
    });
    assert.equal(rc, 0, err);
    assert.match(out, /0 new banned-suffix files \(1 legacy baselined\)/);
  } finally {
    rmSync(repo, { recursive: true, force: true });
  }
});

test("live repository passes check-banned-suffixes against its committed baseline", () => {
  let out = "";
  let err = "";
  const rc = main(["--root", REPO_ROOT, "--check"], {
    stdout: { write: (s) => (out += s) },
    stderr: { write: (s) => (err += s) },
  });
  assert.equal(rc, 0, err);
  assert.match(out, /0 new banned-suffix files/);
});
