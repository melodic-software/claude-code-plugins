// test-scope: plugins/planning/*.md

import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import {
  chmodSync,
  cpSync,
  existsSync,
  mkdirSync,
  mkdtempSync,
  readdirSync,
  readFileSync,
  rmSync,
  writeFileSync,
} from "node:fs";
import { tmpdir } from "node:os";
import { delimiter, join, relative, sep, win32 } from "node:path";
import { test } from "node:test";

import { decide, PLUGIN_ROOT } from "./own-folder-gate.mjs";

const INSTALLED = "/srv/cfg/.claude/plugins/cache/mkt/planning/8.7.14";
const SANDBOX = "/tmp/eval-run-1";
const bash = (command, cwd = SANDBOX) => ({ tool_name: "Bash", cwd, tool_input: { command } });
const search = (tool_name, tool_input, cwd = SANDBOX) => ({ tool_name, cwd, tool_input });
const on = (payload, opts = {}) => decide(payload, { root: INSTALLED, home: "/srv/cfg", ...opts });
const DENIED =
  /planning: \w+ into the planning plugin's own folder is denied\. Open the file at the path the skill names with Read/;

test("Bash ls, find, cat and grep aimed at the plugin root are denied with a Read redirect", () => {
  for (const command of [
    `ls ${INSTALLED}`,
    `ls -la "${INSTALLED}/skills"`,
    `find ${INSTALLED} -name '*.md'`,
    `cat '${INSTALLED}/skills/interview/SKILL.md'`,
    `grep -rn question ${INSTALLED}/skills`,
    `head -20 ${INSTALLED}/evals/case/prompt.md`,
    "ls ~/.claude/plugins/cache/mkt/planning/8.7.14",
    'cat "${CLAUDE_PLUGIN_ROOT}/reference/config.md"',
    "ls $CLAUDE_PLUGIN_ROOT",
    `cd ${INSTALLED} && bash scripts/setting.mjs`,
    `echo x > ${INSTALLED}/notes.txt`,
    `ls --color=never --directory=${INSTALLED}/skills`,
  ])
    assert.match(on(bash(command)) ?? "", DENIED, command);
});

test("Bash calls outside the plugin root pass, including its parent and a sibling version", () => {
  for (const command of [
    "ls /tmp",
    "git status",
    `ls /srv/cfg/.claude/plugins/cache/mkt/planning`,
    `ls /srv/cfg/.claude/plugins/cache/mkt/planning/8.7.140`,
    `grep -rn x /srv/cfg/.claude/plugins/cache/mkt/review/1.0.0`,
    "cat README.md",
    "grep 'a*[' f.txt",
    'echo "ok?["',
  ])
    assert.equal(on(bash(command)), null, command);
});

test("a plugin script run through bash, sh, node or python3 passes, other args under the root included", () => {
  for (const command of [
    `bash "${INSTALLED}/surface/round.sh" open --topic x`,
    `node "${INSTALLED}/scripts/build-view.mjs" --template "${INSTALLED}/skills/plan/templates/plan-view.html"`,
    `python3 ${INSTALLED}/scripts/tool.py`,
    `sh ${INSTALLED}/scripts/tool.sh`,
    `bash -x ${INSTALLED}/scripts/check-open-questions.sh PLAN.md`,
    `FOO=1 bash "${INSTALLED}/scripts/org-standards.sh"`,
    `"${INSTALLED}/scripts/org-standards.sh" --json`,
    'bash "${CLAUDE_PLUGIN_ROOT}/scripts/fetch-docs.sh" --cache goal',
    `bash ${INSTALLED}/scripts/a.sh | grep ok && node ${INSTALLED}/lib/view-settings.mjs`,
    'X="$(node "${CLAUDE_PLUGIN_ROOT}/scripts/setting.mjs" get medium)"',
    `echo "$(bash ${INSTALLED}/scripts/x.sh)"`,
    `timeout 60 bash ${INSTALLED}/scripts/x.sh`,
    `timeout -s KILL 60 bash ${INSTALLED}/scripts/x.sh`,
    `nice -n 5 node ${INSTALLED}/scripts/x.mjs`,
    `env FOO=1 node ${INSTALLED}/scripts/x.mjs`,
    `bash -o pipefail ${INSTALLED}/scripts/x.sh`,
    `node ${INSTALLED}/scripts/build-view.mjs --data - <<'JSON'\n{"template": "${INSTALLED}/skills/plan/templates/plan-view.html", "note": "it's"}\nJSON\necho done`,
  ])
    assert.equal(on(bash(command)), null, command);
});

