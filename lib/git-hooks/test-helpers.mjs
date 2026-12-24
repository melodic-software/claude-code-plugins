import { spawnSync } from "node:child_process";
import { createHash } from "node:crypto";
import {
  closeSync,
  copyFileSync,
  existsSync,
  fstatSync,
  mkdirSync,
  openSync,
  readdirSync,
  readFileSync,
  realpathSync,
  rmSync,
  statSync,
  writeFileSync,
} from "node:fs";
import path from "node:path";
import process from "node:process";
import { after } from "node:test";
import { fileURLToPath } from "node:url";

import { tempDir } from "../test-tmp.mjs";
import { LIB_NAME } from "./common.mjs";
import { main } from "./install.mjs";
import { LIB_PARTS } from "./manifest.mjs";

export const here = path.dirname(fileURLToPath(import.meta.url));
export const work = tempDir("git-hooks-test-");
after(() => rmSync(work, { recursive: true, force: true }));
export const has = (tool) => spawnSync("sh", ["-c", `command -v ${tool}`]).status === 0;
export const posixHost = process.platform !== "win32";
export const SKIP_NON_POSIX = { skip: !posixHost };
export const SKIP_NO_DASH = { skip: !has("dash") };
export const SKIP_NO_LEFTHOOK = { skip: !has("lefthook") };
export const SKIP_NON_POSIX_OR_ROOT = { skip: !posixHost || process.getuid?.() === 0 };
export const SKIP_NO_DEV_ZERO = { skip: !existsSync("/dev/zero") };

export const gitEnv = {
  GIT_CONFIG_GLOBAL: path.join(work, "no-global"),
  GIT_CONFIG_NOSYSTEM: "1",
  GIT_CONFIG_COUNT: "2",
  GIT_CONFIG_KEY_0: "maintenance.auto",
  GIT_CONFIG_VALUE_0: "false",
  GIT_CONFIG_KEY_1: "gc.auto",
  GIT_CONFIG_VALUE_1: "0",
};
export const baseEnv = { ...process.env, ...gitEnv };
for (const k of [
  "GIT_DIR",
  "GIT_WORK_TREE",
  "GIT_INDEX_FILE",
  "CLAUDECODE",
  "AI_AGENT",
  "HUSKY",
  "CLAUDE_PLUGIN_DATA",
]) {
  delete baseEnv[k];
}
Object.assign(process.env, gitEnv);

let counter = 0;
export const nextId = () => ++counter;
export function git(repoDir, args, env = {}) {
  const r = spawnSync("git", args, { cwd: repoDir, encoding: "utf8", env: { ...baseEnv, ...env } });
  return { status: r.status, stdout: r.stdout, stderr: r.stderr };
}

export function repo() {
  const dir = path.join(work, `repo${++counter}`);
  mkdirSync(dir);
  git(dir, ["init", "-q", "-b", "main"]);
  git(dir, ["config", "user.name", "t"]);
  git(dir, ["config", "user.email", "t@example.invalid"]);
  writeFileSync(path.join(dir, "notes.txt"), "an old BADWORD line\n");
  git(dir, ["add", "notes.txt"]);
  git(dir, ["commit", "-q", "-m", "seed", "--no-verify"]);
  return dir;
}

export const WORD_CHECK = `#!/bin/sh
# demo-checks word-check: block a changed line holding BADWORD.
case "$0" in
*/*) here="\${0%/*}" ;;
*) here=. ;;
esac
lib="$here/check-lib.sh"
[ -f "$lib" ] || lib="$here/../lib/git-hooks/check-lib.sh"
. "$lib" || exit 1
set -uo pipefail
checks_init pre-commit "$@" || exit 0
checks_require_tool "\${WORD_CHECK_TOOL:-grep}" "install-it-here"
checks_changed_lines
: >"$CHECKS_TMP/found"
while IFS= read -r -d '' f; do
  grep -n BADWORD -- "$f" | sed "s#^\\([0-9]*\\):.*#$f:\\1: BADWORD#" >>"$CHECKS_TMP/found"
done < <(checks_files)
checks_filter_findings <"$CHECKS_TMP/found" >"$CHECKS_TMP/blocking"
[[ -s "$CHECKS_TMP/blocking" ]] || exit 0
cat "$CHECKS_TMP/blocking" >&2
exit 1
`;

export function copyLib(root) {
  for (const name of [LIB_NAME, ...LIB_PARTS])
    copyFileSync(path.join(here, name), path.join(root, "lib", "git-hooks", name));
}

