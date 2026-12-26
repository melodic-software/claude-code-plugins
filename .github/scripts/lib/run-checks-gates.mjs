import { readFileSync } from "node:fs";

import { lockedCommit } from "./api-budget-library.mjs";
import { importAtPin } from "./ci-workflows-at-pin.mjs";
import { repoPath } from "./github-repo-root.mjs";

const RESOLVER = ".github/actions/resolve-run-checks-options/resolve.ts";
const RESOLVER_SOURCES = [
  "package.json",
  "packages/automation-core",
  ".github/actions",
  ".github/scripts",
];
const OPTIONS_OF_CHECKS = new Set([
  "biome-include-plugins",
  "needs-standards",
  "repo-code-needs-standards",
]);

const commit = lockedCommit(readFileSync(repoPath(".github/workflows/actions.lock"), "utf8"));
const { resolveRunChecks } = await importAtPin(commit, RESOLVER, RESOLVER_SOURCES);
const { outputs } = resolveRunChecks({ rootDir: repoPath(".") });
const gates = Object.keys(outputs).filter(
  (name) => outputs[name] === "true" && !OPTIONS_OF_CHECKS.has(name),
);
console.log(gates.join("\n"));
