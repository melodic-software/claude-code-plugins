import assert from "node:assert/strict";
import { spawnSync } from "node:child_process";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { dirname, join } from "node:path";
import { test } from "node:test";
import { fileURLToPath } from "node:url";

import { homeOf, observerMap, reader, section, team } from "./observer-team.mjs";

const READER = join(dirname(fileURLToPath(import.meta.url)), "observer-team.mjs");
const SCRIPT = join(dirname(READER), "default-branch-file.sh");

const spawnLog = () => {
  const calls = [];
  const spawn = (cmd, args) => {
    calls.push([cmd, ...args]);
    return { status: 1, stdout: "", stderr: "" };
  };
  return { calls, spawn };
};

const AT = (file) => `default-branch-file: ${file} at origin/main, commit ${"a".repeat(40)}\n`;

test("section returns the Observer guidance body up to the next heading", () => {
  const md =
    "# Title\n\n## Other\nno\n\n## Observer guidance\n\n- one\n- two\n\n### Sub\nkept\n\n## Next\nno\n";
  assert.equal(section(md), "- one\n- two\n\n### Sub\nkept");
  assert.equal(section("# Title\n"), "");
});

test("observerMap returns the observer map, or an empty one when absent or not a map", () => {
  assert.deepEqual(
    observerMap("observer:\n  skill_check: true\n  defer_kinds:\n    - improvement\n"),
    { skill_check: true, defer_kinds: ["improvement"] },
  );
  assert.deepEqual(observerMap("verification: light\n"), {});
  assert.deepEqual(observerMap("observer: off\n"), {});
});

test("homeOf reads the convention home from the reader's stderr line", () => {
  assert.equal(homeOf(AT("docs/conventions/session-flow.yaml")), "docs/conventions");
  assert.equal(homeOf(AT("conv/session-flow.yaml")), "conv");
  assert.equal(homeOf("default-branch-file: no origin remote answered\n"), undefined);
});

test("team reads the yaml map and the guidance beside it, with the yaml absent too", () => {
  const calls = [];
  const fake = (files) => (args) => {
    calls.push(args);
    if (args[0] === "--plugin")
      return files.yaml === undefined
        ? { code: 1, out: "", err: AT("docs/conventions/session-flow.yaml") }
        : { code: 0, out: files.yaml, err: AT("docs/conventions/session-flow.yaml") };
    return files.md === undefined
      ? { code: 1, out: "", err: "" }
      : { code: 0, out: files.md, err: "" };
  };
  assert.deepEqual(
    team(fake({ yaml: "observer:\n  codify_threshold: 4\n", md: "## Observer guidance\nRule.\n" })),
    { observer: { codify_threshold: 4 }, guidance: "Rule.", notes: [] },
  );
  assert.deepEqual(calls[1], ["--path", "docs/conventions/session-flow.md"]);
  assert.deepEqual(team(fake({ md: "## Observer guidance\nOnly prose.\n" })), {
    observer: {},
    guidance: "Only prose.",
    notes: [],
  });
});

test("team reports an unreadable default branch or a broken yaml and keeps going", () => {
  const unreadable = team(() => ({
    code: 2,
    out: "",
    err: "default-branch-file: no origin remote answered\n",
  }));
  assert.deepEqual(unreadable, {
    observer: {},
    guidance: "",
    notes: ["default-branch-file: no origin remote answered"],
  });
  const broken = team((args) =>
    args[0] === "--plugin"
      ? { code: 0, out: "observer: [\n", err: AT("docs/conventions/session-flow.yaml") }
      : { code: 1, out: "", err: "" },
  );
  assert.equal(broken.notes.length, 1);
  assert.match(broken.notes[0], /^session-flow\.yaml: /);
});

