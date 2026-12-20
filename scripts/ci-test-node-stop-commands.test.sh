#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml .github/actions/pr-require-checks/select-tests/action.yml .github/actions/pr-require-checks/test-bash/action.yml .github/actions/pr-require-checks/test-python/action.yml .github/actions/pr-require-checks/test-node/action.yml .github/capabilities/pr-checks/run-outside-node-packages.ts .github/capabilities/pr-checks/resolve-leg-flags.ts .github/capabilities/pr-checks/install-leg-toolchains.ts
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/pr-require-checks.yml"
SELECT_WF="$ROOT/.github/actions/pr-require-checks/select-tests/action.yml"
BASH_WF="$ROOT/.github/actions/pr-require-checks/test-bash/action.yml"
PYTHON_WF="$ROOT/.github/actions/pr-require-checks/test-python/action.yml"
NODE_WF="$ROOT/.github/actions/pr-require-checks/test-node/action.yml"
OUTSIDE_SCRIPT="$ROOT/.github/capabilities/pr-checks/run-outside-node-packages.ts"
FLAGS_SCRIPT="$ROOT/.github/capabilities/pr-checks/resolve-leg-flags.ts"
TOOLCHAINS_SCRIPT="$ROOT/.github/capabilities/pr-checks/install-leg-toolchains.ts"

# shellcheck source=lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

if out=$(
  node - "$NODE_WF" "$OUTSIDE_SCRIPT" 'Test the other Node packages' 'scripts/run-outside-node-suites.sh' <<'JS' 2>&1
const fs = require("node:fs");
const [nodeWf, scriptPath, stepName, command] = process.argv.slice(2);
const wf = fs.readFileSync(nodeWf, "utf8");
const m = new RegExp(`- name: ${stepName}\\n(?:\\s+shell:\\s*bash\\n)?\\s+run:\\s*([^\\n]+)`).exec(wf); // portability-ok: JS RegExp inside node heredoc, not grep/sed
if (!m) {
  console.error(`no test-node step named ${stepName}`);
  process.exit(1);
}
if (!m[1].includes("node .github/capabilities/pr-checks/run-outside-node-packages.ts")) {
  console.error(`unexpected run command: ${m[1]}`);
  process.exit(1);
}
const body = fs.readFileSync(scriptPath, "utf8");
const token = body.indexOf('randomBytes(16).toString("hex")');
const stop = body.indexOf("::stop-commands::${token}");
const call = body.indexOf(command);
const spawn = body.indexOf('spawnSync("bash", [runnerScript');
const resume = body.indexOf("::${token}::");
if (!(token >= 0 && stop >= 0 && call >= 0 && spawn >= 0 && resume >= 0 && stop < spawn && spawn < resume)) {
  console.error(`missing stop-commands guard in ${scriptPath}: ${token} ${stop} ${call} ${spawn} ${resume}`);
  process.exit(1);
}
if (body.slice(stop, resume).includes("::error")) {
  console.error("an ::error line sits inside the stop-commands block");
  process.exit(1);
}
JS
); then
  ok "Test the other Node packages runs its suite with workflow commands stopped"
else
  bad "Test the other Node packages runs its suite with workflow commands stopped" "$out"
fi

if out=$(
  node - "$WORKFLOW" "$SELECT_WF" "$BASH_WF" "$PYTHON_WF" "$FLAGS_SCRIPT" "$TOOLCHAINS_SCRIPT" <<'JS' 2>&1
const fs = require("node:fs");
const [mainWf, selectWf, bashWf, pythonWf, flagsScript, toolchainsScript] = process.argv.slice(2);
const main = fs.readFileSync(mainWf, "utf8");
const sel = fs.readFileSync(selectWf, "utf8");
const bashText = fs.readFileSync(bashWf, "utf8");
const pyText = fs.readFileSync(pythonWf, "utf8");
const flagsText = fs.readFileSync(flagsScript, "utf8");
const toolchainsText = fs.readFileSync(toolchainsScript, "utf8");

const errors = [];
if (!sel.includes("playwright_cache_key:")) {
  errors.push("select-tests has no playwright_cache_key output");
}
const callerEntry = "playwright-cache-key: ${{ needs.select-tests.outputs.playwright_cache_key }}";
for (const job of ["test-bash", "test-python"]) {
  const m = new RegExp(`\\n  ${job}:\\n([\\s\\S]*?)(?=\\n  [a-z0-9-]+:\\n|$)`).exec(main); // portability-ok: JS RegExp inside node heredoc, not grep/sed
  if (!m || !m[1].includes(callerEntry)) {
    errors.push(`${job} caller does not pass ${callerEntry}`);
  }
}
for (const [label, text, lane] of [
  ["test-bash", bashText, "bash"],
  ["test-python", pyText, "python"],
]) {
  const jobBlock = new RegExp(`\\n  ${label}:\\n([\\s\\S]*?)(?=\\n  [a-z0-9-]+:\\n|$)`).exec(main)?.[1] ?? "";
  if (!jobBlock.includes("BROWSER_CACHE_KEY: ${{ needs.select-tests.outputs.playwright_cache_key }}")) {
    errors.push(`${label} does not bind BROWSER_CACHE_KEY to needs.select-tests.outputs.playwright_cache_key`);
  }
  if (!text.includes("key: ${{ env.BROWSER_CACHE_KEY }}")) {
    errors.push(`${label} does not restore Playwright under env.BROWSER_CACHE_KEY`);
  }
  if (
    !text.includes("id: toolchains") ||
    !text.includes(`node .github/capabilities/pr-checks/install-leg-toolchains.ts ${lane}`)
  ) {
    errors.push(`${label} install step does not run install-leg-toolchains.ts ${lane}`);
  }
  if (
    !text.includes(
      "if: github.ref == 'refs/heads/main' && steps.playwright_cache.outputs.cache-hit != 'true' && steps.toolchains.outputs.browser_downloaded == 'true'",
    )
  ) {
    errors.push(`${label} save does not run only on main after a download`);
  }
  if (!text.includes("key: ${{ steps.playwright_cache.outputs.cache-primary-key }}")) {
    errors.push(`${label} save does not reuse restore's primary key`);
  }
}
if (!toolchainsText.includes('browser_downloaded=true')) {
  errors.push("install-leg-toolchains.ts does not write browser_downloaded=true");
}
if (!bashText.includes("if: steps.leg_flags.outputs.needs_playwright == 'true'")) {
  errors.push("test-bash restore does not gate on steps.leg_flags.outputs.needs_playwright == 'true'");
}
for (const need of ["browser", "animation"]) {
  if (!flagsText.includes(`"${need}"`)) {
    errors.push(`resolve-leg-flags.ts does not check ${need} for needs_playwright`);
  }
}
if (errors.length > 0) {
  console.error(errors.join("\n"));
  process.exit(1);
}
JS
); then
  ok "test-bash and test-python cache Chromium under one key, saved only on main after a download"
else
  bad "test-bash and test-python cache Chromium under one key, saved only on main after a download" "$out"
fi

test_harness::report
