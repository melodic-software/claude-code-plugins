// test-scope: tsconfig.json shared-files.json .github/package.json lib/package.json scripts/package.json .github/actions/*/package.json .github/scripts/*/package.json lib/cdn-pins/package.json scripts/ci-deps/package.json scripts/plugin-bundles/package.json scripts/lane-transcripts/package.json .github/scripts/lib/github-repo-root.mjs .github/scripts/lib/github-test-helpers.mjs lib/test-tmp.mjs
import assert from "node:assert/strict";
import { execFileSync, spawnSync } from "node:child_process";
import { cpSync, mkdirSync, symlinkSync, writeFileSync } from "node:fs";
import path from "node:path";
import { test } from "node:test";

import { REPO_ROOT } from "../../scripts/lib/github-repo-root.mjs";
import { tempDir } from "../../scripts/lib/github-test-helpers.mjs";

process.env.GIT_CONFIG_GLOBAL ??= "/dev/null";
process.env.GIT_CONFIG_NOSYSTEM = "1";

const TREES = [".github", "lib", "scripts"];
const EXTENSIONS = ["ts", "mts", "cts"];

function trackedPackageFolders(): string[] {
  return execFileSync("git", ["ls-files", "--", ...TREES], { cwd: REPO_ROOT, encoding: "utf8" })
    .split("\n")
    .filter((file) => path.basename(file) === "package.json")
    .map((file) => path.dirname(file));
}

function plant(root: string, file: string, source: string): string {
  mkdirSync(path.join(root, path.dirname(file)), { recursive: true });
  writeFileSync(path.join(root, file), source);
  return file;
}

test("the root type check accepts an ES module in every package folder and rejects a type error in every tree", () => {
  const root = tempDir("root-tsconfig-");
  const packageFolders = trackedPackageFolders();
  const base = ".shared-files/standards/components/tsconfig/tsconfig.json";
  const config = ["tsconfig.json", base, "package.json"];
  for (const file of [...config, ...packageFolders.map((folder) => `${folder}/package.json`)]) {
    cpSync(path.join(REPO_ROOT, file), path.join(root, file));
  }
  symlinkSync(path.join(REPO_ROOT, "node_modules"), path.join(root, "node_modules"), "junction");

  for (const folder of new Set([...TREES, ...packageFolders])) {
    plant(root, `${folder}/planted/valid.ts`, "export const count: number = 1;\n");
  }
  const invalid = TREES.flatMap((tree) =>
    EXTENSIONS.map((extension) =>
      plant(
        root,
        `${tree}/planted/invalid.${extension}`,
        '({ count: "one" }) satisfies { count: number };\n',
      ),
    ),
  );

  const tsc = path.join(root, "node_modules/typescript/bin/tsc");
  const run = spawnSync(
    process.execPath,
    [tsc, "--noEmit", "--pretty", "false", "-p", "tsconfig.json"],
    {
      cwd: root,
      encoding: "utf8",
    },
  );
  const reported = run.stdout.split("\n").filter((line) => line.includes("error TS"));

  assert.deepEqual(
    reported.map((line) => line.replace(/\(\d+,\d+\): error (TS\d+):.*/, " $1")).sort(),
    invalid.map((file) => `${file} TS2322`).sort(),
    `${run.stdout}${run.stderr}
A valid.ts with TS1287: set "type": "module" in the nearest package.json.
An invalid file without TS2322: add its tree and extension to "include" in tsconfig.json.
Excluding a folder or changing this test is not a fix.`,
  );
});
