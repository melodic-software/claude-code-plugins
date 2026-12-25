// test-scope: plugins/guardrails/core/*.mjs
import assert from "node:assert/strict";
import { test } from "node:test";

import { evaluateDangerousGitCommand } from "./dangerous-git-policy.mjs";

const evalPure = (command) =>
  evaluateDangerousGitCommand({
    command,
    cwd: "/workspace/repo",
    readTeamUnpinnedLease: () => ({ state: "unset" }),
    readDiscardLoss: () => ({ safe: false, why: "" }),
    readRemoteUrl: () => "",
    listRemotes: () => [],
    readRemoteGroup: () => [],
    readFetchAll: () => false,
    readLocalSourceState: () => null,
  });

test("reads the text a launcher, child shell, eval, here-doc, alias or trap runs", () => {
  for (const command of [
    "timeout 60 bash -c 'git push --force'",
    "bash -euo pipefail -c 'git push --force'",
    "bash +e -c 'git push --force'",
    "bash +euo pipefail -c 'git push --force'",
    "bash +e <<'E'\ngit push --force\nE",
    "bash +x <<<'git push --force'",
    "zsh -oerrexit -c 'git push --force'",
    "zsh -Oc 'git push --force'",
    "sh -O extglob -c 'git push --force'",
    "bash -c \"alias git='git status'\"\ngit push --force",
    "alias git='git status'\nunalias git\ngit push --force",
    "alias git='echo git'\n\\git push --force",
    "false && alias git='echo git'\ngit push --force",
    "alias g='git push --force'\ntrap 'unalias g' EXIT\ng",
    "alias a=b b=c c='git push --force'\na",
    "stdbuf -oL git push --force",
    "xargs -0 -n 1 git push --force",
    "su - bob -c 'git push --force'",
    "runuser -u bob -- git push --force",
    "flock -n /tmp/l -c 'git push --force'",
    "sg dev 'git push --force'",
    "watch -n 5 git push --force",
    "eval 'git push --force'",
    "bash <<'E'\ngit push --force\nE",
    "bash -s <<E\necho \\$HOME\ngit push --force\nE",
    "bash <<<'git push --force'",
    "alias gp='git push --force'\ngp",
    "trap 'git push --force' EXIT",
  ]) {
    assert.equal(evalPure(command).ruleId, "push-force", command);
  }
  for (const command of [
    "timeout 60 bash -c 'git status'",
    "stdbuf -oL git log",
    "eval 'git fetch origin'",
    'eval "$' + '{n}(){ :; }"',
    "bash <<'E'\ngit status\nE",
    "bash script.sh <<'E'\ngit push --force\nE",
    "cat <<'E'\ngit push --force\nE",
    "alias gp='git push --force'",
    "trap 'rm -f x' EXIT",
    "sg -p 'console.log($A)' -l ts",
    "bash -c \"alias g='git push --force'\"\ng status",
    "alias g='git push --force'\nunalias g\ng status",
    "alias g='git push --force'\nunalias -a\ng status",
  ]) {
    assert.equal(evalPure(command).decision, "allow", command);
  }
});
