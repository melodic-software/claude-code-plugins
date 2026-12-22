#!/usr/bin/env bash
# test-scope: .github/workflows/pr-require-checks.yml .github/actions/pr-require-checks/*/action.yml .github/actions/setup-ci-tools-cache/action.yml .github/actions/post-merge-warm-caches/action.yml .github/capabilities/pr-checks/run-outside-node-packages.ts .github/capabilities/pr-checks/resolve-partition-flags.ts .github/capabilities/pr-checks/install-partition-toolchains.ts
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
WORKFLOW="$ROOT/.github/workflows/pr-require-checks.yml"
ACTIONS_DIR="$ROOT/.github/actions/pr-require-checks"
SELECT_WF="$ACTIONS_DIR/select-tests/action.yml"
BASH_WF="$ACTIONS_DIR/test-bash/action.yml"
PYTHON_WF="$ACTIONS_DIR/test-python/action.yml"
NODE_WF="$ACTIONS_DIR/test-node/action.yml"
VERIFY_WF="$ACTIONS_DIR/verify-scope/action.yml"
CI_TOOLS_CACHE_WF="$ROOT/.github/actions/setup-ci-tools-cache/action.yml"
WARM_CACHES_WF="$ROOT/.github/actions/post-merge-warm-caches/action.yml"
OUTSIDE_SCRIPT="$ROOT/.github/capabilities/pr-checks/run-outside-node-packages.ts"
FLAGS_SCRIPT="$ROOT/.github/capabilities/pr-checks/resolve-partition-flags.ts"
TOOLCHAINS_SCRIPT="$ROOT/.github/capabilities/pr-checks/install-partition-toolchains.ts"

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
const spawn = body.indexOf("runScript(runnerScript");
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
for (const [label, text, lane] of [
  ["test-bash", bashText, "bash"],
  ["test-python", pyText, "python"],
]) {
  const jobBlock = new RegExp(`\\n  ${label}:\\n([\\s\\S]*?)(?=\\n  [a-z0-9-]+:\\n|$)`).exec(main)?.[1] ?? ""; // portability-ok: JS RegExp inside node heredoc, not grep/sed
  if (!jobBlock.includes("BROWSER_CACHE_KEY: ${{ needs.select-tests.outputs.playwright_cache_key }}")) {
    errors.push(`${label} does not bind BROWSER_CACHE_KEY to needs.select-tests.outputs.playwright_cache_key`);
  }
  if (!text.includes("key: ${{ env.BROWSER_CACHE_KEY }}-${{ runner.arch }}")) {
    errors.push(`${label} does not restore Playwright under env.BROWSER_CACHE_KEY with runner.arch`);
  }
  if (
    !text.includes("id: toolchains") ||
    !text.includes(`node .github/capabilities/pr-checks/install-partition-toolchains.ts ${lane}`)
  ) {
    errors.push(`${label} install step does not run install-partition-toolchains.ts ${lane}`);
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
if (!toolchainsText.includes('browser_downloaded: "true"')) {
  errors.push('install-partition-toolchains.ts does not set browser_downloaded: "true" via setOutputs');
}
if (!bashText.includes("if: steps.partition_flags.outputs.needs_playwright == 'true'")) {
  errors.push("test-bash restore does not gate on steps.partition_flags.outputs.needs_playwright == 'true'");
}
for (const need of ["browser", "animation"]) {
  if (!flagsText.includes(`"${need}"`)) {
    errors.push(`resolve-partition-flags.ts does not check ${need} for needs_playwright`);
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

if out=$(
  node - "$ACTIONS_DIR" "$BASH_WF" "$PYTHON_WF" "$VERIFY_WF" "$FLAGS_SCRIPT" "$CI_TOOLS_CACHE_WF" "$WARM_CACHES_WF" <<'JS' 2>&1
const fs = require("node:fs");
const path = require("node:path");

const [actionsDir, bashWf, pythonWf, verifyWf, flagsScript, ciToolsCacheWf, warmCachesWf] = process.argv.slice(2);
const errors = [];

const actionNames = fs
  .readdirSync(actionsDir, { withFileTypes: true })
  .filter((d) => d.isDirectory())
  .map((d) => d.name)
  .sort();

if (actionNames.length === 0) {
  errors.push(`no actions found under ${actionsDir}`);
}

const stepsIn = (text) =>
  text.split(/\n(?= {2}- (?:name|uses|id|if|run|env|with|shell|continue-on-error|timeout-minutes):)/).slice(1);

const extractCacheKey = (text, cachePath) => {
  for (const step of stepsIn(text)) {
    if (!/uses: *actions\/cache\/restore@/.test(step)) continue;
    if (!new RegExp(`path: *${cachePath.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}(?=[ \n]|$)`).test(step)) continue;
    const keyMatch = /\n +key: *([^\n]+)/.exec(step);
    if (keyMatch) return keyMatch[1].trim();
  }
  return null;
};

for (const name of actionNames) {
  const file = path.join(actionsDir, name, "action.yml");
  const text = fs.readFileSync(file, "utf8");
  if (text.includes("cache_scope")) {
    errors.push(`${name}/action.yml references dead matrix-exploding cache_scope`);
  }
  const steps = stepsIn(text);
  const mainGatedStepIds = new Set();
  for (const step of steps) {
    const idMatch = /\n +id: *([A-Za-z0-9_-]+)/.exec(step);
    const ifMatch = /\n +if: *([^\n]+)/.exec(step);
    const cond = ifMatch ? ifMatch[1].trim() : "";
    if (idMatch && cond.includes("github.ref == 'refs/heads/main'")) {
      mainGatedStepIds.add(idMatch[1]);
    }
    if (/uses: *actions\/cache\/(?:restore|save)@/.test(step)) {
      if (/\n +(?:key|restore-keys):[^]*(?:leg_flags|partition_flags)/.test(step)) {
        errors.push(`${name}/action.yml embeds partition_flags in an actions/cache key or restore-keys`);
      }
    }
    if (/uses: *actions\/cache\/restore@/.test(step)) {
      const keyMatch = /\n +key: *([^\n]+)/.exec(step);
      const restoreKeysMatch = /\n +restore-keys: *([^\n]+)/.exec(step);
      const keyVal = keyMatch ? keyMatch[1].trim() : "";
      if (!keyVal.includes("runner.arch")) {
        errors.push(`${name}/action.yml restore key omits runner.arch: ${keyVal}`);
      }
      if (restoreKeysMatch && !restoreKeysMatch[1].includes("runner.arch")) {
        errors.push(`${name}/action.yml restore-keys omits runner.arch: ${restoreKeysMatch[1].trim()}`);
      }
    }
    if (/uses: *actions\/cache\/save@/.test(step)) {
      const directMain = cond.includes("github.ref == 'refs/heads/main'");
      const viaMainStep = [...mainGatedStepIds].some((id) => cond.includes(`steps.${id}.outputs.`));
      if (!directMain && !viaMainStep) {
        errors.push(`${name}/action.yml saves a cache without gating on refs/heads/main: ${cond || "(no if)"}`);
      }
    }
  }
}

const bashText = fs.readFileSync(bashWf, "utf8");
const pyText = fs.readFileSync(pythonWf, "utf8");
const verifyText = fs.readFileSync(verifyWf, "utf8");
const flagsText = fs.readFileSync(flagsScript, "utf8");
const ciToolsText = fs.readFileSync(ciToolsCacheWf, "utf8");
const warmText = fs.readFileSync(warmCachesWf, "utf8");

for (const cachePath of ["~/.npm", "~/.cache/pip"]) {
  const bashKey = extractCacheKey(bashText, cachePath);
  const verifyKey = extractCacheKey(verifyText, cachePath);
  if (!bashKey || !verifyKey) {
    errors.push(`missing restore key for ${cachePath}: test-bash=${bashKey} verify-scope=${verifyKey}`);
  } else if (bashKey !== verifyKey) {
    errors.push(`test-bash and verify-scope disagree on ${cachePath} primary key: ${bashKey} !== ${verifyKey}`);
  }
}

const ciToolsSteps = ciToolsText.split(/\n(?= {4}- (?:name|uses|id|if|run|env|with|shell):)/).slice(1);
const extractCiToolsKey = (cachePath) => {
  for (const step of ciToolsSteps) {
    if (!/uses: *actions\/cache\/restore@/.test(step)) continue;
    if (!new RegExp(`path: *${cachePath.replace(/[.*+?^${}()|[\]\\]/g, "\\$&")}(?=[ \n]|$)`).test(step)) continue;
    const keyMatch = /\n +key: *([^\n]+)/.exec(step);
    if (keyMatch) return keyMatch[1].trim();
  }
  return null;
};

const coreKey = extractCiToolsKey("~/.cache/ci-tools");
const ffmpegKey = extractCiToolsKey("~/.cache/ci-tools-ffmpeg");
if (!coreKey || !/^ci-tools-\$\{\{ *runner\.os *\}\}-\$\{\{ *runner\.arch *\}\}-\$\{\{ *hashFiles\(/.test(coreKey)) {
  errors.push(`setup-ci-tools-cache core key is not canonical OS+arch+hashFiles: ${coreKey}`);
}
if (!ffmpegKey || !/^ci-tools-ffmpeg-\$\{\{ *runner\.os *\}\}-\$\{\{ *runner\.arch *\}\}-\$\{\{ *hashFiles\(/.test(ffmpegKey)) {
  errors.push(`setup-ci-tools-cache ffmpeg key is not canonical OS+arch+hashFiles: ${ffmpegKey}`);
}
for (const [label, text, toolsets] of [
  ["test-bash", bashText, ["core", "ffmpeg"]],
  ["verify-scope", verifyText, ["core", "ffmpeg"]],
  ["test-python", pyText, ["ffmpeg"]],
  ["post-merge-warm-caches", warmText, ["core", "ffmpeg"]],
]) {
  for (const toolset of toolsets) {
    if (!new RegExp(`uses: *\\$/\\.github/actions/setup-ci-tools-cache\\n\\s+with:\\n\\s+toolset: *${toolset}\\b`).test(text)) { // portability-ok: JS RegExp inside node heredoc, not grep/sed
      errors.push(`${label}/action.yml does not delegate ${toolset} restore to $/.github/actions/setup-ci-tools-cache`);
    }
  }
}

const bashPipKey = extractCacheKey(bashText, "~/.cache/pip");
const pyPipKey = extractCacheKey(pyText, "~/.cache/pip");
if (!pyPipKey || bashPipKey !== pyPipKey) {
  errors.push(`test-python and test-bash disagree on ~/.cache/pip primary key: ${pyPipKey} !== ${bashPipKey}`);
}

const pyNpmKey = extractCacheKey(pyText, "~/.npm");
if (!pyNpmKey || !/^npm-\$\{\{ *runner\.os *\}\}-\$\{\{ *runner\.arch *\}\}-\$\{\{ *hashFiles\(/.test(pyNpmKey)) {
  errors.push(`test-python ~/.npm key is not canonical OS+arch+hashFiles: ${pyNpmKey}`);
}

if (flagsText.includes("cacheScope") || flagsText.includes("cache_scope")) {
  errors.push("resolve-partition-flags.ts still carries dead cacheScope/cache_scope logic");
}

if (errors.length > 0) {
  console.error(errors.join("\n"));
  process.exit(1);
}
JS
); then
  ok "pr-require-checks actions share canonical unscoped cache keys and save only on main"
else
  bad "pr-require-checks actions share canonical unscoped cache keys and save only on main" "$out"
fi

test_harness::report