test("team writes no note outside a repository or at $HOME", () => {
  const empty = { observer: {}, guidance: "", notes: [] };
  assert.deepEqual(
    team(() => ({
      code: 2,
      out: "",
      err: "default-branch-file: the root is $HOME or an ancestor of it\n",
    })),
    empty,
  );
  assert.deepEqual(
    team(() => ({
      code: 2,
      out: "",
      err: "default-branch-file: the root is not inside a git working tree\n",
    })),
    empty,
  );
});

test("on Windows the reader runs Git Bash and never the WSL relay on PATH", () => {
  const relay = "C:\\Windows\\System32\\bash.exe";
  const git = "C:\\Program Files\\Git\\bin\\bash.exe";
  const env = {
    PATH: "C:\\Windows\\System32;C:\\Program Files\\Git\\cmd",
    ProgramFiles: "C:\\Program Files",
  };
  const { calls, spawn } = spawnLog();
  assert.equal(reader({ env, platform: "win32", exists: (p) => p === relay, spawn }), null);
  reader({ env, platform: "win32", exists: (p) => p === relay || p === git, spawn })([
    "--plugin",
    "session-flow",
  ]);
  assert.deepEqual(calls, [[git, SCRIPT, "--plugin", "session-flow"]]);
});

test("on macOS and Linux the reader runs the first bash on PATH", () => {
  for (const platform of ["darwin", "linux"]) {
    const { calls, spawn } = spawnLog();
    const exists = (p) => p === "/opt/homebrew/bin/bash" || p === "/bin/bash";
    reader({ env: { PATH: "/usr/local/bin:/opt/homebrew/bin:/bin" }, platform, exists, spawn })([
      "--path",
      "x.md",
    ]);
    assert.deepEqual(calls, [["/opt/homebrew/bin/bash", SCRIPT, "--path", "x.md"]], platform);
  }
});

test("with no bash found, team skips the repository layer and says why in a note", () => {
  const { calls, spawn } = spawnLog();
  const none = (platform) =>
    team(reader({ env: { PATH: "/usr/bin" }, platform, exists: () => false, spawn }), platform);
  assert.deepEqual(none("win32"), {
    observer: {},
    guidance: "",
    notes: [
      "observer-team: no bash found, so the repository layer was skipped. Set CLAUDE_CODE_GIT_BASH_PATH to Git's bash.exe (System32\\bash.exe is the WSL relay and is never used).",
    ],
  });
  assert.deepEqual(none("linux").notes, [
    "observer-team: no bash found, so the repository layer was skipped. Install bash or put it on PATH.",
  ]);
  assert.deepEqual(calls, []);
});

test("a bash that fails to start or times out leaves a note naming the error", () => {
  const failed = (message) => () => ({
    error: new Error(message),
    status: null,
    stdout: null,
    stderr: null,
  });
  const run = reader({
    env: { PATH: "/bin" },
    platform: "linux",
    exists: (p) => p === "/bin/bash",
    spawn: failed("spawnSync /bin/bash EACCES"),
  });
  assert.deepEqual(team(run), {
    observer: {},
    guidance: "",
    notes: ["observer-team: the default-branch read failed: spawnSync /bin/bash EACCES"],
  });
});

test("the reader run outside a git tree, and at $HOME, returns no note", () => {
  const project = mkdtempSync(join(tmpdir(), "observer-team-project-"));
  const home = mkdtempSync(join(tmpdir(), "observer-team-home-"));
  try {
    for (const [label, HOME] of [
      ["outside a git tree", home],
      ["at $HOME", project],
    ]) {
      const r = spawnSync("node", [READER], {
        encoding: "utf8",
        env: { ...process.env, CLAUDE_PROJECT_DIR: project, HOME },
      });
      assert.equal(r.status, 0, `${label}: reader exit ${r.status}, stderr ${r.stderr}`);
      assert.deepEqual(JSON.parse(r.stdout).notes, [], `${label}: notes`);
    }
  } finally {
    rmSync(project, { recursive: true, force: true });
    rmSync(home, { recursive: true, force: true });
  }
});