test("code passed inline, a non-script file, an evals or tests script, or a second segment reading the root is denied", () => {
  for (const command of [
    `bash -c "ls ${INSTALLED}"`,
    `node -e "require('fs').readdirSync('${INSTALLED}')"`,
    `python3 -c "import os; os.listdir('${INSTALLED}')"`,
    `bash ${INSTALLED}/skills/interview/SKILL.md`,
    `bash ${INSTALLED}/evals/case/scaffold.sh`,
    `bash ${INSTALLED}/tests/setting.test.sh`,
    `bash ${INSTALLED}/scripts/a.sh; ls ${INSTALLED}`,
    `echo $(ls ${INSTALLED})`,
    `X="$(ls ${INSTALLED})"`,
    "ls ~/.claude/plugins/cache/mkt/planning/*/skills",
    "cat /srv/cfg/.claude/plugins/cache/mkt/planning/8.7.1?/skills/interview/SKILL.md",
    `cat <<'EOF'\nplain text\nEOF\nls ${INSTALLED}`,
  ])
    assert.match(on(bash(command)) ?? "", DENIED, command);
});

test("Glob and Grep aimed at the plugin root are denied; elsewhere they pass", () => {
  assert.match(on(search("Glob", { pattern: "**/*.md", path: INSTALLED })), DENIED);
  assert.match(on(search("Glob", { pattern: `${INSTALLED}/skills/**/SKILL.md` })), DENIED);
  assert.match(on(search("Grep", { pattern: "x", path: `${INSTALLED}/skills` })), DENIED);
  assert.match(
    on(
      search("Glob", { pattern: "/srv/cfg/.claude/plugins/cache/*/planning/*/skills/**/SKILL.md" }),
    ),
    DENIED,
  );
  assert.match(
    on(search("Glob", { pattern: "mkt/planning/8.*/**", path: "/srv/cfg/.claude/plugins/cache" })),
    DENIED,
  );
  assert.equal(
    on(search("Glob", { pattern: "**/*.md", path: "/srv/cfg/.claude/plugins/cache" })),
    null,
  );
  assert.equal(on(search("Glob", { pattern: "**/*.md" })), null);
  assert.equal(on(search("Glob", { pattern: "/srv/cfg/notes/**/*.md" })), null);
  assert.equal(on(search("Grep", { pattern: "x", path: "/srv/cfg/.claude/plugins/cache" })), null);
});

test("a working directory inside an installed copy makes relative reads and pathless searches denied", () => {
  const cwd = `${INSTALLED}/skills`;
  assert.match(on(bash("cat interview/SKILL.md", cwd)) ?? "", DENIED);
  assert.match(on(search("Grep", { pattern: "x" }, cwd)) ?? "", DENIED);
  assert.match(on(bash("ls ../evals", cwd)) ?? "", DENIED);
  assert.match(on(bash("git status", cwd)) ?? "", DENIED);
  assert.match(on(bash("cd ../scripts", cwd)) ?? "", DENIED);
  assert.equal(on(bash("cd /tmp", cwd)), null, "cd out of the folder passes");
  assert.equal(on(bash("cd", cwd)), null, "cd home passes");
  for (const command of [
    "cd /tmp && ls",
    "cd /tmp && cat README.md",
    "cd && ls -la",
    "cd /tmp && ls && cat a.txt",
    "cd /tmp; cd /var && ls",
  ]) {
    assert.equal(
      on(bash(command, cwd)),
      null,
      `${command}: later segments run in the new directory`,
    );
  }
  assert.match(
    on(bash(`cd /tmp && cat ${INSTALLED}/README.md`, cwd)) ?? "",
    DENIED,
    "an absolute path into the folder is still denied",
  );
  assert.match(on(bash("cd /tmp && cd - && ls", cwd)) ?? "", DENIED, "cd - returns to the folder");
  for (const command of [
    "cd /tmp; ls",
    "cd /tmp || ls",
    "cd /tmp | ls",
    "(cd /tmp) && ls",
    "cd /tmp && ls || cat x",
    "false || cd /tmp && ls",
    "cd $DIR && ls",
  ]) {
    assert.match(
      on(bash(command, cwd)) ?? "",
      DENIED,
      `${command}: later segment keeps the original directory`,
    );
  }
  assert.match(on(bash(`ls ../..${INSTALLED}`, "/tmp/x")) ?? "", DENIED);
});

