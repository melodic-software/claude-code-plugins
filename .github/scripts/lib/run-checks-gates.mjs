import { readFileSync } from "node:fs";

import { importAtPin, lockedCommit } from "./ci-workflows-at-pin.mjs";
import { repoPath } from "./github-repo-root.mjs";

const RESOLVER = ".github/actions/resolve-run-checks-options/resolve.ts";
const OPTIONS_OF_CHECKS = new Set([
  "biome-include-plugins",
  "needs-standards",
  "repo-code-needs-standards",
]);

const commit = lockedCommit(readFileSync(repoPath(".github/workflows/actions.lock"), "utf8"));
const { resolveRunChecks } = await importAtPin(commit, RESOLVER);
const { outputs } = resolveRunChecks({ rootDir: repoPath(".") });
const gates = Object.keys(outputs).filter(
  (name) => outputs[name] === "true" && !OPTIONS_OF_CHECKS.has(name),
);
process.stdout.write(`${gates.join("\n")}\n`);
