#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/block-dangerous-git.sh lib/hook-git-parse.sh lib/hook-shell-words.sh
set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOP=$(git -C "$HOOK_DIR" rev-parse --show-toplevel)
TOP="${TOP//$'\r'/}"
mkdir -p "$TOP/.work"
TEST_TMPDIR="$(mktemp -d "$TOP/.work/bdg-launched-test.XXXXXX")" || exit 2
SCRATCH_TMPDIR="$(mktemp -d "${TMPDIR:-/var/tmp}/bdg-launched-scratch.XXXXXX")" || exit 2
trap 'rm -rf -- "${TEST_TMPDIR:?}" "${SCRATCH_TMPDIR:?}"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free

GUARD_UNDER_TEST="$HOOK_DIR/block-dangerous-git.sh"
REPO_SHA1="$TEST_TMPDIR/repo-sha1"
REPO_SHA256="$TEST_TMPDIR/repo-sha256"
SCRATCH_REPO="$SCRATCH_TMPDIR/scratch"
HOME_DIR="$TEST_TMPDIR/home"
SHA1_OID=0123456789abcdef0123456789abcdef01234567
mkdir -p "$HOME_DIR"
git init -q --object-format=sha1 "$REPO_SHA1" || bad "fixture: could not create the SHA-1 repository"
git init -q --object-format=sha256 "$REPO_SHA256" || bad "fixture: could not create the SHA-256 repository"
git init -q "$SCRATCH_REPO" || bad "fixture: could not create the scratch repository"

run_in() {
  expect_both "$2" "$4" --command "$3" --cwd "$1" --chdir "$1" -- HOME="$HOME_DIR"
}

run() {
  run_in "$REPO_SHA1" "$@"
}

run "timeout bash -c force push (blocked)" "timeout 60 bash -c 'git push --force'" 2
run "sudo bash -c reset --hard (blocked)" "sudo bash -c 'git reset --hard'" 2
run "env -S bash -c force push (blocked)" "env -S \"bash -c 'git push --force'\"" 2
run "bash -euo pipefail -c force push (the option value is not the script, blocked)" "bash -euo pipefail -c 'git push --force'" 2
run "bash +e -c force push (blocked)" "bash +e -c 'git push --force'" 2
run "bash +euo pipefail -c force push (blocked)" "bash +euo pipefail -c 'git push --force'" 2
run "here-doc fed to bash +e (blocked)" $'bash +e <<\'E\'\ngit push --force\nE' 2
run "here-string fed to bash +x (blocked)" "bash +x <<<'git push --force'" 2
run "zsh -oerrexit -c force push (attached option name, blocked)" "zsh -oerrexit -c 'git push --force'" 2
run "zsh -Oc force push (uppercase -O does not take attached name, blocked)" "zsh -Oc 'git push --force'" 2
run "sh -O extglob -c force push (sh may be bash, blocked)" "sh -O extglob -c 'git push --force'" 2
run "ast-grep sg -p pattern without git (allowed)" "sg -p 'console.log(\$A)' -l ts" 0
run "timeout bash -c git status (allowed)" "timeout 60 bash -c 'git status'" 0
run "a quoted launcher form in a message (allowed)" "git commit -m \"timeout 60 bash -c 'git push --force'\"" 0
run_in "$REPO_SHA1" "env -C <sha256-repo> bash -c pinned lease (measured where the shell runs, blocked)" \
  "env -C $REPO_SHA256 bash -c 'git push --force-with-lease=main:$SHA1_OID origin main'" 2

for launcher in "stdbuf -oL" "stdbuf -o L" setsid "ionice -c 3" "taskset -c 0" "chrt -b 0" "flock x.lock" \
  "doas -u bob" "chroot /mnt" "unshare -R /mnt" "nsenter -t 1 -m" "setpriv --reuid 1" "prlimit --nofile=9" \
  "numactl -N 0" "systemd-run --user --unit x" "runuser -u bob --" "/usr/bin/time -f %e" "watch -x" \
  "xargs -0 -n 1" "caffeinate -t 9" "nohup setsid"; do
  run "$launcher git push --force (blocked)" "$launcher git push --force" 2
  run "$launcher git log (allowed)" "$launcher git log" 0
done
for launcher in "flock -n x.lock -c" "su - bob -c" "su --command" "runuser bob -c" "sg dev" "sg dev -c" \
  "watch -n 5" "busybox sh -c"; do
  run "$launcher 'git push --force' (blocked)" "$launcher 'git push --force'" 2
  run "$launcher 'git status' (allowed)" "$launcher 'git status'" 0
done

