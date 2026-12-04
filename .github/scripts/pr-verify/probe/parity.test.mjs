// test-scope: .github/workflows/maintenance-tidy-code-upkeep.yml
import assert from "node:assert/strict";
import path from "node:path";
import process from "node:process";
import { test } from "node:test";

import { contractAtPin, fetchAtPin } from "../../lib/ci-workflows-at-pin.mjs";
import { CLI_VERSION, cliArgs, JUDGE, LEG_ENV, legEnv, MANAGED_SETTINGS, promptText, RUN_CLAUDE_CLI_PIN } from "./replay.mjs";

const actionYml = (action) => fetchAtPin(RUN_CLAUDE_CLI_PIN, `.github/actions/${action}/action.yml`);
const inputDefault = (yml, name) => {
  const block = new RegExp(`^  ${name}:\\n((?: {4,}.*\\n|\\n)*)`, "m").exec(yml)?.[1] ?? "";
  const folded = /^ {4}default: >-\n((?: {6}.*\n?)+)/m.exec(block);
  if (folded) {
    return folded[1]
      .split("\n")
      .map((line) => line.trim())
      .filter(Boolean)
      .join(" ");
  }
  return /^ {4}default: (.*)$/m.exec(block)?.[1].replace(/^"(.*)"$/, "$1");
};

test("cliArgs is the pinned lane.cjs argv for this lane, with the replay's settings file", async () => {
  const lane = await contractAtPin(RUN_CLAUDE_CLI_PIN);
  const sandbox = inputDefault(await actionYml("run-claude-cli"), "sandbox");
  for (const [model, effort, maxTurns] of [
    ["opus", "", 60],
    ["sonnet", "high", 5],
  ]) {
    const pinned = lane.cliArgs({
      model,
      effort,
      maxTurns: String(maxTurns),
      permissionMode: JUDGE.permissionMode,
      sandbox: sandbox === "true",
      tools: JUDGE.tools,
      jsonSchema: JSON.stringify(JUDGE.schema),
      disallowedTools: JUDGE.disallowedTools,
      allowedTools: JUDGE.allowedTools,
      pluginDirs: [],
      addDirs: [],
    });
    const at = pinned.indexOf("--settings");
    if (at >= 0 && pinned[at + 1] === lane.SANDBOX_SETTINGS) pinned[at + 1] = "/c/managed-settings.json";
    assert.deepEqual(cliArgs({ model, effort, maxTurns, settingsFile: "/c/managed-settings.json" }), pinned);
  }
});

test("the runner's CLI version, environment additions and managed settings are the pinned actions'", async () => {
  const run = await actionYml("run-claude-cli");
  assert.equal(CLI_VERSION, inputDefault(run, "cli-version"));
  const { legEnv: pinnedLegEnv } = await contractAtPin(RUN_CLAUDE_CLI_PIN);
  const added = pinnedLegEnv({}, { leg: "subscription", value: "t" }, { watchdogMaxWaitMs: inputDefault(run, "watchdog-max-wait-ms") });
  delete added.CLAUDE_CODE_OAUTH_TOKEN;
  assert.deepEqual(LEG_ENV, added);
  assert.deepEqual(MANAGED_SETTINGS, JSON.parse(inputDefault(await actionYml("apply-claude-managed-settings"), "settings")));
});

test("legEnv passes only the allowlist, the runner's additions and the one credential", () => {
  const env = legEnv({
    base: {
      PATH: "/operator/tools:/usr/bin",
      LANG: "C.UTF-8",
      ANTHROPIC_API_KEY: "operator-key",
      ANTHROPIC_BASE_URL: "https://proxy.invalid",
      NODE_OPTIONS: "--require x",
      GITHUB_OUTPUT: "/tmp/out",
      CLAUDE_CONFIG_DIR: "/operator/.claude",
    },
    home: "/r/home",
    configDir: "/r/config",
    token: "subscription-token",
  });
  assert.deepEqual(env, {
    PATH: `${path.dirname(process.execPath)}:/usr/local/bin:/usr/bin:/bin`,
    LANG: "C.UTF-8",
    HOME: "/r/home",
    CLAUDE_CONFIG_DIR: "/r/config",
    CI: "true",
    GITHUB_ACTIONS: "true",
    CLAUDE_CODE_DISABLE_BACKGROUND_TASKS: "1",
    CLAUDE_CODE_OAUTH_TOKEN: "subscription-token",
    CLAUDE_CODE_SUBPROCESS_ENV_SCRUB: "1",
    CLAUDE_CODE_RETRY_WATCHDOG: "1",
    CLAUDE_CODE_RETRY_WATCHDOG_MAX_WAIT_MS: "1800000",
  });
});

test("promptText writes the prompt as the bash step does, after the preamble", () => {
  const source = "Read SPEC_TEXT_FILE and SPEC_FILE;\nDIFF_PARTSCHUNK_NOTE\n\n\n";
  assert.equal(
    promptText(source, "/w/pr-verify-data"),
    "You run unattended; return only the verdict the schema asks for; your summary and notes are public, so never quote a credential.\n\n" +
      "Read /w/pr-verify-data/spec-text.json and /w/pr-verify-data/spec.json;\n  - `/w/pr-verify-data/diff.patch`\n",
  );
});
