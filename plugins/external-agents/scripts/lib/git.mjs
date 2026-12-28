import { spawnSync } from "node:child_process";
import { dirname } from "node:path";
import { fileURLToPath } from "node:url";

const OUTSIDE_WORKSPACE = dirname(fileURLToPath(import.meta.url));
const REPOSITORY_OVERRIDES = [
  "GIT_DIR",
  "GIT_WORK_TREE",
  "GIT_INDEX_FILE",
  "GIT_OBJECT_DIRECTORY",
  "GIT_ALTERNATE_OBJECT_DIRECTORIES",
  "GIT_COMMON_DIR",
  "GIT_PREFIX",
];
const ISOLATION = [
  "-c",
  "core.fsmonitor=false",
  "-c",
  "core.hooksPath=/dev/null",
  "--no-optional-locks",
  "--literal-pathspecs",
];

export function withoutRepositoryOverrides(env = process.env) {
  const kept = { ...env };
  for (const name of REPOSITORY_OVERRIDES) delete kept[name];
  return kept;
}

export const runGit = (dir, args, options = {}) =>
  spawnSync("git", ["-C", dir, ...ISOLATION, ...args], {
    cwd: OUTSIDE_WORKSPACE,
    env: withoutRepositoryOverrides(),
    encoding: "utf8",
    windowsHide: true,
    ...options,
  });

export function gitOutput(dir, args, options) {
  const { status, stdout } = runGit(dir, args, options);
  return status === 0 ? stdout : null;
}