run "eval 'git push --force' (blocked)" "eval 'git push --force'" 2
run "eval inside eval (blocked)" "eval 'eval \"git push --force\"'" 2
run "eval of a variable the command sets (blocked)" "CMD='git push --force'; eval \"\$CMD\"" 2
run "eval 'git fetch origin' (allowed)" "eval 'git fetch origin'" 0
run "eval that prints the text (allowed)" "eval 'echo \"git push --force\"'" 0
run "eval text that is not bash on its own and names no git (allowed)" "eval \"\${n}(){ :; }\"" 0
run_in "$SCRATCH_REPO" "temp scratch repo: eval git reset --hard (still blocked)" "eval git reset --hard" 2

run "here-doc fed to bash (blocked)" $'bash <<\'E\'\ngit push --force\nE' 2
run "here-doc fed to bash -euo pipefail (blocked)" $'bash -euo pipefail <<\'E\'\ngit push --force\nE' 2
run "unquoted here-doc fed to sudo bash -s (blocked)" $'sudo -u root bash -s <<E\necho \\$HOME\ngit push --force\nE' 2
run "here-doc after non-ASCII text (its position counts bytes, blocked)" $'echo é; bash <<E\ngit push --force\nE' 2
run "second here-doc with the same delimiter feeds bash (blocked)" $'cat <<\'E\'\nhi\nE\nbash <<\'E\'\ngit push --force\nE' 2
run "here-doc fed to bash inside a block that has its own (blocked)" $'{ bash <<\'E\'; } <<\'F\'\ngit push --force\nE\nx\nF' 2
run "here-string fed to bash (blocked)" "bash <<<'git push --force'" 2
run "here-doc of git status fed to bash (allowed)" $'bash <<\'E\'\ngit status\nE' 0
run "first here-doc with the same delimiter is only text (allowed)" $'cat <<\'E\'\ngit push --force\nE\nbash <<\'E\'\ngit status\nE' 0
run "here-doc fed to a script, not read as commands (allowed)" $'bash script.sh <<\'E\'\ngit push --force\nE' 0
run "here-doc fed to python (allowed)" $'python3 - <<\'E\'\nprint("git push --force")\nE' 0

run "shell alias of a force push, then used (blocked)" $'alias gp=\'git push --force\'\ngp' 2
run "shell alias of git with the flag at the use (blocked)" $'alias g=git\ng push --force' 2
run "shell alias through another alias (blocked)" $'alias a=\'b; b\' b=\'a; git push --force\'\na' 2
run "shell alias used in a later eval on its own line (blocked)" "alias g=git; eval 'g push --force'" 2
run "shell alias used on the line that defines it (no shell expands it there, allowed)" "alias g=git; g push --force" 0
run "shell alias defined, never used (allowed)" "alias gp='git push --force'" 0
run "shell alias of git, read-only use (allowed)" $'alias git=\'git --no-pager\'\ngit log' 0
run "alias inside bash -c does not mask parent force push (blocked)" $'bash -c "alias git=\'git status\'"\ngit push --force' 2
run "alias inside bash -c does not leak to parent (allowed)" $'bash -c "alias g=\'git push --force\'"\ng status' 0
run "unalias removes tracked git alias (blocked)" $'alias git=\'git status\'\nunalias git\ngit push --force' 2
run "unalias removes tracked dangerous alias (allowed)" $'alias g=\'git push --force\'\nunalias g\ng status' 0
run "unalias -a clears tracked dangerous aliases (allowed)" $'alias g=\'git push --force\'\nunalias -a\ng status' 0
run "backslash bypasses alias and hits real force push (blocked)" $'alias git=\'echo git\'\n\\git push --force' 2
run "unreached alias branch does not mask force push (blocked)" $'false && alias git=\'echo git\'\ngit push --force' 2
run "deferred trap unalias does not remove active alias (blocked)" $'alias g=\'git push --force\'\ntrap \'unalias g\' EXIT\ng' 2
run "transitive 3-hop alias chain reaches force push (blocked)" $'alias a=b b=c c=\'git push --force\'\na' 2
run "12 mutually referencing aliases stay linear and still block force push (blocked)" $'alias a=abcdefghijkl b=abcdefghijkl c=abcdefghijkl d=abcdefghijkl e=abcdefghijkl f=abcdefghijkl g=abcdefghijkl h=abcdefghijkl i=abcdefghijkl j=abcdefghijkl k=abcdefghijkl l=abcdefghijkl\na; git push --force' 2

run "trap action (blocked)" "trap 'git push --force' EXIT" 2
run "trap -- action, two signals (blocked)" "trap -- 'git clean -fd' INT TERM" 2
run "trap action inside bash -c (blocked)" "bash -c 'trap \"git push --force\" EXIT'" 2
run "trap action without git (allowed)" "trap 'rm -rf \"\$tmp\"' EXIT" 0
run "trap reset (allowed)" "trap - EXIT; git status" 0

report
