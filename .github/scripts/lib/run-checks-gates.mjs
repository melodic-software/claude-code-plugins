import { readFileSync } from "node:fs";

import { importAtPin } from "./ci-workflows-at-pin.mjs";
import { repoPath } from "./github-repo-root.mjs";

const RESOLVER = ".github/actions/resolve-run-checks-options/resolve.ts";
const RUN_CHECKS_REF_RE = /run-checks\.yml@(main|v1|[0-9a-f]{40})/u;
const OPTIONS_OF_CHECKS = new Set([
  "biome-include-plugins",
  "needs-standards",
  "repo-code-needs-standards",
]);

const workflow = readFileSync(repoPath(".github/workflows/_pr-run-checks.yml"), "utf8");
const ref = RUN_CHECKS_REF_RE.exec(workflow)?.[1];
if (!ref) {
  throw new Error(".github/workflows/_pr-run-checks.yml has no recognized run-checks.yml ref");
}
const { resolveRunChecks } = await importAtPin(ref, RESOLVER);
const { outputs } = resolveRunChecks({ rootDir: repoPath(".") });
const gates = Object.keys(outputs).filter(
  (name) => outputs[name] === "true" && !OPTIONS_OF_CHECKS.has(name),
);
process.stdout.write(`${gates.join("\n")}\n`);