export function plugin(entries, manifest = {}) {
  const root = path.join(work, `plugin${++counter}`);
  mkdirSync(path.join(root, ".claude-plugin"), { recursive: true });
  mkdirSync(path.join(root, "git-hooks"));
  mkdirSync(path.join(root, "lib", "git-hooks"), { recursive: true });
  writeFileSync(
    path.join(root, ".claude-plugin", "plugin.json"),
    JSON.stringify({ name: "demo-checks" }),
  );
  const list = entries ?? [
    {
      name: "word-check",
      event: "pre-commit",
      script: "word-check.sh",
      tools: ["grep"],
      rewrites: false,
    },
  ];
  writeFileSync(
    path.join(root, "git-hooks", "entries.json"),
    JSON.stringify({ ...manifest, entries: list }),
  );
  writeFileSync(path.join(root, "git-hooks", "word-check.sh"), WORD_CHECK);
  copyLib(root);
  const prereq = {
    id: "grep",
    kind: "cli",
    need: "required",
    for: ["hook:word-check.sh"],
    detect: { any: ["grep"] },
    degrade: "Without grep nothing is checked.",
    install: { docs: "https://example.invalid/grep" },
    check: "/demo-checks:check",
  };
  writeFileSync(path.join(root, "prerequisites.json"), JSON.stringify({ requires: [prereq] }));
  return root;
}

export function declare(root, names = ["older-checks"]) {
  const file = path.join(root, "git-hooks", "entries.json");
  writeFileSync(
    file,
    JSON.stringify({ ...JSON.parse(readFileSync(file, "utf8")), earlierNames: names }),
  );
  return root;
}

export function run(root, dir, ...args) {
  const out = [];
  const err = [];
  const code = main(
    [...args, "--repo", dir, "--plugin-root", root],
    {},
    { stdout: (s) => out.push(s), stderr: (s) => err.push(s) },
  );
  return { code, out, err, json: () => JSON.parse(out.join("\n")) };
}

export function stageBad(dir, file = "change.txt") {
  writeFileSync(path.join(dir, file), "fine\nnew BADWORD here\n");
  git(dir, ["add", file]);
}

export function commit(dir, env = {}, extra = []) {
  return git(dir, [...extra, "commit", "-q", "-m", "change"], env);
}

export const kinds = (planned) => planned.decisions.map((d) => d.kind);
export const localConfig = (dir) => realpathSync(path.join(dir, ".git", "config"));

export function tree(dir, base = dir) {
  return readdirSync(dir, { withFileTypes: true })
    .flatMap((d) => {
      const full = path.join(dir, d.name);
      const rel = path.relative(base, full);
      if (d.isDirectory()) {
        const mode = (statSync(full).mode & 0o777).toString(8);
        return [`${rel}/ ${mode}`, ...tree(full, base)];
      }
      const fd = openSync(full, "r");
      try {
        const mode = (fstatSync(fd).mode & 0o777).toString(8);
        const hash = createHash("sha256").update(readFileSync(fd)).digest("hex");
        return [`${rel} ${mode} ${hash}`];
      } finally {
        closeSync(fd);
      }
    })
    .sort((a, b) => (a < b ? -1 : a > b ? 1 : 0));
}

export const REMOTE = {
  git_url: "https://example.invalid/demo/checks-repo",
  ref: "main",
  config: "plugins/demo-checks/git-hooks/lefthook-remote.yml",
};
export const REMOTE_SNIPPET = [
  "remotes:",
  "  - git_url: https://example.invalid/demo/checks-repo",
  "    ref: main",
  "    refetch_frequency: 1h",
  "    configs:",
  "      - plugins/demo-checks/git-hooks/lefthook-remote.yml",
].join("\n");

export const MSG_CHECK = `#!/bin/sh
# demo-checks msg-check: block a commit subject holding BADWORD.
case "$0" in
*/*) here="\${0%/*}" ;;
*) here=. ;;
esac
lib="$here/check-lib.sh"
[ -f "$lib" ] || lib="$here/../lib/git-hooks/check-lib.sh"
. "$lib" || exit 1
set -uo pipefail
[[ -z "\${MSG_CHECK_LOG:-}" ]] || echo msg-check >>"$MSG_CHECK_LOG"
checks_init commit-msg "$@" || exit 0
checks_require_tool "\${MSG_CHECK_TOOL:-grep}" "install-it-here"
grep -q BADWORD -- "$1" || exit 0
echo "subject holds BADWORD" >&2
exit 1
`;

export const gitVersion =
  spawnSync("git", ["--version"], { encoding: "utf8" }).stdout?.trim() ?? "";
export const gitMinor = /^git version 2\.(\d+)/.exec(gitVersion)?.[1];
export const configHooks = gitMinor !== undefined && Number(gitMinor) >= 54;
export const belowFloor = configHooks
  ? false
  : `SKIP: ${gitVersion || "git"} is below 2.54, which ignores hook.* config`;
export const SKIP_BELOW_FLOOR = { skip: belowFloor };