test("Read and other tools are never judged", () => {
  for (const tool_name of ["Read", "Write", "Edit", "WebFetch"]) {
    assert.equal(
      on({
        tool_name,
        cwd: SANDBOX,
        tool_input: { file_path: `${INSTALLED}/skills/interview/SKILL.md` },
      }),
      null,
      tool_name,
    );
  }
});

test("a session working on the plugin source passes; the same call from elsewhere is denied", () => {
  const source = "/repo/plugins/planning";
  assert.equal(decide(bash("grep -rn x plugins/planning", "/repo"), { root: source }), null);
  assert.equal(decide(bash("ls", `${source}/skills`), { root: source }), null);
  assert.match(decide(bash(`grep -rn x ${source}`), { root: source }) ?? "", DENIED);
});

test("Windows paths match by drive form, separator and case", () => {
  const root = "D:\\cfg\\.claude\\plugins\\cache\\mkt\\planning\\8.7.14";
  const win = (payload) => decide(payload, { root, pathApi: win32, home: "D:\\cfg" });
  const cwd = "C:\\work\\sandbox";
  for (const command of [
    "ls /d/cfg/.claude/plugins/cache/mkt/planning/8.7.14/skills",
    "cat D:/CFG/.claude/plugins/cache/mkt/planning/8.7.14/README.md",
    'ls "D:\\cfg\\.claude\\plugins\\cache\\mkt\\planning\\8.7.14"',
  ])
    assert.match(win(bash(command, cwd)) ?? "", DENIED, command);
  assert.equal(
    win(bash('bash "D:/cfg/.claude/plugins/cache/mkt/planning/8.7.14/surface/round.sh" open', cwd)),
    null,
  );
  assert.equal(
    win(bash("bash /d/cfg/.claude/plugins/cache/mkt/planning/8.7.14/surface/round.sh open", cwd)),
    null,
  );
  assert.equal(win(bash("ls D:/cfg/.claude/plugins/cache/mkt/planning", cwd)), null);
  assert.match(win(search("Grep", { pattern: "x", path: `${root}\\skills` }, cwd)) ?? "", DENIED);
  assert.equal(win(search("Grep", { pattern: "x", path: "C:\\work" }, cwd)), null);
});

function markdownFiles(dir) {
  return readdirSync(dir, { withFileTypes: true }).flatMap((e) => {
    const p = join(dir, e.name);
    if (e.isDirectory())
      return ["evals", "tests", "node_modules"].includes(e.name) ? [] : markdownFiles(p);
    return e.name.endsWith(".md") && e.name !== "CHANGELOG.md" ? [p] : [];
  });
}

