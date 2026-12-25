import { execFileSync } from "node:child_process";
import { existsSync } from "node:fs";
import { createRequire } from "node:module";
import path from "node:path";
import { pathToFileURL } from "node:url";

import { REPO_ROOT, repoPath } from "./github-repo-root.mjs";

export function resolveCiDepsPackageJson(repoRoot = REPO_ROOT) {
  const localPkg = path.join(repoRoot, "scripts", "ci-deps", "package.json");
  if (existsSync(path.join(repoRoot, "scripts", "ci-deps", "node_modules"))) {
    return localPkg;
  }
  try {
    const commonDir = execFileSync(
      "git",
      ["-C", repoRoot, "rev-parse", "--path-format=absolute", "--git-common-dir"],
      { encoding: "utf8", stdio: ["ignore", "pipe", "ignore"] },
    ).trim();
    if (path.basename(commonDir) === ".git") {
      const mainRoot = path.dirname(commonDir);
      const mainDeps = path.join(mainRoot, "scripts", "ci-deps", "node_modules");
      const mainPkg = path.join(mainRoot, "scripts", "ci-deps", "package.json");
      if (existsSync(mainDeps) && existsSync(mainPkg)) {
        return mainPkg;
      }
    }
  } catch {
    return localPkg;
  }
  return localPkg;
}

export const REPO_ROOT_URL = pathToFileURL(`${REPO_ROOT}${path.sep}`);
export const repoUrl = (relPath) => new URL(relPath, REPO_ROOT_URL);
export const ciDepsRequire = () => createRequire(resolveCiDepsPackageJson());
export const droppedSocket = (cause = {}) =>
  Object.assign(new TypeError("fetch failed"), { cause: { code: "ECONNRESET", ...cause } });
export const { tempDir } = await import(pathToFileURL(repoPath("lib/test-tmp.mjs")).href);
