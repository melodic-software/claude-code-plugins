import { createRequire } from "node:module";
import path from "node:path";
import { pathToFileURL } from "node:url";
import { REPO_ROOT, repoPath } from "./github-repo-root.mjs";

export const REPO_ROOT_URL = pathToFileURL(`${REPO_ROOT}${path.sep}`);
export const repoUrl = (relPath) => new URL(relPath, REPO_ROOT_URL);
export const ciDepsRequire = () => createRequire(repoPath("scripts/ci-deps/package.json"));
export const { tempDir } = await import(pathToFileURL(repoPath("lib/test-tmp.mjs")).href);