function namedScriptCalls() {
  const call =
    /(?:\b(bash|sh|node|python3) )?["'`]?(<plugin-root>|\$\{CLAUDE_PLUGIN_ROOT\}|<scripts>|\$\{CLAUDE_SKILL_DIR\})(\/[^\s"'`)]+\.(?:sh|mjs|js|cjs|py))\b/g;
  const found = new Map();
  for (const file of markdownFiles(PLUGIN_ROOT)) {
    const rel = relative(PLUGIN_ROOT, file).split(sep).join("/");
    const skillDir = /^skills\/[^/]+/.exec(rel)?.[0];
    for (const m of readFileSync(file, "utf8").matchAll(call)) {
      if (m[2] === "${CLAUDE_SKILL_DIR}" && !skillDir) continue;
      const prefix = { "<scripts>": "/scripts", "${CLAUDE_SKILL_DIR}": `/${skillDir}` }[m[2]] ?? "";
      found.set(`${m[1] ?? ""} ${prefix}${m[3]}`, rel);
    }
  }
  return found;
}

test("every script call the planning skill text names still runs, and reading the same file is denied", () => {
  const calls = namedScriptCalls();
  const names = [...calls.keys()].map((k) => k.split(" ")[1]);
  for (const expected of [
    "/surface/round.sh",
    "/scripts/setting.mjs",
    "/scripts/check-open-questions.sh",
    "/shared/share.sh",
    "/scripts/docs-cache.sh",
    "/skills/setup/scripts/setup-apply.mjs",
  ]) {
    assert.ok(names.includes(expected), `skill text names ${expected}`);
  }
  for (const [key, source] of calls) {
    const [interpreter, rel] = key.split(" ");
    const script = join(PLUGIN_ROOT, rel);
    assert.ok(existsSync(script), `${source} names ${rel}, which exists`);
    const command = `${interpreter ? `${interpreter} ` : ""}"${script}" --help`;
    assert.equal(decide(bash(command)), null, `${command} (named in ${source}) runs`);
    assert.match(decide(bash(`cat "${script}"`)) ?? "", DENIED, `cat ${rel}`);
  }
});

test("the hook process denies through PreToolUse JSON and stays quiet when its option is off", () => {
  const project = mkdtempSync(join(tmpdir(), "own-folder-gate-"));
  try {
    const run = (command, extraEnv = {}) =>
      spawnSync(process.execPath, [join(PLUGIN_ROOT, "hooks", "own-folder-gate.mjs")], {
        input: JSON.stringify({
          hook_event_name: "PreToolUse",
          tool_name: "Bash",
          cwd: project,
          tool_input: { command },
        }),
        encoding: "utf8",
        env: {
          ...process.env,
          CLAUDE_PROJECT_DIR: project,
          CLAUDE_PLUGIN_OPTION_OWN_FOLDER_GATE_ENABLED: "",
          ...extraEnv,
        },
      });
    const denied = run(`ls "${PLUGIN_ROOT}/skills"`);
    assert.equal(denied.status, 0);
    const out = JSON.parse(denied.stdout).hookSpecificOutput;
    assert.equal(out.hookEventName, "PreToolUse");
    assert.equal(out.permissionDecision, "deny");
    assert.match(out.permissionDecisionReason, DENIED);
    assert.equal(run("ls /").stdout, "");
    assert.equal(
      run(`ls "${PLUGIN_ROOT}/skills"`, { CLAUDE_PLUGIN_OPTION_OWN_FOLDER_GATE_ENABLED: "false" })
        .stdout,
      "",
    );
  } finally {
    rmSync(project, { recursive: true, force: true });
  }
});

test("hooks.json pre-filter skips ordinary calls without spawning node and still denies plugin-folder calls", () => {
  const hooks = JSON.parse(readFileSync(join(PLUGIN_ROOT, "hooks", "hooks.json"), "utf8"));
  const cmd = hooks.hooks.PreToolUse[0].hooks[0].command;
  const project = mkdtempSync(join(tmpdir(), "own-folder-prefilter-"));
  try {
    const runShell = (command, extraEnv = {}) =>
      spawnSync("bash", ["-c", cmd], {
        input: JSON.stringify({
          hook_event_name: "PreToolUse",
          tool_name: "Bash",
          cwd: project,
          tool_input: { command },
        }),
        encoding: "utf8",
        env: {
          ...process.env,
          CLAUDE_PLUGIN_ROOT: PLUGIN_ROOT,
          CLAUDE_PROJECT_DIR: project,
          CLAUDE_PLUGIN_OPTION_OWN_FOLDER_GATE_ENABLED: "",
          ...extraEnv,
        },
      });
    const stubBin = join(project, "stub-bin");
    const marker = join(project, "node-ran");
    mkdirSync(stubBin);
    writeFileSync(join(stubBin, "node"), '#!/bin/sh\n: >"$NODE_STUB_MARKER"\nexit 99\n');
    chmodSync(join(stubBin, "node"), 0o755);
    const stubbed = {
      PATH: `${stubBin}${delimiter}${process.env.PATH}`,
      NODE_STUB_MARKER: marker,
    };
    const benign = runShell("git status", stubbed);
    assert.equal(benign.status, 0);
    assert.equal(benign.stdout, "");
    assert.equal(existsSync(marker), false, "the pre-filter started node for git status");
    assert.equal(runShell(`ls "${PLUGIN_ROOT}/skills"`, stubbed).status, 99);
    assert.equal(existsSync(marker), true, "the stub is the node a plugin-folder call starts");
    for (const command of [
      "cd ~/.claude/plugins && cat */*/plan*/*/README.md",
      "ls /srv/cfg/plugins/*/*/plan*/*/skills",
      "ls plugins/*/*/plan*/*/skills",
      "dir D:\\cfg\\.claude\\plugins",
      "dir D:\\cfg\\plugins\\*",
    ])
      assert.equal(runShell(command, stubbed).status, 99, `${command} reaches the gate`);
    for (const command of ["ls ~/claude-code-plugins/docs", "cat plugins.json"])
      assert.equal(runShell(command, stubbed).status, 0, `${command} starts no node`);
    const denied = runShell(`ls "${PLUGIN_ROOT}/skills"`);
    assert.equal(denied.status, 0);
    const out = JSON.parse(denied.stdout).hookSpecificOutput;
    assert.equal(out.permissionDecision, "deny");
    assert.match(out.permissionDecisionReason, DENIED);
    const disabled = runShell(`ls "${PLUGIN_ROOT}/skills"`, {
      CLAUDE_PLUGIN_OPTION_OWN_FOLDER_GATE_ENABLED: "false",
    });
    assert.equal(disabled.status, 0);
    assert.equal(disabled.stdout, "");
  } finally {
    rmSync(project, { recursive: true, force: true });
  }
});

test("hooks.json pre-filter forwards a wildcard path into the installed plugin, and the gate denies it", () => {
  const home = mkdtempSync(join(tmpdir(), "own-folder-wildcard-"));
  try {
    const installed = join(home, ".claude", "plugins", "cache", "mkt", "planning", "1.0.0");
    const project = join(home, "project");
    mkdirSync(join(installed, "skills"), { recursive: true });
    mkdirSync(join(installed, "hooks"), { recursive: true });
    mkdirSync(join(installed, "lib"), { recursive: true });
    mkdirSync(project);
    for (const rel of [
      "hooks/hooks.json",
      "hooks/own-folder-gate.mjs",
      "lib/hook-enabled.mjs",
      "lib/hook-telemetry.mjs",
    ])
      cpSync(join(PLUGIN_ROOT, rel), join(installed, rel));
    const hooks = JSON.parse(readFileSync(join(installed, "hooks", "hooks.json"), "utf8"));
    const input = JSON.stringify({
      hook_event_name: "PreToolUse",
      tool_name: "Bash",
      cwd: project,
      tool_input: { command: "ls ~/.claude/plugins/*/*/plan*/*/skills" },
    });
    assert.doesNotMatch(input, /planning|CLAUDE_PLUGIN_ROOT|plugins\/cache/i);
    const run = spawnSync("bash", ["-c", hooks.hooks.PreToolUse[0].hooks[0].command], {
      input,
      encoding: "utf8",
      env: {
        ...process.env,
        HOME: home,
        USERPROFILE: home,
        CLAUDE_PLUGIN_ROOT: installed,
        CLAUDE_PROJECT_DIR: project,
        CLAUDE_PLUGIN_OPTION_OWN_FOLDER_GATE_ENABLED: "",
      },
    });
    assert.equal(run.status, 0, run.stderr);
    const out = JSON.parse(run.stdout).hookSpecificOutput;
    assert.equal(out.permissionDecision, "deny");
    assert.match(out.permissionDecisionReason, DENIED);
  } finally {
    rmSync(home, { recursive: true, force: true });
  }
});
