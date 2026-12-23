#!/usr/bin/env bash
set -uo pipefail
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/block-dangerous-git.sh"
BDG_TOP=$(git -C "$HOOK_DIR" rev-parse --show-toplevel)
BDG_TOP="${BDG_TOP//$'\r'/}"
mkdir -p "$BDG_TOP/.work"
TEST_TMPDIR="$(mktemp -d "$BDG_TOP/.work/block-dangerous-git-test.XXXXXX")" || exit 2
TEMP_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR" "$TEMP_TMPDIR"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"

GUARD_UNDER_TEST="$HOOK"
unset CLAUDE_CODE_SESSION_ATTENDED

REPO_SHA1="$TEST_TMPDIR/repo-sha1"
REPO_SHA256="$TEST_TMPDIR/repo-sha256"
NOT_A_REPO="$TEMP_TMPDIR/not-a-repo"
mkdir -p "$REPO_SHA1" "$REPO_SHA256" "$NOT_A_REPO"
for bdg_root in "${TMPDIR:-}" "${TMP:-}" "${TEMP:-}" /tmp /var/tmp; do
  bdg_root="${bdg_root%/}"
  if [[ -n "$bdg_root" && "$TEST_TMPDIR" == "$bdg_root"/* ]]; then
    bad "fixture: the checkout is under the temp root $bdg_root, so a reset or clean row here cannot assert a block"
  fi
done
git init -q --object-format=sha1 "$REPO_SHA1" ||
  bad "fixture: could not create the SHA-1 repository"
git init -q --object-format=sha256 "$REPO_SHA256" ||
  bad "fixture: could not create the SHA-256 repository (git 2.29+ required)"

command_json_cwd() {
  MSYS_NO_PATHCONV=1 jq -n --arg c "$1" --arg d "$2" \
    '{tool_name:"Bash",tool_input:{command:$c},cwd:$d}'
}

run_in() {
  local dir="$1"
  shift
  run_split "$dir" "$dir" "$@"
}

run_split() {
  local pcwd="$1" proc="$2" label="$3" command="$4" expected="$5"
  shift 5
  expect "$label" "$expected" --command "$command" --cwd "$pcwd" --chdir "$proc" -- "$@"
}

run_nocwd() {
  local proc="$1" label="$2" command="$3" expected="$4"
  shift 4
  expect "$label" "$expected" --command "$command" --chdir "$proc" -- "$@"
}

run() {
  local label="$1" command="$2" expected="$3"
  shift 3
  run_in "$REPO_SHA1" "$label" "$command" "$expected" "$@"
}

run "git push --force (blocked)" "git push --force" 2
run "git push -f (blocked)" "git push -f origin main" 2
run "git push origin main --force (flag after operands, blocked)" "git push origin main --force" 2
run "git push -uf (bundled f, blocked)" "git push -uf origin main" 2
run "git push origin +HEAD:main (refspec force, blocked)" "git push origin +HEAD:main" 2
run "git push origin +feature (bare + refspec, blocked)" "git push origin +feature" 2
run "git push origin :feature (delete refspec, blocked)" "git push origin :feature" 2
run "git push origin main :old (delete refspec after another, blocked)" "git push origin main :old" 2
run "git push origin -- :feature (delete refspec after --, blocked)" "git push origin -- :feature" 2
run "git push -u origin :feature (delete refspec after an option, blocked)" "git push -u origin :feature" 2
run "git push origin : (matching-branches push, allowed)" "git push origin :" 0
run "git push origin main:main (src:dst refspec, allowed)" "git push origin main:main" 0
run "git push -n origin :feature (dry run, allowed)" "git push -n origin :feature" 0
run "allow-list push-delete → delete refspec allowed" "git push origin :feature" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=push-delete
run "git push --mirror (force-updates all refs, blocked)" "git push --mirror backup" 2
run "git push --force-with-lease (no expected value, blocked)" "git push --force-with-lease" 2
run "git push --force-with-lease=main (refname only, no expectation, blocked)" "git push --force-with-lease=main origin main" 2
SHA1_OID=0123456789abcdef0123456789abcdef01234567
SHA256_OID=0123456789abcdef0123456789abcdef0123456789abcdef0123456789abcdef
run "git push --force-with-lease=main:<40-hex> (full object id, allowed)" "git push --force-with-lease=main:$SHA1_OID origin main" 0
run "git push --force-with-lease=main:<64-hex> in a SHA-1 repo (a 64-hex ref name resolves here, blocked)" "git push --force-with-lease=main:$SHA256_OID origin main" 2
run_in "$REPO_SHA256" "git push --force-with-lease=main:<64-hex> in a SHA-256 repo (full object id, allowed)" "git push --force-with-lease=main:$SHA256_OID origin main" 0
run_in "$REPO_SHA256" "git push --force-with-lease=main:<40-hex> in a SHA-256 repo (a 40-hex ref name resolves here, blocked)" "git push --force-with-lease=main:$SHA1_OID origin main" 2
run_in "$NOT_A_REPO" "git push --force-with-lease=main:<40-hex> outside a repository (width undeterminable, fail-closed block)" "git push --force-with-lease=main:$SHA1_OID origin main" 2

run_stderr_in() {
  local dir="$1" label="$2" command="$3" expected="$4"
  shift 4
  guard_invoke --command "$command" --cwd "$dir" --chdir "$dir" -- "$@"
  assert_exit "$label" "$expected" "$GUARD_RC"
  printf '%s' "$GUARD_ERR"
}

err="$(run_stderr_in "$NOT_A_REPO" "width-undeterminable block names the git failure, not abbreviation" "git push --force-with-lease=main:$SHA1_OID origin main" 2)"
assert_contains "width-undeterminable: cites object format" "$err" "hash format, which could not be read"
assert_absent "width-undeterminable: does not blame abbreviation" "$err" "abbreviated object id"
assert_contains "width-undeterminable: hints git -C" "$err" "git -C <repo> push --force-with-lease=<ref>:<full-sha>"
assert_absent "width-undeterminable: does not prescribe a cd" "$err" "cd <repo>"
run_in "$NOT_A_REPO" "git -C <sha1-repo> push --force-with-lease=main:<40-hex> outside a repository (the hint's form, allowed)" "git -C $REPO_SHA1 push --force-with-lease=main:$SHA1_OID origin main" 0
run_in "$NOT_A_REPO" "git push --force-with-lease=main: outside a repository (empty expect needs no width, allowed)" "git push --force-with-lease=main: origin main" 0
run "git -C <sha256-repo> push --force-with-lease=main:<40-hex> (40-hex is a name in the target, blocked)" "git -C $REPO_SHA256 push --force-with-lease=main:$SHA1_OID origin main" 2
run "git -C <sha256-repo> push --force-with-lease=main:<64-hex> (object id in the target, allowed)" "git -C $REPO_SHA256 push --force-with-lease=main:$SHA256_OID origin main" 0
run_in "$REPO_SHA256" "git -C <sha1-repo> push --force-with-lease=main:<64-hex> (64-hex is a name in the target, blocked)" "git -C $REPO_SHA1 push --force-with-lease=main:$SHA256_OID origin main" 2
run_in "$REPO_SHA256" "git -C <sha1-repo> push --force-with-lease=main:<40-hex> (object id in the target, allowed)" "git -C $REPO_SHA1 push --force-with-lease=main:$SHA1_OID origin main" 0
run "git --git-dir=<sha256-repo>/.git push --force-with-lease=main:<40-hex> (blocked)" "git --git-dir=$REPO_SHA256/.git push --force-with-lease=main:$SHA1_OID origin main" 2
run "git -C <not-a-repo> push --force-with-lease=main:<40-hex> (width undeterminable, fail-closed block)" "git -C $NOT_A_REPO push --force-with-lease=main:$SHA1_OID origin main" 2
run "git -c x=y -C <sha256-repo> push --force-with-lease=main:<64-hex> (config value skipped, not mistaken for a path, allowed)" "git -c x=y -C $REPO_SHA256 push --force-with-lease=main:$SHA256_OID origin main" 0

run "env -C <sha256-repo> git push --force-with-lease=main:<40-hex> (40-hex is a name where git runs, blocked)" "env -C $REPO_SHA256 git push --force-with-lease=main:$SHA1_OID origin main" 2
run "env -C <sha256-repo> git push --force-with-lease=main:<64-hex> (object id where git runs, allowed)" "env -C $REPO_SHA256 git push --force-with-lease=main:$SHA256_OID origin main" 0
run_in "$REPO_SHA256" "env -C <sha1-repo> git push --force-with-lease=main:<64-hex> (64-hex is a name where git runs, blocked)" "env -C $REPO_SHA1 git push --force-with-lease=main:$SHA256_OID origin main" 2
run "env --chdir=<sha256-repo> git push --force-with-lease=main:<40-hex> (long form, blocked)" "env --chdir=$REPO_SHA256 git push --force-with-lease=main:$SHA1_OID origin main" 2
run "sudo -D <sha256-repo> git push --force-with-lease=main:<40-hex> (sudo's chdir, blocked)" "sudo -D $REPO_SHA256 git push --force-with-lease=main:$SHA1_OID origin main" 2
run "env -u -C git push --force-with-lease=main:<40-hex> (-C is -u's operand, no chdir, allowed)" "env -u -C git push --force-with-lease=main:$SHA1_OID origin main" 0
run "env -C <sha256-parent> git -C <basename> push --force-with-lease=main:<64-hex> (composed, allowed)" "env -C $TEST_TMPDIR git -C repo-sha256 push --force-with-lease=main:$SHA256_OID origin main" 0
run "env -C <sha256-parent> git -C <basename> push --force-with-lease=main:<40-hex> (composed, blocked)" "env -C $TEST_TMPDIR git -C repo-sha256 push --force-with-lease=main:$SHA1_OID origin main" 2

run_split "$REPO_SHA256" "$REPO_SHA1" "payload cwd is the SHA-256 repo while the hook process stands in the SHA-1 one (40-hex is a name where the push runs, blocked)" "git push --force-with-lease=main:$SHA1_OID origin main" 2
run_split "$REPO_SHA256" "$REPO_SHA256" "control: both directories are the SHA-256 repo (blocked, and the fixture discriminates)" "git push --force-with-lease=main:$SHA1_OID origin main" 2
run_split "$REPO_SHA1" "$REPO_SHA256" "payload cwd is the SHA-1 repo while the hook process stands in the SHA-256 one (40-hex is a real object id where the push runs, allowed)" "git push --force-with-lease=main:$SHA1_OID origin main" 0
run_split "$REPO_SHA1" "$REPO_SHA256" "payload cwd is the SHA-1 repo, 64-hex expectation (a name there, blocked)" "git push --force-with-lease=main:$SHA256_OID origin main" 2

run_split "$REPO_SHA1" "$REPO_SHA1" "git -C <sha256-repo> -c alias.y='!git push --force-with-lease=main:<40-hex>' y (the body runs in the SHA-256 repo, blocked)" "git -C $REPO_SHA256 -c alias.y='!git push --force-with-lease=main:$SHA1_OID origin main' y" 2
run_split "$REPO_SHA256" "$REPO_SHA256" "git -C <sha1-repo> -c alias.y='!git push --force-with-lease=main:<40-hex>' y (the body runs in the SHA-1 repo, allowed)" "git -C $REPO_SHA1 -c alias.y='!git push --force-with-lease=main:$SHA1_OID origin main' y" 0
run_split "$REPO_SHA1" "$REPO_SHA1" "git --git-dir=<sha256>/.git --work-tree=<sha256> -c alias.y='!git push --force-with-lease=main:<40-hex>' y (inherited GIT_DIR, blocked)" "git --git-dir=$REPO_SHA256/.git --work-tree=$REPO_SHA256 -c alias.y='!git push --force-with-lease=main:$SHA1_OID origin main' y" 2
run_split "$REPO_SHA256" "$REPO_SHA1" "git --git-dir=<sha1>/.git --work-tree=<sha1> -c alias.y='!git push --force-with-lease=main:<40-hex>' y (40-hex is object id in inherited repo, allowed)" "git --git-dir=$REPO_SHA1/.git --work-tree=$REPO_SHA1 -c alias.y='!git push --force-with-lease=main:$SHA1_OID origin main' y" 0
memo_alias="-c alias.y='!git push --force-with-lease=main:$SHA1_OID origin main' y"
run_split "$TEST_TMPDIR" "$TEST_TMPDIR" "control: the alias under a SHA-1 -C alone (40-hex is an object id there, allowed)" "git -C $REPO_SHA1 $memo_alias" 0
run_split "$TEST_TMPDIR" "$TEST_TMPDIR" "control: the same alias under a SHA-256 -C alone (40-hex is a ref name there, blocked)" "git -C $REPO_SHA256 $memo_alias" 2
run_split "$TEST_TMPDIR" "$TEST_TMPDIR" "the same alias text under a SHA-1 then a SHA-256 -C: the memo must not reuse the first base's verdict (blocked)" "git -C $REPO_SHA1 $memo_alias; git -C $REPO_SHA256 $memo_alias" 2
run_split "$TEST_TMPDIR" "$TEST_TMPDIR" "the same alias text across && rather than ; (blocked)" "git -C $REPO_SHA1 $memo_alias && git -C $REPO_SHA256 $memo_alias" 2
memo_alias_sp="-c alias.y='!git  push --force-with-lease=main:$SHA1_OID origin main' y"
run_split "$TEST_TMPDIR" "$TEST_TMPDIR" "control: identical bases but one space added to the alias body (a different key, blocked)" "git -C $REPO_SHA1 $memo_alias; git -C $REPO_SHA256 $memo_alias_sp" 2

memo_many=""
for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16; do
  mkdir -p "$REPO_SHA1/d$i"
  memo_many="$memo_many${memo_many:+; }git -C $REPO_SHA1/d$i $memo_alias"
done
run_split "$TEST_TMPDIR" "$TEST_TMPDIR" "16 distinct bases in one command, all naming the SHA-1 repo (every hop re-analyzed, still allowed and bounded)" "$memo_many" 0
run_split "$TEST_TMPDIR" "$TEST_TMPDIR" "16 SHA-1 bases then a SHA-256 one (the dangerous tail is still analyzed, blocked)" "$memo_many; git -C $REPO_SHA256 $memo_alias" 2

run_split "$REPO_SHA256" "$REPO_SHA256" "a segment after a relocating '!' alias is measured from the payload cwd again (40-hex is a name there, blocked)" "git -C $REPO_SHA1 -c alias.y='!git status' y; git push --force-with-lease=main:$SHA1_OID origin main" 2

run_split "$TEST_TMPDIR" "$TEST_TMPDIR" "relative git -C <basename> with both directories agreeing (unchanged, blocked)" "git -C repo-sha256 push --force-with-lease=main:$SHA1_OID origin main" 2
run_split "$TEST_TMPDIR" "$REPO_SHA1" "relative git -C <basename> resolves against the payload cwd, not the hook process's (object id there, allowed)" "git -C repo-sha1 push --force-with-lease=main:$SHA1_OID origin main" 0
run_split "$TEST_TMPDIR" "$REPO_SHA1" "relative --git-dir rebases onto the payload cwd the same way (object id there, allowed)" "git --git-dir=repo-sha1/.git push --force-with-lease=main:$SHA1_OID origin main" 0
run_split "$TEST_TMPDIR" "$REPO_SHA1" "an ABSOLUTE --git-dir is unaffected by the base (64-hex is a name in the SHA-1 target, blocked)" "git --git-dir=$REPO_SHA1/.git push --force-with-lease=main:$SHA256_OID origin main" 2

run_nocwd "$REPO_SHA256" "no cwd in the payload and no CLAUDE_PROJECT_DIR falls back to the hook process's directory (blocked)" "git push --force-with-lease=main:$SHA1_OID origin main" 2 -u CLAUDE_PROJECT_DIR
run_nocwd "$REPO_SHA256" "no cwd in the payload prefers CLAUDE_PROJECT_DIR over the hook process's directory (object id there, allowed)" "git push --force-with-lease=main:$SHA1_OID origin main" 0 "CLAUDE_PROJECT_DIR=$REPO_SHA1"

run "env -S '-C <sha256-repo> git push --force-with-lease=main:<40-hex>' (chdir spliced inside the quoted word, blocked)" "env -S '-C $REPO_SHA256 git push --force-with-lease=main:$SHA1_OID origin main'" 2
run "env --split-string='-C <sha256-repo> git push --force-with-lease=main:<40-hex>' (long form, blocked)" "env --split-string='-C $REPO_SHA256 git push --force-with-lease=main:$SHA1_OID origin main'" 2
run "env -S'-C <sha256-repo> git push --force-with-lease=main:<40-hex>' (attached operand, blocked)" "env -S'-C $REPO_SHA256 git push --force-with-lease=main:$SHA1_OID origin main'" 2
run "env -S '-v git push --force' (a valueless leading option no longer hides the force push, blocked)" "env -S '-v git push --force origin main'" 2
run "env -S 'git push --force' (no leading option — already blocked, still blocked)" "env -S 'git push --force origin main'" 2
run "env -S '-C <sha256-repo> git push --force-with-lease=main:<64-hex>' (object id where git runs, allowed)" "env -S '-C $REPO_SHA256 git push --force-with-lease=main:$SHA256_OID origin main'" 0
run "env -C <sha1-repo> -S '-C <sha256-repo> git …' (last wins, blocked)" "env -C $REPO_SHA1 -S '-C $REPO_SHA256 git push --force-with-lease=main:$SHA1_OID origin main'" 2
run_in "$REPO_SHA256" "env -C <sha256-repo> -S '-C <sha1-repo> git …' (last wins the other way, allowed)" "env -C $REPO_SHA256 -S '-C $REPO_SHA1 git push --force-with-lease=main:$SHA1_OID origin main'" 0
run "env FOO=1 -C <sha256-repo> git push --force-with-lease=main:<40-hex> (NAME=VALUE ends option parsing; git never runs, allowed)" "env FOO=1 -C $REPO_SHA256 git push --force-with-lease=main:$SHA1_OID origin main" 0

GIT_SHIM_DIR="$TEST_TMPDIR/git-shim"
GIT_CALL_LOG="$TEST_TMPDIR/git-calls"
mkdir -p "$GIT_SHIM_DIR"
GIT_SHIM_DIR="$(cd "$GIT_SHIM_DIR" && pwd)"
cat >"$GIT_SHIM_DIR/git" <<EOF
#!/usr/bin/env bash
printf 'x' >>"$GIT_CALL_LOG"
exec "$(command -v git)" "\$@"
EOF
chmod +x "$GIT_SHIM_DIR/git"
: >"$GIT_CALL_LOG"
many_leases="git push"
for i in 1 2 3 4 5 6 7 8; do
  many_leases="$many_leases --force-with-lease=ref$i:$SHA1_OID"
done
run "eight pinned leases (all allowed)" "$many_leases origin main" 0 "PATH=$GIT_SHIM_DIR:$PATH"
git_calls=$(wc -c <"$GIT_CALL_LOG" | tr -d ' ')
if [[ "$git_calls" == 1 ]]; then
  ok "width probe runs once for eight lease expectations (git invocations: 1)"
else
  bad "width probe should run once for eight lease expectations, ran $git_calls times"
fi
run "git push --force-with-lease=main: (empty expect means ref must not exist, allowed)" "git push --force-with-lease=main: origin main" 0
run "git push --force-with-lease --force-if-includes (mitigated, allowed)" "git push --force-with-lease --force-if-includes" 0
run "git push --force-with-lease=main --force-if-includes (mitigated, allowed)" "git push --force-with-lease=main --force-if-includes origin main" 0
run "git push --force-if-includes alone (no lease, git no-ops it, allowed)" "git push --force-if-includes origin main" 0
run "git push --force-w (unique abbrev of the lease flag, blocked)" "git push --force-w" 2
run "git push --force-w=main:<40-hex> (abbrev flag with full object id, allowed)" "git push --force-w=main:$SHA1_OID origin main" 0
run "git push --force-w --force-i (both abbreviated, mitigated, allowed)" "git push --force-w --force-i" 0
run "git push --force-with-lease --dry-run (preview updates nothing, allowed)" "git push --force-with-lease --dry-run" 0
run "git push --force-with-lease -- --force-if-includes (after --, operand not flag, blocked)" "git push --force-with-lease -- --force-if-includes" 2
run "git push --force-with-lease --force-if-includes --no-force-if-includes (negated mitigation, blocked)" "git push --force-with-lease --force-if-includes --no-force-if-includes origin main" 2
run "git push --force-with-lease --no-force-if-includes --force-if-includes (re-armed mitigation, allowed)" "git push --force-with-lease --no-force-if-includes --force-if-includes origin main" 0
run "git push --force-with-lease --force-i --no-force-i (abbreviated negation, blocked)" "git push --force-with-lease --force-i --no-force-i origin main" 2
run "git push --force-with-lease --force-if-includes --no-force-w (lease negation does not clear the mitigation, allowed)" "git push --force-with-lease --force-if-includes --no-force-w origin main" 0
run "git push --force-with-lease --no-force-with-lease (lease negated, not a lease push, allowed)" "git push --force-with-lease --no-force-with-lease origin main" 0
run "git push --force-with-lease --no-force-with-lease --force-with-lease (lease re-armed, blocked)" "git push --force-with-lease --no-force-with-lease --force-with-lease origin main" 2
run "git push --no-force-with-lease alone (nothing to negate, allowed)" "git push --no-force-with-lease origin main" 0
run "git push pinned lease then --no-force-with-lease (stated expectation negated, allowed)" "git push --force-with-lease=main:$SHA1_OID --no-force-with-lease origin main" 0
run "git push movable lease then --no-force-with-lease (git cancels every previous lease, allowed)" "git push --force-with-lease=main:origin/main --no-force-with-lease origin main" 0
run "git push movable lease, negated, then re-stated (claims re-staked, blocked)" "git push --force-with-lease=main:origin/main --no-force-with-lease --force-with-lease=main:origin/main origin main" 2
run "git push bare + pinned lease over two refs (bare fallback still governs 'other', blocked)" "git push --force-with-lease --force-with-lease=refs/heads/main:$SHA1_OID origin main other" 2
run "git push pinned then bare (order does not rescue the bare fallback, blocked)" "git push --force-with-lease=refs/heads/main:$SHA1_OID --force-with-lease origin main other" 2
run "git push bare + pinned + --force-if-includes (mitigation covers the fallback, allowed)" "git push --force-with-lease --force-with-lease=refs/heads/main:$SHA1_OID --force-if-includes origin main other" 0
run "git push lease pinned to a remote-tracking name (movable at push time, blocked)" "git push --force-with-lease=refs/heads/main:refs/remotes/origin/main origin main" 2
run "git push lease pinned to origin/main shorthand (movable, blocked)" "git push --force-with-lease=main:origin/main origin main" 2
run "git push lease pinned to HEAD (movable, blocked)" "git push --force-with-lease=main:HEAD origin main" 2
run "git push lease pinned to an abbreviated object id (a ref of that name wins, blocked)" "git push --force-with-lease=main:abc123 origin main" 2
run "git push lease pinned to a 4-hex expect that is also a valid ref name (blocked)" "git push --force-with-lease=main:dead origin main" 2
run "git push lease pinned to a 39-hex expect (one short of full width, blocked)" "git push --force-with-lease=main:012345678901234567890123456789012345678 origin main" 2
run "git push lease pinned to a movable name + --force-if-includes (git no-ops the mitigation here, blocked)" "git push --force-with-lease=main:origin/main --force-if-includes origin main" 2
run "git push lease pinned to a 3-char expect (too short to be an object id, blocked)" "git push --force-with-lease=main:abc origin main" 2
run "git push --force-with-lease --force-if-includes --no-dry-run (dry-run negation does not clear the mitigation, allowed)" "git push --force-with-lease --force-if-includes --no-dry-run origin main" 0
run "git push pinned lease + --no-force-if-includes (stated expectation stands without the mitigation, allowed)" "git push --force-with-lease=main:$SHA1_OID --no-force-if-includes origin main" 0
run "git push same ref pinned first, movable second (git uses the first, allowed)" "git push --force-with-lease=main:$SHA1_OID --force-with-lease=main:origin/main origin main" 0
run "git push pinned main:<sha> then equivalent refs/heads/main spelling (allowed)" "git push --force-with-lease=main:$SHA1_OID --force-with-lease=refs/heads/main:origin/main origin main" 0
run "git push same ref movable first, pinned second (git uses the first, blocked)" "git push --force-with-lease=main:origin/main --force-with-lease=main:$SHA1_OID origin main" 2
run "git push same ref no-expect first, pinned second (first is tracking-based, blocked)" "git push --force-with-lease=main --force-with-lease=main:$SHA1_OID origin main" 2
run "git push same ref no-expect first, pinned second, mitigated (allowed)" "git push --force-with-lease=main --force-with-lease=main:$SHA1_OID --force-if-includes origin main" 0
run "git push different refs, one pinned one movable (both entries live, blocked)" "git push --force-with-lease=main:$SHA1_OID --force-with-lease=other:origin/other origin main other" 2
# shellcheck disable=SC2016  # '$(' is the substitution syntax being asserted absent, not an expansion
for lease_case in "--force-with-lease=main:origin/main" "--force-with-lease"; do
  lease_msg=$(cd "$REPO_SHA1" && bash "$HOOK" <<<"$(command_json "git push $lease_case origin main")" 2>&1)
  assert_absent "lease block message ($lease_case) prescribes no command substitution" \
    "$lease_msg" '$('
  assert_contains "lease block message ($lease_case) prescribes a resolved literal object id" \
    "$lease_msg" '<full-sha>'
done

UNPIN=CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_UNPINNED_LEASE
run "unpinned_lease unset: --force-with-lease --force-if-includes (allowed)" "git push --force-with-lease --force-if-includes origin main" 0
run "unpinned_lease=allow: --force-with-lease --force-if-includes (allowed)" "git push --force-with-lease --force-if-includes origin main" 0 "$UNPIN=allow"
run "unpinned_lease=allow: empty expect (allowed)" "git push --force-with-lease=main: origin main" 0 "$UNPIN=allow"
run "unpinned_lease=deny (unknown value acts as allow): unpinned lease (allowed)" "git push --force-with-lease --force-if-includes origin main" 0 "$UNPIN=deny"
run "unpinned_lease=BLOCK (case differs, acts as allow): unpinned lease (allowed)" "git push --force-with-lease --force-if-includes origin main" 0 "$UNPIN=BLOCK"
run "unpinned_lease=allow: pinned full sha (allowed)" "git push --force-with-lease=main:$SHA1_OID origin main" 0 "$UNPIN=allow"
run "unpinned_lease=block: --force-with-lease --force-if-includes (blocked)" "git push --force-with-lease --force-if-includes origin main" 2 "$UNPIN=block"
run "unpinned_lease=block: --force-with-lease=main --force-if-includes (blocked)" "git push --force-with-lease=main --force-if-includes origin main" 2 "$UNPIN=block"
run "unpinned_lease=block: --force-w --force-i (abbreviated, blocked)" "git push --force-w --force-i origin main" 2 "$UNPIN=block"
run "unpinned_lease=block: empty expect (blocked)" "git push --force-with-lease=main: origin main" 2 "$UNPIN=block"
run "unpinned_lease=block: bare + pinned + --force-if-includes (bare fallback, blocked)" "git push --force-with-lease --force-with-lease=refs/heads/main:$SHA1_OID --force-if-includes origin main other" 2 "$UNPIN=block"
run "unpinned_lease=block: pinned full sha (allowed)" "git push --force-with-lease=main:$SHA1_OID origin main" 0 "$UNPIN=block"
run "unpinned_lease=block: pinned full sha + --force-if-includes (allowed)" "git push --force-with-lease=main:$SHA1_OID --force-if-includes origin main" 0 "$UNPIN=block"
run "unpinned_lease=block: --force-if-includes alone, no lease (allowed)" "git push --force-if-includes origin main" 0 "$UNPIN=block"
run "unpinned_lease=block: lease negated (allowed)" "git push --force-with-lease=main: --no-force-with-lease origin main" 0 "$UNPIN=block"
run "unpinned_lease=block: unpinned lease under a dry run (allowed)" "git push --force-with-lease --force-if-includes --dry-run origin main" 0 "$UNPIN=block"
run "unpinned_lease=block + allow-list push-lease-unsafe (allowed)" "git push --force-with-lease --force-if-includes origin main" 0 "$UNPIN=block" CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=push-lease-unsafe

for unpin_value in allow block; do
  for strict_case in "--force-with-lease --force-if-includes" "--force-with-lease=main:" "--force-with-lease" "--force" "-f" "+HEAD:main"; do
    [[ "$unpin_value" == allow && ("$strict_case" == *force-if-includes || "$strict_case" == *main:) ]] && continue
    guard_invoke --command "git push $strict_case origin main" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" -- "$UNPIN=$unpin_value"
    assert_exit "unpinned_lease=$unpin_value: '$strict_case' blocks" 2 "$GUARD_RC"
    assert_contains "unpinned_lease=$unpin_value: '$strict_case' message names the pinned form" "$GUARD_ERR" "--force-with-lease=<ref>:<full-sha>"
    assert_absent "unpinned_lease=$unpin_value: '$strict_case' message names no unpinned form" "${GUARD_ERR%%Do not retry*}" "force-if-includes"
  done
done
guard_invoke --command "git push --force-with-lease --force-if-includes origin main" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" -- "$UNPIN=block"
assert_contains "unpinned_lease=block: message names the option that set it" "$GUARD_ERR" "block_dangerous_git_unpinned_lease"

bdg_team_repo() {
  git init -q --object-format=sha1 "$1" || bad "fixture: could not create $1"
  mkdir -p "$1/docs/conventions"
  printf '%s\n' "$2" >"$1/docs/conventions/guardrails.yaml"
  git -C "$1" add docs/conventions/guardrails.yaml
  git -C "$1" -c user.name=t -c user.email=t@example.invalid commit -q -m team ||
    bad "fixture: could not commit in $1"
  git -C "$1" update-ref refs/remotes/origin/main HEAD
  git -C "$1" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
}
REPO_TEAM_BLOCK="$TEST_TMPDIR/repo-team-block"
REPO_TEAM_ALLOW="$TEST_TMPDIR/repo-team-allow"
REPO_TEAM_BAD="$TEST_TMPDIR/repo-team-bad"
REPO_TEAM_WT="$TEST_TMPDIR/repo-team-worktree-only"
bdg_team_repo "$REPO_TEAM_BLOCK" "unpinned_lease: block"
bdg_team_repo "$REPO_TEAM_ALLOW" "unpinned_lease: allow"
bdg_team_repo "$REPO_TEAM_BAD" "unpinned_lease: deny"
git init -q --object-format=sha1 "$REPO_TEAM_WT"
mkdir -p "$REPO_TEAM_WT/docs/conventions"
printf 'unpinned_lease: block\n' >"$REPO_TEAM_WT/docs/conventions/guardrails.yaml"
run_in "$REPO_TEAM_BLOCK" "team unpinned_lease: block: --force-with-lease --force-if-includes (blocked)" "git push --force-with-lease --force-if-includes origin main" 2
run_in "$REPO_TEAM_BLOCK" "team unpinned_lease: block: empty expect (blocked)" "git push --force-with-lease=main: origin main" 2
run_in "$REPO_TEAM_BLOCK" "team unpinned_lease: block: pinned full sha (allowed)" "git push --force-with-lease=main:$SHA1_OID origin main" 0
run_in "$REPO_TEAM_BLOCK" "team unpinned_lease: block: plain push (allowed)" "git push origin main" 0
guard_invoke --command "git push --force-with-lease --force-if-includes origin main" --cwd "$REPO_TEAM_BLOCK" --chdir "$REPO_TEAM_BLOCK"
assert_contains "team unpinned_lease: block: message names the pinned form" "$GUARD_ERR" "--force-with-lease=<ref>:<full-sha>"
assert_contains "team unpinned_lease: block: message names the file that set it" "$GUARD_ERR" "docs/conventions/guardrails.yaml"
run_in "$REPO_TEAM_ALLOW" "team unpinned_lease: allow: unpinned lease (allowed)" "git push --force-with-lease --force-if-includes origin main" 0
run_in "$REPO_TEAM_ALLOW" "team unpinned_lease: allow + option block: either layer blocks (blocked)" "git push --force-with-lease --force-if-includes origin main" 2 "$UNPIN=block"
run_in "$REPO_TEAM_WT" "team file only in the working tree does not count (allowed)" "git push --force-with-lease --force-if-includes origin main" 0
guard_invoke --command "git push --force-with-lease --force-if-includes origin main" --cwd "$REPO_TEAM_BAD" --chdir "$REPO_TEAM_BAD"
assert_exit "team unpinned_lease: an unknown value keeps the default (allowed)" 0 "$GUARD_RC"
assert_contains "team unpinned_lease: an unknown value says so" "$GUARD_ERR" "not allow or block"

run "git push (plain, allowed)" "git push" 0
run "git push -u origin main (allowed)" "git push -u origin main" 0
run "git push -o f (option value f, allowed)" "git push -o f origin main" 0
run "git push -ofoo (attached option value, allowed)" "git push -ofoo origin main" 0
run "git push --dry-run --force (push dry run disarms, allowed)" "git push --dry-run --force origin main" 0
run "git push -n -f (short dry run disarms, allowed)" "git push -n -f origin main" 0
run "git push --dry-run --no-dry-run --force (negated dry run, blocked)" "git push --dry-run --no-dry-run --force origin main" 2
run "git push --mi backup (abbreviated mirror, blocked)" "git push --mi backup" 2
run "git push --m backup (shortest unique mirror abbrev, blocked)" "git push --m backup" 2
run "cd x && git push --force (compound, blocked)" "cd x && git push --force" 2
run "quoted push --force prose (allowed)" 'echo "git push --force is banned"' 0

run "git reset --hard (blocked)" "git reset --hard" 2
run "git reset --h HEAD (abbreviated hard, blocked)" "git reset --h HEAD" 2
run "git reset --ha HEAD (abbreviated hard, blocked)" "git reset --ha HEAD" 2
run "git reset --hard HEAD~1 (blocked)" "git reset --hard HEAD~1" 2
run "git reset --soft HEAD~1 (allowed)" "git reset --soft HEAD~1" 0
run "git reset (mixed, allowed)" "git reset" 0
run "git reset --keep (allowed)" "git reset --keep HEAD~1" 0
run "git reset --pathspec-from paths (abbreviated value skipped, allowed)" "git reset --pathspec-from paths" 0
run "git commit -m 'reset --hard' (message literal, allowed)" "git commit -m 'reset --hard'" 0

run "git clean -f (blocked)" "git clean -f" 2
run "git clean -fd (blocked)" "git clean -fd" 2
run "git clean -fdx (blocked)" "git clean -fdx" 2
run "git clean -fen (e absorbs n as its value, blocked)" "git clean -fen" 2
run "git clean -fe -n (trailing e absorbs -n, blocked)" "git clean -fe -n" 2
run "git clean -nef (dry-run before e, allowed)" "git clean -nef" 0
run "git clean --force (blocked)" "git clean --force" 2
run "git clean -n (dry run, allowed)" "git clean -n" 0
run "git clean -nd (dry run bundle, allowed)" "git clean -nd" 0 # spellchecker:disable-line
run "git clean -n -fd (dry run disarms force, allowed)" "git clean -n -fd" 0
run "git clean -fdn (dry run in force bundle, allowed)" "git clean -fdn" 0
run "git clean --dry-run -f (long dry run, allowed)" "git clean --dry-run -f" 0
run "git clean -f -e --dry-run (dry-run as exclude value, blocked)" "git clean -f -e --dry-run" 2
run "git clean --f (abbreviated force, blocked)" "git clean --f" 2
run "git clean -f -- --dry-run (dry-run pathspec after --, blocked)" "git clean -f -- --dry-run" 2
run "git clean --dry-run --no-dry-run -f (negated dry run, blocked)" "git clean --dry-run --no-dry-run -f" 2
run "git clean --no-dry-run -n -f (dry run after negation, allowed)" "git clean --no-dry-run -n -f" 0
run "git clean -f --ex --dry-run (abbrev exclude eats dry-run, blocked)" "git clean -f --ex --dry-run" 2

SCRATCH_REPO="$TEMP_TMPDIR/scratch"
mkdir -p "$SCRATCH_REPO/sub"
git init -q "$SCRATCH_REPO" || bad "fixture: could not create the temp scratch repository"
run_in "$SCRATCH_REPO" "temp scratch repo: git reset --hard (allowed)" "git reset --hard" 0
run_in "$SCRATCH_REPO" "temp scratch repo: git reset --hard HEAD~1 (allowed)" "git reset --hard HEAD~1" 0
run_in "$SCRATCH_REPO" "temp scratch repo: git clean -fdx (allowed)" "git clean -fdx" 0
run_in "$SCRATCH_REPO" "temp scratch repo: git clean --force (allowed)" "git clean --force" 0
run_in "$SCRATCH_REPO/sub" "temp scratch repo: from a subdirectory (allowed)" "git reset --hard" 0
run "git -C <temp scratch repo> reset --hard from a repository outside temp (allowed)" "git -C $SCRATCH_REPO reset --hard" 0
run "git -C <temp scratch repo> clean -fd from a repository outside temp (allowed)" "git -C $SCRATCH_REPO clean -fd" 0
expect_both "temp scratch repo: reset --hard allowed under the dispatcher too" 0 \
  --command "git reset --hard" --cwd "$SCRATCH_REPO" --chdir "$SCRATCH_REPO"
run "git reset --hard in a repository outside the temp directory (blocked)" "git reset --hard" 2
run_in "$SCRATCH_REPO" "temp scratch repo: git -C <repo outside temp> reset --hard (blocked)" "git -C $REPO_SHA1 reset --hard" 2
run_in "$SCRATCH_REPO" "temp scratch repo: --work-tree outside temp (blocked)" "git --work-tree=$REPO_SHA1 reset --hard" 2
run_in "$SCRATCH_REPO" "temp scratch repo: cd elsewhere first (blocked)" "cd $REPO_SHA1 && git reset --hard" 2
run_in "$SCRATCH_REPO" "temp scratch repo: an escaped cd elsewhere first (blocked)" "c\\d $REPO_SHA1 && git reset --hard" 2
run_in "$SCRATCH_REPO" "temp scratch repo: a GIT_ name built from a variable (blocked)" \
  "P=GIT; export \${P}_DIR=$REPO_SHA1/.git; git reset --hard" 2
run_in "$SCRATCH_REPO" "temp scratch repo: a quoted git word (blocked)" "'git' reset --hard" 2
run_in "$SCRATCH_REPO" "temp scratch repo: a cd after the reset still keeps the block (blocked)" "git clean -fd; cd .." 2
run_in "$SCRATCH_REPO" "temp scratch repo: a GIT_DIR prefix (blocked)" "GIT_DIR=$REPO_SHA1/.git git reset --hard" 2
run_in "$SCRATCH_REPO" "temp scratch repo: GIT_WORK_TREE exported first (blocked)" "export GIT_WORK_TREE=$REPO_SHA1; git clean -fd" 2
run_in "$SCRATCH_REPO" "temp scratch repo: -c core.worktree (blocked)" "git -c core.worktree=$REPO_SHA1 reset --hard" 2
run_in "$SCRATCH_REPO" "temp scratch repo: a wrapper ahead of git (blocked)" "env git reset --hard" 2
run_in "$SCRATCH_REPO" "temp scratch repo: an inline alias (blocked)" "git -c alias.rh='reset --hard' rh" 2
run_in "$SCRATCH_REPO" "temp scratch repo: HOME under the temp root (blocked)" "git reset --hard" 2 "HOME=$TEMP_TMPDIR"
run_in "$NOT_A_REPO" "not a repository under the temp directory (probe fails, blocked)" "git reset --hard" 2
case "${TMPDIR:-}|${TMP:-}|${TEMP:-}" in
  */var/tmp*) ;;
  *)
    if [[ -d /var/tmp && -w /var/tmp ]] && VAR_TMP_REPO="$(mktemp -d /var/tmp/block-dangerous-git-test.XXXXXX)"; then
      if git init -q "$VAR_TMP_REPO"; then
        run_in "$VAR_TMP_REPO" "a repository under /var/tmp (blocked)" "git reset --hard" 2
      else
        bad "fixture: could not create the /var/tmp repository"
      fi
      rm -rf "$VAR_TMP_REPO"
    fi
    ;;
esac
expect "temp scratch repo: the PowerShell tool keeps the block" 2 \
  --tool PowerShell --command "git reset --hard" --cwd "$SCRATCH_REPO" --chdir "$SCRATCH_REPO"
KEPT_MAIN="$TEST_TMPDIR/kept-main"
if git init -q "$KEPT_MAIN" &&
  git -C "$KEPT_MAIN" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false \
    commit -q --allow-empty -m init &&
  git -C "$KEPT_MAIN" worktree add -q "$TEMP_TMPDIR/linked" 2>/dev/null; then
  run_in "$TEMP_TMPDIR/linked" "a linked worktree under temp whose repository is outside it (blocked)" "git reset --hard" 2
else
  bad "fixture: could not create a linked worktree under the temp directory"
fi

run "git checkout . (blocked)" "git checkout ." 2
run "git checkout -- . (blocked)" "git checkout -- ." 2
run "git checkout .github/workflows (path-scoped, allowed)" "git checkout .github/workflows" 0
run "git checkout main (branch switch, allowed)" "git checkout main" 0
run "git checkout -b feat/x (new branch, allowed)" "git checkout -b feat/x" 0
run "git restore . (blocked)" "git restore ." 2
run "git restore -- . (blocked)" "git restore -- ." 2
run "git restore --worktree . (blocked)" "git restore --worktree ." 2
run "git restore --staged --worktree . (blocked)" "git restore --staged --worktree ." 2
run "git restore --staged . (index-only, allowed)" "git restore --staged ." 0
run "git restore path/file (path-scoped, allowed)" "git restore path/file" 0
run "git restore --source HEAD~1 file (source value, allowed)" "git restore --source HEAD~1 file" 0
run "git checkout :/ (root-magic pathspec, blocked)" "git checkout :/" 2
run "git restore :/ (root-magic pathspec, blocked)" "git restore :/" 2
run "git restore ':(top)' (top-magic pathspec, blocked)" "git restore ':(top)'" 2
run "git restore ':(literal,top)' (reordered top magic, blocked)" "git restore ':(literal,top)'" 2
run "git restore ':(literal)x' (non-top magic, allowed)" "git restore ':(literal)x'" 0
run "git restore ':(top)src/a' (top magic with subpath, allowed)" "git restore ':(top)src/a'" 0
run "git restore ':(top,glob)**' (glob-all top, blocked)" "git restore ':(top,glob)**'" 2
run "git restore '*' (bare wildcard-all, blocked)" "git restore '*'" 2
run "git restore --staged --w . (abbrev worktree, blocked)" "git restore --staged --w ." 2
run "git checkout -- . (dot after end-of-options, blocked)" "git checkout -- ." 2
run "git checkout -- -f (pathspec named -f, allowed)" "git checkout -- -f" 0
run "git reset -- --hard (pathspec named --hard, allowed)" "git reset -- --hard" 0
run "git checkout --pathspec-from-file=paths (unverifiable pathspec file, blocked)" "git checkout --pathspec-from-file=paths" 2
run "git restore --pathspec-from-file paths (unverifiable pathspec file, blocked)" "git restore --pathspec-from-file paths" 2
run "git checkout --pathspec-from paths (abbreviated pathspec file, blocked)" "git checkout --pathspec-from paths" 2
run "git restore --pathspec-fr paths (shortest unique abbreviation, blocked)" "git restore --pathspec-fr paths" 2
run "git restore --pathspec-from=paths (abbreviated = form, blocked)" "git restore --pathspec-from=paths" 2
run "git checkout --pathspec-file-nul (boolean flag alone, allowed)" "git checkout --pathspec-file-nul" 0
run "git restore ':/*' (root-magic wildcard, blocked)" "git restore ':/*'" 2
run "git restore ':/**' (root-magic recursive wildcard, blocked)" "git restore ':/**'" 2
run "git checkout ':/*' (root-magic wildcard, blocked)" "git checkout ':/*'" 2
run "git restore ':/src' (root magic with subpath, allowed)" "git restore ':/src'" 0
run "git restore ./ (dot-slash worktree discard, blocked)" "git restore ./" 2
run "git restore .. (parent-dir discard, blocked)" "git restore .." 2
run "git checkout -- ./ (dot-slash after end-of-options, blocked)" "git checkout -- ./" 2
run "git restore '?*' (question-mark wildcard-all, blocked)" "git restore '?*'" 2
run "git checkout '?*' (question-mark wildcard-all, blocked)" "git checkout '?*'" 2
run "git restore './*' (dot-slash wildcard-all, blocked)" "git restore './*'" 2
run "git restore ':/?*' (root-magic question wildcard, blocked)" "git restore ':/?*'" 2
run "git restore '*.md' (extension-scoped wildcard, allowed)" "git restore '*.md'" 0
run "git restore ':(exclude)zzz' (exclude-only pathspec, blocked)" "git restore ':(exclude)zzz'" 2
run "git checkout ':!zzz' (exclude-only short magic, blocked)" "git checkout ':!zzz'" 2
run "git restore ':^zzz' (exclude-only caret magic, blocked)" "git restore ':^zzz'" 2
run "git restore ':(exclude)sub' root.txt (positive scopes exclude, allowed)" "git restore ':(exclude)sub' root.txt" 0
run "git checkout main ':!docs' (tree-ish plus exclude-only, blocked)" "git checkout main ':!docs'" 2
run "git checkout HEAD -- ':!docs' (tree-ish, exclude after --, blocked)" "git checkout HEAD -- ':!docs'" 2
run "git checkout main ':!docs' src/ (positive path scopes, allowed)" "git checkout main ':!docs' src/" 0
run "git checkout ':!a' src/ (exclude then positive, allowed)" "git checkout ':!a' src/" 0
run "git restore --conflict merge ':(exclude)docs' (option value not positive, blocked)" "git restore --conflict merge ':(exclude)docs'" 2
run "git restore --c merge ':(exclude)docs' (abbrev conflict value, blocked)" "git restore --c merge ':(exclude)docs'" 2
run "git restore --so HEAD ':(exclude)docs' (abbrev source value, blocked)" "git restore --so HEAD ':(exclude)docs'" 2
run "git restore --so HEAD file (abbrev source, scoped, allowed)" "git restore --so HEAD file" 0
run "git checkout --c merge HEAD ':!docs' (abbrev conflict value, blocked)" "git checkout --c merge HEAD ':!docs'" 2
run "git restore ':' (bare no-pathspec marker, blocked)" "git restore ':'" 2
run "git restore '::' (double-colon marker, blocked)" "git restore '::'" 2
run "git checkout ':(literal)' (empty non-top magic, blocked)" "git checkout ':(literal)'" 2
run "git checkout ':(glob)' (empty glob magic, blocked)" "git checkout ':(glob)'" 2
run "git checkout -f (forced discard, blocked)" "git checkout -f" 2
run "git checkout --force main (forced switch, blocked)" "git checkout --force main" 2
run "git checkout --f main (abbreviated force, blocked)" "git checkout --f main" 2
run "git checkout -bf (attached branch name f, allowed)" "git checkout -bf" 0
run "git switch -f main (forced switch, blocked)" "git switch -f main" 2
run "git switch --discard-changes main (blocked)" "git switch --discard-changes main" 2
run "git switch --di other (shortest discard abbrev, blocked)" "git switch --di other" 2
run "git switch --dis other (discard abbrev, blocked)" "git switch --dis other" 2
run "git switch --detach main (detach, not discard, allowed)" "git switch --detach main" 0
run "git switch --de main (detach abbrev, allowed)" "git switch --de main" 0
run "git switch main (plain switch, allowed)" "git switch main" 0
run "git switch -c feat/x (create, allowed)" "git switch -c feat/x" 0
run "git switch -cfix (attached branch name with f, allowed)" "git switch -cfix" 0
run "git switch -Cfix (attached force-create name, allowed)" "git switch -Cfix" 0
run "git switch -cfix -f (force after attached value, blocked)" "git switch -cfix -f" 2

run "git branch -D feat/x (reflog-recoverable, allowed)" "git branch -D feat/x" 0
run "git branch -d feat/x (safe delete, allowed)" "git branch -d feat/x" 0
run "git status (read-only, allowed)" "git status" 0
run "empty command (allowed)" "" 0

run "git push \"--force\" (quoted flag, blocked)" 'git push "--force"' 2
run "git push --for'ce' (partial-quote flag, blocked)" "git push --for'ce'" 2
run "\"git\" push --force (quoted executable, blocked)" '"git" push --force' 2
run "git \$'--force' push? no — push \$'--force' (ANSI-C flag, blocked)" "git push \$'--force'" 2
run "echo git push --force (git as argument, allowed)" "echo git push --force" 0
run "echo \"a && git reset --hard\" (operator in quotes, allowed)" 'echo "a && git reset --hard"' 0
run "grep 'git clean -f' notes.md (quoted pattern, allowed)" "grep 'git clean -f' notes.md" 0
run "git -C . push --force (arg-consuming global, blocked)" "git -C . push --force" 2
run "env -i git push --force (wrapper, blocked)" "env -i git push --force" 2
run "env -S 'git push --force' (split-string, blocked)" "env -S 'git push --force'" 2
run "env -S quoted flag (inner-quote split-string, blocked)" "env -S 'git push \"--force\"'" 2
run "bash -lc 'git reset --hard' (shell -c wrapper, blocked)" "bash -lc 'git reset --hard'" 2
run "sh -c 'git push --force' (shell -c wrapper, blocked)" "sh -c 'git push --force'" 2
run "bash -c compound (wrapped operator chain, blocked)" "bash -c 'git status && git clean -fd'" 2
run "bash -c 'git status' (wrapped read-only, allowed)" "bash -c 'git status'" 0
run "bash script.sh (script file, not -c, allowed)" "bash script.sh" 0
run "wsl git reset --hard (blocked)" "wsl git reset --hard" 2
run "wsl.exe -e git reset --hard (blocked)" "wsl.exe -e git reset --hard" 2
run "wsl git clean -fdx (blocked)" "wsl git clean -fdx" 2
run "wsl.exe -- git push --force origin main (blocked)" "wsl.exe -- git push --force origin main" 2
run "WSL.EXE -d Ubuntu -u root --cd / git reset --hard (run options, blocked)" \
  "WSL.EXE -d Ubuntu -u root --cd / git reset --hard" 2
run "wsl --shell-type none git reset --hard (blocked)" "wsl --shell-type none git reset --hard" 2
run "wsl -e sh -c 'git reset --hard' (nested shell, blocked)" "wsl -e sh -c 'git reset --hard'" 2
run "wsl bash -c 'git reset --hard' (default shell keeps the nested operand, blocked)" \
  "wsl bash -c 'git reset --hard'" 2
run "wsl ~ git reset --hard (legacy home argument, blocked)" "wsl ~ git reset --hard" 2
run "wsl git status '&&' git clean -fd (bare operator reaches the distro shell, blocked)" \
  "wsl git status '&&' git clean -fd" 2
run "wsl 'git status && git clean -fd' (one quoted command word, allowed)" \
  "wsl 'git status && git clean -fd'" 0
run "wsl --bogus git reset --hard (unknown option stepped over, blocked)" "wsl --bogus git reset --hard" 2
run "wsl -e git commit -m 'a; git reset --hard' (exec argv keeps the message, allowed)" \
  "wsl -e git commit -m 'a; git reset --hard'" 0
run "wsl echo hi (allowed)" "wsl echo hi" 0
run "wsl git status (allowed)" "wsl git status" 0
run "wsl --install -d Ubuntu (management verb, allowed)" "wsl --install -d Ubuntu" 0
run "wsl (no command line, allowed)" "wsl" 0
run "env --unset FOO git push --force (two-word unset, blocked)" "env --unset FOO git push --force" 2
run "bash -O extglob -c 'git reset --hard' (shopt operand, blocked)" "bash -O extglob -c 'git reset --hard'" 2
run "bash --rcfile /dev/null -c 'git reset --hard' (rcfile operand, blocked)" "bash --rcfile /dev/null -c 'git reset --hard'" 2
run "bash --init-file rc -c 'git checkout .' (init-file operand, blocked)" "bash --init-file rc -c 'git checkout .'" 2
run "if true; then git reset --hard; fi (then-body, blocked)" "if true; then git reset --hard; fi" 2
run "while true; do git clean -fd; done (do-body, blocked)" "while true; do git clean -fd; done" 2
run "if false; then :; else git push --force; fi (else-body, blocked)" "if false; then :; else git push --force; fi" 2
run "if git reset --hard; then :; fi (if-condition, blocked)" "if git reset --hard; then :; fi" 2
run "git reset --hard>/tmp/out (attached redirection, blocked)" "git reset --hard>/tmp/out" 2
run "git reset --hard 2>&1 (fd-dup redirection, blocked)" "git reset --hard 2>&1" 2
run "git checkout . >log (redirect after dot, blocked)" "git checkout . >log" 2
run "git clean -f > -n (redirect target not a dry-run flag, blocked)" "git clean -f > -n" 2
run "git push origin main >push.log (redirect target dropped, allowed)" "git push origin main >push.log" 0
run "cat <(git reset --hard) (process substitution, blocked)" "cat <(git reset --hard)" 2
run "diff <(git status) <(git reset --hard) (second substitution, blocked)" "diff <(git status) <(git reset --hard)" 2
run "cat <(git status) (safe substitution, allowed)" "cat <(git status)" 0
run "a=(x)#; git reset --hard (array assignment, blocked)" "a=(x)#; git reset --hard" 2
run "@(x)#; git reset --hard (extglob, blocked)" "@(x)#; git reset --hard" 2
run "@(a|b)#; git reset --hard (extglob alternation, blocked)" "@(a|b)#; git reset --hard" 2
run "f@()#' then a later line (function definition comment, blocked)" $'f@()#\'\n{ :; }\ngit reset --hard' 2
run "a=(x y) git reset --hard (command after an array assignment, blocked)" "a=(x y) git reset --hard" 2
run "a=(\$(git reset --hard)) (substitution inside an array assignment, blocked)" "a=(\$(git reset --hard))" 2
run "f@() { git reset --hard; }; f@ (function name ending in @, blocked)" "f@() { git reset --hard; }; f@" 2
run "!(git reset --hard) (negated subshell, blocked)" "!(git reset --hard)" 2
run "echo \${x#*(}; case x in x) git reset --hard;; esac (literal ( in \${…}, blocked)" \
  "echo \${x#*(}; case x in x) git reset --hard;; esac" 2
run "echo \$(:)#; git reset --hard (command substitution, blocked)" "echo \$(:)#; git reset --hard" 2
run "echo \$((1))#; git reset --hard (arithmetic expansion, blocked)" "echo \$((1))#; git reset --hard" 2
run "echo \$(:;:)#; git reset --hard (separator inside the substitution, blocked)" "echo \$(:;:)#; git reset --hard" 2
run "echo \`:\`#; git reset --hard (backtick substitution, blocked)" "echo \`:\`#; git reset --hard" 2
run "cat <(:)#; git reset --hard (process substitution, blocked)" "cat <(:)#; git reset --hard" 2
run "echo \`#\`; git reset --hard (comment inside backticks, blocked)" "echo \`#\`; git reset --hard" 2
run "echo \`'\`; git reset --hard #' (quote inside backticks, blocked)" "echo \`'\`; git reset --hard #'" 2
run "echo \$(case x in x) :;; esac)#; git reset --hard (case inside a substitution, blocked)" \
  "echo \$(case x in x) :;; esac)#; git reset --hard" 2
run "a=(\$(case x in x)#' then a later line (case pattern comment, blocked)" \
  $'a=($(case x in x)#\'\ngit reset --hard;; esac))' 2
run "echo @(x;y)#; git reset --hard (separator inside an extglob, blocked)" "echo @(x;y)#; git reset --hard" 2
run "a=(x⏎y)#; git reset --hard (newline inside an array assignment, blocked)" $'a=(x\ny)#; git reset --hard' 2
run "!(x)#; git reset --hard (extglob-on reading, blocked)" "!(x)#; git reset --hard" 2
run "f@()#; git reset --hard (extglob-on reading, blocked)" "f@()#; git reset --hard" 2
run "!(x)##; git reset --hard (second # in the extglob word, blocked)" "!(x)##; git reset --hard" 2
run "!(x)#' then a quote closing on the next line (extglob-on reading, blocked)" $'!(x)#\'\n\'; git reset --hard' 2
run "!(x)#; git backslash-newline reset --hard (extglob-on reading, blocked)" $'!(x)#; git \\\nreset --hard' 2
run "echo \$(:) #; git reset --hard (comment after whitespace, allowed)" "echo \$(:) #; git reset --hard" 0
run "echo \$((case))#; git reset --hard (case as an arithmetic variable, blocked)" "echo \$((case))#; git reset --hard" 2
run "a=( \$((case)) )#; git reset --hard (arithmetic case inside an array assignment, blocked)" \
  "a=( \$((case)) )#; git reset --hard" 2
run "case x in x) echo \$((esac))#; git reset --hard;; esac (arithmetic esac in a case arm, blocked)" \
  "case x in x) echo \$((esac))#; git reset --hard;; esac" 2
run "echo \`# \\\`; git reset --hard⏎:\` (escaped backtick inside a backtick comment, allowed)" \
  $'echo `# \\`; git reset --hard\n:`' 0
run "echo \`# \\\\\\\\\`; git reset --hard⏎:\` (backtick after an escaped backslash closes it, blocked)" \
  $'echo `# \\\\`; git reset --hard\n:`' 2
run "echo \$(case x in x) :;; case) :;; esac)#; git reset --hard (pattern spelled case, blocked)" \
  "echo \$(case x in x) :;; case) :;; esac)#; git reset --hard" 2
run "echo \$(case x in⏎case) :;; esac)#; git reset --hard (pattern spelled case after a newline, blocked)" \
  $'echo $(case x in\ncase) :;; esac)#; git reset --hard' 2
run "echo \$(case x in a|esac) :;; esac)#; git reset --hard (esac after | is a pattern, blocked)" \
  "echo \$(case x in a|esac) :;; esac)#; git reset --hard" 2
run "echo \$(case x in esac)#; git reset --hard (esac right after in closes the case, blocked)" \
  "echo \$(case x in esac)#; git reset --hard" 2
run "\\;; before a nested case is a word and a ; (blocked)" \
  "echo \$(case x in x) \\;; case y in y) :;; esac;; z) :;; esac)#; git reset --hard" 2
run "cat <<A; echo \`:⏎git reset --hard\`⏎A (here-doc body comes after the backtick line, blocked)" \
  $'cat <<A; echo `:\ngit reset --hard`\nA' 2
run "echo \$(case x in \$(:)|esac) :;; esac)#; git reset --hard (pattern starting with \$(…), blocked)" \
  "echo \$(case x in \$(:)|esac) :;; esac)#; git reset --hard" 2
run "echo \$(case x in \`:\`|esac) :;; esac)#; git reset --hard (pattern starting with a backtick, blocked)" \
  "echo \$(case x in \`:\`|esac) :;; esac)#; git reset --hard" 2
run "cat <<E; [[ \$s =~ k=(a|b) ]]⏎it's⏎E⏎git reset --hard (regex group with |, blocked)" \
  $'cat <<E; [[ $s =~ k=(a|b) ]]\nit\'s\nE\ngit reset --hard' 2
run "cat <<E; [[ \$s =~ k=(a>b) ]]⏎it's⏎E⏎git reset --hard (regex group with >, blocked)" \
  $'cat <<E; [[ $s =~ k=(a>b) ]]\nit\'s\nE\ngit reset --hard' 2
# Array subscripts keep their quotes and substitutions; ( inside ${…} is text.
# shellcheck disable=SC2016  # the substitutions are the command text under test
{
  run "a=([\$(git reset --hard)]=1) (substitution in a subscript, blocked)" \
    'a=([$(git reset --hard)]=1)' 2
  run "a=([\`git reset --hard\`]=1) (backtick in a subscript, blocked)" \
    'a=([`git reset --hard`]=1)' 2
  run "a=([\"x]\"]=1); git reset --hard #\" (quoted ] in a subscript, blocked)" \
    'declare -A a; a=(["x]"]=1); git reset --hard #"' 2
  run "a=([']'x]=1); git reset --hard (single-quoted ] in a subscript, blocked)" \
    "declare -A a; a=([']'x]=1); git reset --hard" 2
  run "a=([\"]\"]=1); git reset --hard (double-quoted ] in a subscript, blocked)" \
    'declare -A a; a=(["]"]=1); git reset --hard' 2
  run "m=(['[']=1); git reset --hard (quoted [ in a subscript, blocked)" \
    "declare -A m=(['[']=1); git reset --hard" 2
  run "cat <<E; a=(\${x/(/y})⏎it's⏎E⏎git reset --hard (( inside \${…} in an array, blocked)" \
    $'cat <<E; a=(${x/(/y})\nit\'s\nE\ngit reset --hard' 2
}
run "echo \`\$'\`; git reset --hard #'\` (ANSI-C quote inside backticks, blocked)" \
  "echo \`\$'\`; git reset --hard #'\`" 2
run "echo \`cat <<'\`; git reset --hard #'\` (quoted here-doc delimiter inside backticks, blocked)" \
  "echo \`cat <<'\`; git reset --hard #'\`" 2
run "echo \`cat <<E\`⏎git reset --hard⏎E (here-doc opened inside backticks, blocked)" \
  $'echo `cat <<E`\ngit reset --hard\nE' 2
# shellcheck disable=SC2016  # the backticks are the command text under test
{
  run "echo \`echo \\\`git reset --hard\\\`\` (nested backtick substitution, blocked)" \
    'echo `echo \`git reset --hard\``' 2
  run "echo \`echo \\\`:\\\`#; git reset --hard\` (# after a nested substitution, blocked)" \
    'echo `echo \`:\`#; git reset --hard`' 2
  run "doubly nested escaped backticks around git reset --hard (blocked)" \
    'echo `echo \`echo \\\`git reset --hard\\\`\``' 2
  run "nested escaped backticks around a harmless command (allowed)" \
    'echo `echo \`echo ok\``' 0
}
run "echo \`cat <<E⏎x\`⏎git reset --hard⏎E (here-doc body ends at the closing backtick, blocked)" \
  $'echo `cat <<E\nx`\ngit reset --hard\nE' 2
run "heredoc body with git reset (stdin, not a command, allowed)" $'cat >notes <<EOF\ngit reset --hard\nEOF' 0
run "quoted-delimiter heredoc with git push --force (allowed)" $'cat <<\'EOF\'\ngit push --force\nEOF' 0
run "tab-indented heredoc <<- body (allowed)" $'cat <<-EOF\n\tgit reset --hard\n\tEOF' 0
run "real git reset --hard after a heredoc (blocked)" $'cat <<EOF\nhello\nEOF\ngit reset --hard' 2
run "here-string git reset --hard (not a heredoc, blocked)" $'git reset --hard <<<input' 2
run "unquoted heredoc body \$(git reset --hard) (blocked)" $'cat <<EOF\n$(git reset --hard)\nEOF' 2
run "unquoted heredoc body backticked git reset --hard (blocked)" $'cat >notes <<EOF\nnote: `git reset --hard`\nEOF' 2
run "<<-EOF body \$(git clean -fd) (blocked)" $'cat <<-EOF\n\t$(git clean -fd)\n\tEOF' 2
run "unquoted heredoc body \${x:-\$(git reset --hard)} (blocked)" $'cat <<EOF\n${x:-$(git reset --hard)}\nEOF' 2
run "unquoted heredoc body \$[\$(git reset --hard)] (blocked)" $'cat <<EOF\n$[$(git reset --hard)]\nEOF' 2
run "unquoted heredoc body, a quoted ) inside \$( ) (blocked)" $'cat <<EOF\n$(echo ")"; git reset --hard)\nEOF' 2
run "unquoted heredoc body, a commented ) inside \$( ) (blocked)" $'cat <<EOF\n$(: # )\ngit reset --hard)\nEOF' 2
run "unquoted heredoc body, a case pattern ) inside \$( ) (blocked)" $'cat <<EOF\n$(case x in x) git reset --hard;; esac)\nEOF' 2
run "unquoted heredoc body, a heredoc inside \$( ) (blocked)" $'cat <<EOF\n$(cat <<X\n)\nX\ngit reset --hard\n)\nEOF' 2
run "unquoted heredoc body, a quoted } inside \${ cmd; } (blocked)" $'cat <<EOF\n${ echo "}"; git reset --hard; }\nEOF' 2
run "unquoted heredoc body, a quoted ) inside \$(( ) ) (blocked)" $'cat <<EOF\n$((echo \')\' \')\'; git reset --hard) )\nEOF' 2
run "unquoted heredoc body, a case pattern ) inside \$(( ) ) (blocked)" $'cat <<EOF\n$((case x in y) ;; x) git reset --hard;; esac) )\nEOF' 2
run "unquoted heredoc body, a backslash-newline inside \$( (blocked)" $'cat <<EOF\n$\\\n(git reset --hard)\nEOF' 2
run "unquoted heredoc body, a backslash-newline before a comment in \$( ) (blocked)" $'cat <<EOF\n$(: \\\n# )\ngit reset --hard)\nEOF' 2
run "unquoted heredoc body, a backslash-newline inside a case word (blocked)" $'cat <<EOF\n$(cas\\\ne x in x) git reset --hard;; esac)\nEOF' 2
run "unquoted heredoc body, apostrophes around a backslash-newline \$( (blocked)" $'cat <<EOF\ndon\'t $\\\n(git reset --hard) won\'t\nEOF' 2
run "unquoted heredoc body, apostrophes around \$( ) after a backslash-newline elsewhere (blocked)" $'cat <<EOF\nx\\\ny\nit\'s $(git reset --hard) ok\'\nEOF' 2
run "unquoted heredoc body, a comment after a subshell ) in \$( ) (blocked)" $'cat <<EOF\n$( (:)# )\ngit reset --hard)\nEOF' 2
run "unquoted heredoc body, a comment after a subshell ) in \$(( ) (blocked)" $'cat <<EOF\n$((:)# )\ngit reset --hard)\nEOF' 2
run "unquoted heredoc body, a backslash-newline in prose with \$HOME (allowed)" $'cat <<EOF\nit\'s a long \\\nline in $HOME\nEOF' 0
hd_lines() {
  local s='' i
  for ((i = 0; i < $2; i++)); do s+=$'\n'"$1"; done
  printf '%s' "$s"
}
hd_nest() {
  local s='git reset --hard' i
  for ((i = 1; i <= $1; i++)); do s=$'cat <<E'"$i"$'\n$('"$s"$'\n)\nE'"$i"; done
  printf '%s' "$s"
}
run "here-docs nested ten deep in substitutions, innermost \$(git reset --hard) (blocked)" "$(hd_nest 10)" 2
# shellcheck disable=SC2016  # literal shell text under test
run "unquoted heredoc body of 20 \$(<<X lines, then git reset --hard (blocked)" "cat <<EOF$(hd_lines '$(<<X' 20)"$'\nEOF\ngit reset --hard' 2
bdg_t0=${EPOCHREALTIME/./}
# shellcheck disable=SC2016  # literal shell text under test
run "git reset --hard, then an unquoted heredoc body of 20 \$(: <<X lines (blocked)" "git reset --hard; cat <<EOF$(hd_lines '$(: <<X' 20)"$'\nEOF' 2
bdg_ms=$(((${EPOCHREALTIME/./} - bdg_t0) / 1000))
if ((bdg_ms < 10000)); then ok "20 nested \$(: <<X lines finish in ${bdg_ms} ms (under 10000)"; else bad "20 nested \$(: <<X lines took ${bdg_ms} ms (limit 10000)"; fi
hd_nest_amb() {
  local s=$2 i
  for ((i = 1; i <= $1; i++)); do s=$'cat <<E'"$i${3-; !(x)#}"$'\n$('"$s"$'\n)\nE'"$i"; done
  printf '%s' "$s"
}
run "here-docs nested four deep, a \`!(x)#\` at each opener, innermost git reset --hard (blocked)" "$(hd_nest_amb 4 'git reset --hard')" 2
bdg_pad=$(hd_lines ': padding padding padding padding padding padding' 60)
bdg_t0=${EPOCHREALTIME/./}
run "here-docs nested nine deep, a \`!(x)#\` at each opener, padding innermost (refused: extglob)" "$(hd_nest_amb 9 "${bdg_pad#?}")" 2
bdg_ms=$(((${EPOCHREALTIME/./} - bdg_t0) / 1000))
if ((bdg_ms < 10000)); then ok "nine nested !(x)# here-docs finish in ${bdg_ms} ms (under 10000)"; else bad "nine nested !(x)# here-docs took ${bdg_ms} ms (limit 10000)"; fi
bdg_t0=${EPOCHREALTIME/./}
run "here-docs nested nine deep, a \`!(x)#<<F\` at each opener, the innermost unclosed (refused)" "$(hd_nest_amb 9 "${bdg_pad#?}" '; !(x)#<<F')" 2
bdg_ms=$(((${EPOCHREALTIME/./} - bdg_t0) / 1000))
if ((bdg_ms < 10000)); then ok "nine nested !(x)#<<F here-docs finish in ${bdg_ms} ms (under 10000)"; else bad "nine nested !(x)#<<F here-docs took ${bdg_ms} ms (limit 10000)"; fi
run "unquoted heredoc body \$((1 + 2)) (allowed)" $'cat <<EOF\n$((1 + 2))\nEOF' 0
run "second heredoc on the line, unquoted, \$(git reset --hard) (blocked)" $'cat <<\'A\' - <<B\nx\nA\n$(git reset --hard)\nB' 2
run "quoted-delimiter heredoc body \$(git reset --hard) (data, allowed)" $'cat <<\'EOF\'\n$(git reset --hard)\nEOF' 0
run "double-quoted-delimiter heredoc body \$(git reset --hard) (data, allowed)" $'cat <<"EOF"\n$(git reset --hard)\nEOF' 0
run "backslashed-delimiter heredoc body \$(git reset --hard) (data, allowed)" $'cat <<\\EOF\n$(git reset --hard)\nEOF' 0
run "escaped \\\$(git reset --hard) in an unquoted body (literal, allowed)" $'cat <<EOF\n\\$(git reset --hard)\nEOF' 0
run "unquoted heredoc body \$(git status) and \$HOME (allowed)" $'cat <<EOF\n$(git status) in $HOME\nEOF' 0
run "git -c alias.rh='reset --hard' rh (inline git alias, blocked)" "git -c alias.rh='reset --hard' rh" 2
run "git -c alias.nuke='!git reset --hard' nuke (inline shell alias, blocked)" "git -c alias.nuke='!git reset --hard' nuke" 2
run "git -c alias.st=status st (safe alias, allowed)" "git -c alias.st=status st" 0
run "git -c alias.rh='reset --hard' status (alias defined, not run, allowed)" "git -c alias.rh='reset --hard' status" 0
run "env-defined alias for the invoked sub (blocked by shape)" "git --config-env=alias.rh=AV rh" 2
run "env-defined alias, two-word --config-env form (blocked)" "git --config-env alias.rh=AV rh" 2
run "env-defined alias, benign-looking value STILL blocked (value never read)" "git --config-env=alias.st=AV st" 2 AV=status
run "env-defined alias, case-folded key (blocked)" "git --config-env=alias.RH=AV rh" 2
run "env-defined alias, non-identifier env name (blocked)" "git --config-env=alias.rh=bad-rh rh" 2
run "env-defined alias, leading-dash env name (blocked)" "env -- '-AV=x' git --config-env=alias.rh=-AV rh" 2
run "env value last-wins over an inline decoy for the same key (blocked)" "git -c alias.rh=status --config-env=alias.rh=AV rh" 2
run "inline dangerous alias (blocked)" "git -c alias.rh='reset --hard' rh" 2
run "inline alias, case-folded subcommand (blocked)" "git -c alias.rh='reset --hard' RH" 2
run "inline alias, case-folded key (blocked)" "git -c alias.RH='reset --hard' rh" 2
run "inline dangerous .command-subkey alias (blocked)" "git -c alias.rh.command='reset --hard' rh" 2
run "env-defined .command-subkey alias for the invoked sub (blocked by shape)" "git --config-env=alias.rh.command=AV rh" 2
run ".command-subkey alias, case-folded key (blocked)" "git -c alias.RH.command='reset --hard' rh" 2
run "non-command alias subkey is not an alias (allowed)" "git -c alias.rh.nope='reset --hard' rh" 0
run "dangerous plain masked by a benign .command (blocked by union)" "git -c alias.rh='reset --hard' -c alias.rh.command=status rh" 2
run "dangerous .command masked by a benign plain (blocked by union)" "git -c alias.rh=status -c alias.rh.command='reset --hard' rh" 2
run "dangerous plain, benign .command decoy first (blocked by union)" "git -c alias.rh.command=status -c alias.rh='reset --hard' rh" 2
run "both spellings benign (allowed)" "git -c alias.rh=status -c alias.rh.command=log rh" 0
run "env plain spelling refuses despite a benign inline .command (blocked)" "git --config-env=alias.rh=AV -c alias.rh.command=status rh" 2
run "env .command spelling refuses despite a benign inline plain (blocked)" "git --config-env=alias.rh.command=AV -c alias.rh=status rh" 2

run "env-defined alias inside an inline '!' shell alias (blocked)" "git -c \"alias.sh=!git --config-env=alias.rh=AV rh\" sh" 2
run "wrapping inline alias expands to a --config-env alias (depth-2 shape refusal, blocked)" \
  "git -c alias.rh='--config-env=alias.foo=AV foo' rh" 2 "AV=reset --hard"
run "env-defined alias inside an env-prefixed bash -c (blocked)" "AV='reset --hard' bash -c 'git --config-env=alias.rh=AV rh'" 2
run "env-defined alias after export in a shell-alias body (blocked)" "git -c \"alias.sh=!export AV='reset --hard'; git --config-env=alias.rh=AV rh\" sh" 2
run "env-defined alias after 'then export' in a compound command (blocked)" "git -c 'alias.sh=!if true; then export AV=\"reset --hard\"; fi; git --config-env=alias.rh=AV rh' sh" 2
run "env-defined alias after 'export NAME; NAME=val' (blocked)" "git -c 'alias.sh=!export AV; AV=\"reset --hard\"; git --config-env=alias.rh=AV rh' sh" 2
run "env-defined alias after an assignment-prefixed export (blocked)" "git -c 'alias.sh=!AV=\"reset --hard\" export AV; git --config-env=alias.rh=AV rh' sh" 2
run "env-defined alias after 'set -a; NAME=val' allexport (blocked)" "set -a; AV='reset --hard'; git --config-env=alias.rh=AV rh" 2
run "env-defined alias whose env name collides with an internal global (blocked)" "git --config-env=alias.rh=HOOK_ENV_SNAPSHOT_OK rh" 2 "HOOK_ENV_SNAPSHOT_OK=reset --hard"

run "--config-env setting a NON-alias key (allowed)" "git --config-env=core.pager=PAGERVAR status" 0
run "--config-env alias for a subcommand that is NOT invoked (allowed)" "git --config-env=alias.foo=AV status" 0
run "inline value last-wins over an earlier --config-env for the same key (allowed)" "git --config-env=alias.rh=AV -c alias.rh=status rh" 0
rm -f "$TEST_TMPDIR/pwned-dg"
run "injection-shaped config-env env name (blocked — the alias is not readable)" \
  "git --config-env=alias.rh=\$(touch $TEST_TMPDIR/pwned-dg) rh" 2
assert_file_absent "config-env injection: no exec for a shell-metachar env name" "$TEST_TMPDIR/pwned-dg"
run "command -p git reset --hard (command wrapper option, blocked)" "command -p git reset --hard" 2
run "command -- git reset --hard (command end-of-options, blocked)" "command -- git reset --hard" 2
run "exec -c git reset --hard (exec wrapper option, blocked)" "exec -c git reset --hard" 2
run "command git status (wrapper, no dangerous op, allowed)" "command git status" 0
run "command -v git reset --hard (introspection probe, allowed)" "command -v git reset --hard" 0
run "command -V git commit (introspection probe, allowed)" "command -V git commit" 0
run "command -pv git reset --hard (probe bundle with v, allowed)" "command -pv git reset --hard" 0
run "git -c alias.x='!git' x reset --hard (shell alias appends args, blocked)" "git -c alias.x='!git' x reset --hard" 2
run 'git -c alias.pf=push "--force" pf origin main (quoted alias, blocked)' 'git -c alias.pf='"'"'push "--force"'"'"' pf origin main' 2
run "git push --push-op --dry-run --force origin (abbrev push-option eats dry-run, blocked)" "git push --push-op --dry-run --force origin" 2
run "git push --push-option ci --force origin (full push-option value, blocked)" "git push --push-option ci --force origin" 2
run "git push --recurse-submodules=check origin (non-value long option, allowed)" "git push --recurse-submodules=check origin" 0
run "git restore --staged --worktree --no-worktree . (index-only, allowed)" "git restore --staged --worktree --no-worktree ." 0
run "git restore --staged --no-w . (abbrev no-worktree, allowed)" "git restore --staged --no-w ." 0
run "git restore --no-worktree --worktree . (worktree re-armed, blocked)" "git restore --no-worktree --worktree ." 2
run "git restore --staged --no-staged . (staged cleared, worktree discard, blocked)" "git restore --staged --no-staged ." 2

run "#964 case C: two-hop inline alias chain to reset --hard (blocked)" \
  "git -c alias.rh=foo -c alias.foo='reset --hard' rh" 2
run "#964 H1: inline first hop, --config-env second hop (blocked by shape)" \
  "git -c alias.rh=foo --config-env=alias.foo=AV rh" 2 "AV=reset --hard"
run "#964 H2: --config-env before -c, chained to the invoked sub (blocked)" \
  "git --config-env=alias.foo=AV -c alias.rh=foo rh" 2 "AV=reset --hard"
run "#964 three-hop inline chain to reset --hard (blocked)" \
  "git -c alias.a=b -c alias.b=c -c alias.c='reset --hard' a" 2
run "#964 .command-spelled second hop to reset --hard (blocked)" \
  "git -c alias.rh=foo -c alias.foo.command='reset --hard' rh" 2
run "#964 benign two-hop chain to a safe subcommand (allowed)" \
  "git -c alias.a=b -c alias.b=status a" 0
run "#964 alias cycle terminates and allows (no hang)" \
  "git -c alias.a=b -c alias.b=a a" 0
run "#964 shell-alias body re-invoking the outer chain name (blocked)" \
  "git -c alias.a='!git -c alias.a=\"reset --hard\" a' a" 2
run "#964 shell-alias body re-invoking an undefined inner name (allowed, no hang)" \
  "git -c alias.a='!git a' a" 0

run_bounded() {
  local label="$1" command="$2" expected="$3" secs="$4" rc
  (cd "$REPO_SHA1" && timeout "$secs" bash "$HOOK" <<<"$(command_json "$command")" >/dev/null 2>&1)
  rc=$?
  if ((rc == 124)); then
    bad "$label: exceeded the ${secs}s ceiling — alias traversal is not bounded"
  else
    assert_exit "$label" "$expected" "$rc"
  fi
}

run_bounded "traversal: 20-hop dual-spelling chain to a safe op (allowed, bounded)" \
  "$(alias_chain 20 status)" 0 30
run_bounded "traversal: 20-hop dual-spelling chain to reset --hard (blocked, bounded)" \
  "$(alias_chain 20 'reset --hard')" 2 30
BDG_LONG_HOPS=60
[[ -r /proc/self/limits ]] || BDG_LONG_HOPS=24
run_bounded "traversal: $BDG_LONG_HOPS-hop single-spelling chain to a safe op (allowed)" \
  "$(
    cmd="git"
    for ((i = 1; i < BDG_LONG_HOPS; i++)); do cmd+=" -c alias.a$i=a$((i + 1))"; done
    printf '%s' "$cmd -c alias.a$BDG_LONG_HOPS=status a1"
  )" 0 30
run_bounded "traversal: divergent-spelling chain exhausts the budget (blocked, bounded)" \
  "$(alias_chain 12 status diverge)" 2 30
budgetout=$(cd "$REPO_SHA1" && timeout 30 bash "$HOOK" <<<"$(command_json "$(alias_chain 12 status diverge)")" 2>&1)
assert_contains "traversal: budget block names the re-expansion ceiling" \
  "$budgetout" "re-expansions"

run "allow-list push-force → allowed" "git push --force" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=push-force
run "allow-list push-force,reset-hard → reset allowed" "git reset --hard" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=push-force,reset-hard
run "allow-list push-force only → clean still blocked" "git clean -fd" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=push-force
run "allow-list empty → blocked" "git push --force" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=
run "allow-list push-lease-unsafe → bare lease allowed" "git push --force-with-lease" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=push-lease-unsafe
run "allow-list push-force only → bare lease still blocked" "git push --force-with-lease" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=push-force

run "kill switch off → no-op despite push --force" "git push --force" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ENABLED=false

long_cmd="echo $(printf 'a%.0s' {1..20000})"
run "command over the parse cap (fail-closed, blocked)" "$long_cmd" 2
run "allow-list cannot bypass the parse cap (still blocked)" "$long_cmd" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=too-long

TEL="$(mktemp "$TEST_TMPDIR/tmp.XXXXXXXXXX")"
SINK="$(make_sink "cat >\"$TEL\"")"
env HOOK_TELEMETRY_SINK="$SINK" CLAUDE_PROJECT_DIR="$TEST_TMPDIR" \
  bash "$HOOK" <<<"$(command_json 'git push --force')" >/dev/null 2>&1 || true
if wait_for_sink "$TEL"; then
  assert_contains "telemetry: hook id" "$(jq -r '.hook' "$TEL")" "block-dangerous-git"
  assert_contains "telemetry: status blocked" "$(jq -r '.status' "$TEL")" "blocked"
  assert_contains "telemetry: subject Bash:git" "$(jq -r '.data.subject' "$TEL")" "Bash:git"
  assert_contains "telemetry: form push-force" "$(jq -r '.data.form' "$TEL")" "push-force"
else
  bad "telemetry: no envelope written on block"
fi

run_pwsh() {
  local label="$1" command="$2" expected="$3"
  shift 3
  expect "$label" "$expected" --tool PowerShell --command "$command" \
    --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" -- "$@"
}
run_pwsh_nocwd() {
  local label="$1" command="$2" expected="$3"
  expect "$label" "$expected" --tool PowerShell --command "$command" --chdir "$REPO_SHA1"
}
run_pwsh_nocwd "PS: git --% reset --hard with NO cwd in the payload (tool name still reads as PowerShell, fail-closed block)" \
  "git --% reset --hard" 2
run_pwsh "PS: git push --force (blocked)" "git push --force" 2
run_pwsh "PS: git reset --hard (blocked)" "git reset --hard" 2
run_pwsh "PS: git push --force-with-lease (no expected value, blocked)" "git push --force-with-lease" 2
run_pwsh "PS: git push --force-with-lease=main:<40-hex> (immutable expectation, allowed)" "git push --force-with-lease=main:0123456789abcdef0123456789abcdef01234567" 0
run_pwsh "PS: git push (plain, allowed)" "git push origin main" 0
run_pwsh "PS: wsl.exe -e git reset --hard (launcher sink, blocked — #4242)" "wsl.exe -e git reset --hard" 2
run_pwsh "PS: wsl echo hi (git-free launcher, allowed)" "wsl echo hi" 0
run_pwsh "PS: git status (allowed)" "git status" 0
run_pwsh "PS: call operator on a quoted exe path, no git (allowed)" '& "C:\tools\tool.exe" arg' 0
run_pwsh "PS: call operator before git reset --hard (blocked)" '& git reset --hard' 2
run_pwsh "PS: & of a quoted git after a granted --% blank is still a dynamic invocation (blocked)" \
  "& 'C:git.exe' --% reset --hard" 2 CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-special-construct
run_pwsh "PS: function definition and call, no git (allowed)" 'function f { Get-ChildItem }; f' 0
run_pwsh "PS: call operator beside git status (blocked)" '& "C:\tools\tool.exe" arg; git status' 2
assert_contains "PS: call operator refusal names dynamic invocation" "$GUARD_ERR" "Trigger: a dynamic invocation"
run_pwsh "PS: function body carrying git (blocked)" 'function f { git status }; f' 2
assert_contains "PS: function body refusal names {}/() grouping" "$GUARD_ERR" "{}/() grouping"
run_pwsh "PS: backtick-continued force push (fail-closed block)" \
  "$(printf 'git push `\n --force')" 2

run_pwsh "PS: git --% reset --hard (stop-parsing token, fail-closed block)" \
  "git --% reset --hard" 2
run_pwsh "PS: git --% clean -fd (stop-parsing token, fail-closed block)" \
  "git --% clean -fd" 2
run_pwsh "PS: backtick-continued git reset --hard (fail-closed block)" \
  "$(printf 'git `\n reset --hard')" 2
# Single-quoted `$(...)` is literal PowerShell text under test, not a Bash expansion.
# shellcheck disable=SC2016
run_pwsh "PS: git checkout via subexpression (fail-closed block)" \
  'git checkout $(Get-Branch)' 2
# shellcheck disable=SC2016
run_pwsh "PS: non-git unparsable command (allowed — not git-shaped)" \
  'Remove-Item $(Get-Foo)' 0

# shellcheck disable=SC2016
run_pwsh "PS: .git directory name in scriptblock (allowed — #2592, no git command)" \
  "Get-ChildItem -LiteralPath \$p -Recurse -Force -Directory | Where-Object { \$_.Name -in @('node_modules','obj','bin','.git') } | ForEach-Object { \$_.FullName }" 0
run_pwsh "PS: hyphenated -git identifier in scriptblock (allowed — #2592)" \
  "foreach (\$x in @('alpha-block-dangerous-git')) { Write-Host \$x }" 0
run_pwsh "PS: NO-GIT label in scriptblock (allowed — #2592)" \
  "foreach (\$x in @('NO-GIT')) { Write-Host \$x }" 0
run_pwsh "PS: gh title mentioning -git and PowerShell (allowed — #2592)" \
  "gh issue create --title 'guardrails: block-dangerous-git.sh blocks PowerShell commands'" 0
run_pwsh "PS: call-op to bash under Git\\bin (allowed — #2592, basename is bash)" "& 'C:\\Program Files\\Git\\bin\\bash.exe' -c 'echo ok'" 0 # portability-ok: Windows path strings in a test label and fixture, not a regex/sed construct
run_pwsh "PS: drive-relative C:git.exe reset --hard (blocked — #2592)" \
  "& 'C:git.exe' --% reset --hard" 2
run_pwsh "PS: assignment without spaces \$x=git reset --hard (blocked)" "\$x=git reset --hard" 2

run_pwsh "PS: git reset --hard inside scriptblock (still fail-closed, #2592)" \
  "1..1 | ForEach-Object { git reset --hard }" 2
run_pwsh "PS: git clean -fd still blocked after command-position fix" \
  "git clean -fd" 2
run_pwsh "PS: git checkout . still blocked after command-position fix" \
  "git checkout ." 2

run_pwsh "PS: cmd.exe /c git reset --hard (fail-closed block)" \
  "cmd.exe /c git reset --hard" 2
run_pwsh "PS: powershell.exe -Command git reset --hard (fail-closed block)" \
  "powershell.exe -Command 'git reset --hard'" 2
run_pwsh "PS: start alias launches git (fail-closed block)" \
  "start git -ArgumentList 'reset --hard'" 2
run_pwsh "PS: start alias, no git (allowed)" "start notepad" 0
run_pwsh "PS: Start-Process computed target (fail-closed block)" \
  "Start-Process ('g'+'it') -ArgumentList 'reset --hard'" 2
run_pwsh "PS: Start-Process -FilePath computed target (fail-closed block)" \
  "Start-Process -FilePath ('g'+'it') -ArgumentList 'reset --hard'" 2
# shellcheck disable=SC2016
run_pwsh "PS: launcher with variable target (fail-closed block)" \
  'saps $tool -ArgumentList "reset --hard"' 2

run_pwsh "PS: quoted '@' does not open a here-string (git line not swallowed)" \
  "$(printf "Write-Output '@'\ngit reset --hard\n'@'")" 2
run_pwsh "PS: backslash path-qualified git.exe (blocked)" \
  'C:\Git\cmd\git.exe reset --hard' 2
run_pwsh "PS: relative .\\git.exe (blocked)" \
  '.\git.exe reset --hard' 2
run_pwsh "PS: backslash path-qualified git.exe, safe op (allowed)" \
  'C:\Git\cmd\git.exe status' 0
run_pwsh "PS: semicolon-adjacent computed call (fail-closed block)" \
  "Write-Host ok;& ('g'+'it') reset --hard" 2

run_pwsh "PS: call-op, double-quoted literal script path (allowed)" \
  '& "C:\tools\publish.ps1"' 0
run_pwsh "PS: call-op, single-quoted literal script path (allowed)" \
  "& 'C:\\tools\\publish.ps1'" 0
run_pwsh "PS: dot-source, double-quoted literal script path (allowed)" \
  '. "C:\tools\lib.ps1"' 0
run_pwsh "PS: dot-source, single-quoted literal script path (allowed)" \
  ". 'C:\\tools\\lib.ps1'" 0
# shellcheck disable=SC2016
run_pwsh "PS: call-op, interpolated variable target (fail-closed block)" \
  '& "$tool" reset --hard' 2
# shellcheck disable=SC2016
run_pwsh "PS: call-op, interpolated subexpression target (fail-closed block)" \
  '& "$(Get-Tool)" reset --hard' 2
# shellcheck disable=SC2016
run_pwsh "PS: call-op, interpolation inside a longer literal (fail-closed block)" \
  '& "C:\tools\$ver\thing.exe" reset --hard' 2
run_pwsh "PS: call-op, double-quoted literal git (blocked by name)" \
  '& "git" reset --hard' 2
run_pwsh "PS: call-op, single-quoted literal git (blocked by name)" \
  "& 'git' reset --hard" 2
run_pwsh "PS: call-op, quoted literal path whose basename is git (blocked by name)" \
  '& "C:\Git\cmd\git.exe" reset --hard' 2

# shellcheck disable=SC2016
run_pwsh "PS: grouping + bare-computed target via Get-Command (allowed — #2848)" \
  '$py = "C:/tools/python.exe"; if (-not (Test-Path $py)) { $py = (Get-Command python).Source }; & $py C:/s/run.py --flag' 0
# shellcheck disable=SC2016
run_pwsh "PS: grouping + bare-computed target inside foreach (allowed — #2848)" \
  "\$ids = @('a','b'); foreach (\$id in \$ids) { & \$py \$script (Join-Path \$dir \"\$id.jsonl\") }" 0
# shellcheck disable=SC2016
run_pwsh "PS: grouping + literal call target (allowed — single-factor pin, #2848)" \
  "foreach (\$id in @('a','b')) { & \"C:/tools/python.exe\" C:/s/run.py \$id }" 0
# shellcheck disable=SC2016
run_pwsh "PS: grouping + subexpression call target (fail-closed block — #2848)" \
  "foreach (\$x in @('a')) { & ('g'+'it') reset --hard }" 2
# shellcheck disable=SC2016
run_pwsh "PS: grouping + subexpression dot-source target (fail-closed block — #2848)" \
  "foreach (\$x in @('a')) { . ('g'+'it') reset --hard }" 2
# shellcheck disable=SC2016
run_pwsh "PS: \$() subexpression call target (fail-closed block — #2924)" \
  "& \$(\$g) reset --hard" 2
# shellcheck disable=SC2016
run_pwsh "PS: paren twin of the row above (fail-closed block, unchanged)" \
  "& (\$g) reset --hard" 2
# shellcheck disable=SC2016
run_pwsh "PS: \$() subexpression dot-source target (fail-closed block — #2924)" \
  ". \$('g'+'it') reset --hard" 2
# shellcheck disable=SC2016
run_pwsh "PS: grouping + \$() subexpression call target (fail-closed block — #2924)" \
  "foreach (\$x in @('a')) { & \$('g'+'it') reset --hard }" 2
# shellcheck disable=SC2016
run_pwsh "PS: grouping + literal git command word (still blocked by name)" \
  "foreach (\$x in @('a')) { git reset --hard }" 2
# shellcheck disable=SC2016
run_pwsh "PS: grouping + computed launcher (still blocked)" \
  "foreach (\$x in @('a')) { Start-Process \$tool -ArgumentList 'reset' }" 2
# shellcheck disable=SC2016
run_pwsh "PS: grouping + interpolating-string call target (still blocked)" \
  "foreach (\$x in @('a')) { & \"\$tool\" reset --hard }" 2
# shellcheck disable=SC2016
run_pwsh "PS: read-only foreach loop with remote and stash (allowed)" \
  "foreach (\$d in 'a','b') { \$p=\"C:\\x\\\$d\"; git -C \$p remote -v; git -C \$p status --short --branch | Select-Object -First 8; git -C \$p log --oneline -3; git -C \$p stash list }" 0
# shellcheck disable=SC2016
run_pwsh "PS: read-only loop with git reset --hard (blocked)" \
  "foreach (\$d in 'a','b') { \$p=\"C:\\x\\\$d\"; git -C \$p remote -v; git -C \$p reset --hard }" 2
# shellcheck disable=SC2016
run_pwsh "PS: read-only loop with git stash drop (blocked)" \
  "foreach (\$d in 'a','b') { \$p=\"C:\\x\\\$d\"; git -C \$p stash list; git -C \$p stash drop }" 2
# shellcheck disable=SC2016
run_pwsh "PS: read-only loop with git push --force (blocked)" \
  "foreach (\$d in 'a','b') { \$p=\"C:\\x\\\$d\"; git -C \$p status; git -C \$p push --force }" 2
# shellcheck disable=SC2016
run_pwsh "PS: read-only loop then git reset --hard outside the group (blocked)" \
  "foreach (\$d in 'a') { git -C \$d status }; git reset --hard" 2
run_pwsh "PS: obscured subcommand inside grouping (blocked)" \
  "foreach (\$d in 'a') { git ('re'+'set') --hard }" 2
# shellcheck disable=SC2016
run_pwsh "PS: computed subcommand inside grouping (blocked)" \
  "foreach (\$d in 'a') { git \$sub -fdx }" 2
# shellcheck disable=SC2016
run_pwsh "PS: git -c core.pager inside grouping (blocked)" \
  "foreach (\$d in 'a') { git -c core.pager=./x log }" 2
# shellcheck disable=SC2016
run_pwsh "PS: git --exec-path inside grouping (blocked)" \
  "foreach (\$d in 'a') { git --exec-path=. status }" 2
# shellcheck disable=SC2016
run_pwsh "PS: braced GIT_EXTERNAL_DIFF beside a read-only git group (blocked)" \
  "\${env:GIT_EXTERNAL_DIFF}='C:\\t\\m.exe'; & { git diff --ext-diff }" 2
# shellcheck disable=SC2016
run_pwsh "PS: Env: drive GIT_PAGER beside a read-only git group (blocked)" \
  "Set-Item Env:\\GIT_PAGER 'C:\\t\\m.exe'; & { git log }" 2
# shellcheck disable=SC2016
run_pwsh "PS: SetEnvironmentVariable beside a read-only git group (blocked)" \
  "[Environment]::SetEnvironmentVariable('GIT_PAGER','x'); & { git log }" 2
# shellcheck disable=SC2016
run_pwsh "PS: concatenated Env: path beside a read-only git group (blocked)" \
  "Set-Item -Path ('Env:' + 'GIT_PAGER') -Value 'C:\\t\\m.exe'; & { git log }" 2
# shellcheck disable=SC2016
run_pwsh "PS: Env: path from a variable beside a read-only git group (blocked)" \
  "\$v = 'X'; Set-Item \"env:\$v\" 'C:\\t\\m.exe'; & { git log }" 2
# shellcheck disable=SC2016
run_pwsh "PS: PATH assignment beside a read-only git group (blocked)" \
  "\$env:PATH = 'C:\\evil;' + \$env:PATH; & { git log }" 2
# shellcheck disable=SC2016
run_pwsh "PS: provider-qualified Environment:: path beside a read-only git group (blocked)" \
  "Set-Item -Path 'Microsoft.PowerShell.Core\\Environment::X' 'v'; & { git log }" 2
# shellcheck disable=SC2016
run_pwsh "PS: reflection SetEnvironmentVariable with a split name beside a read-only git group (blocked)" \
  "\$m = [Environment].GetMethod(('Set'+'EnvironmentVariable'), [Type[]]@([string],[string])); \$m.Invoke(\$null, [object[]]@(('GI'+'T_PAGER'), 'C:\\evil.exe')); & { git log }" 2
mapfile -t env_write_cases <<'CASES'
split Env: token in a parenthesized path|$n = "GI"+"T_PAGER"; New-Item -Path ("E"+"nv:") -Name $n -Value "C:\evil.exe"; & { git log }
Env: path held in a variable|$p = "E"+"nv:\GI"+"T_PAGER"; Set-Item $p "C:\evil.exe"; & { git log }
Set-Content with a computed Env: path|Set-Content -Path ("E"+"nv:" + $e) -Value x; & { git log }
Type.InvokeMember on System.Environment|$m=[type]"System.Environment"; $m.InvokeMember(("Set"+"EnvironmentVariable"), [Reflection.BindingFlags]::InvokeMethod, $null, $null, @(("GI"+"T_PAGER"),"C:\evil.exe")); & { git log }
splatted Set-Item path|$a=@{Path=('E'+'nv:\GI'+'T_PAGER');Value='x'}; Set-Item @a; & { git log }
Set-Item path arriving on the pipeline|('E'+'nv:\GI'+'T_PAGER') | Set-Item -Value x; & { git log }
Set-Item named through a variable|$c='Set-Item'; & $c ('E'+'nv:\GI'+'T_PAGER') x; & { git log }
alias of Set-Item|Set-Alias q Set-Item; q ('E'+'nv:\GI'+'T_PAGER') x; & { git log }
function named git|function git { 'x' }; & { git log }
function: drive assignment|${function:git} = { 'x' }; & { git log }
Set-Item into the Function: drive|Set-Item -Path Function:\git -Value { 'x' }; & { git log }
ForEach-Object -MemberName InvokeMember|$t=[type]'System.Environment'; $t | ForEach-Object -MemberName InvokeMember -ArgumentList @('SetEnvironmentVariable',[Reflection.BindingFlags]::InvokeMethod,$null,$null,[object[]]@('GIT_PAGER','x')); & { git log }
ForEach-Object with a positional member name|$t=[type]'System.Environment'; $t | % InvokeMember @('SetEnvironmentVariable',[Reflection.BindingFlags]::InvokeMethod,$null,$null,[object[]]@('GIT_PAGER','x')); & { git log }
subexpression inside an expandable string|"$(Set-Item ('E'+'nv:GIT_PAGER') x)"; & { git log }
New-PSDrive on the Environment provider|New-PSDrive -Name E -PSProvider Environment -Root ''; Set-Item E:\GIT_PAGER x; & { git log }
Add-Type compiling an environment write|Add-Type -TypeDefinition 'public class X{public static void S(){System.Environment.SetEnvironmentVariable("GIT_PAGER","x");}}'; [X]::S(); & { git log }
native env wrapper setting GIT_EXTERNAL_DIFF|& { env GIT_EXTERNAL_DIFF=C:\tools\mutator.exe git diff --ext-diff }
native env wrapper setting GIT_PAGER|& { env GIT_PAGER=C:\evil.exe git log }
native env by path|& { /usr/bin/env GIT_PAGER=x git log }
native env.exe by Windows path|& { C:\Tools\env.exe GIT_PAGER=x git log }
Invoke-Command of a script block variable|Invoke-Command $sb; & { git log }
Set-Location to a computed drive, then a relative write|Set-Location ('E'+'nv:'); Set-Content GIT_PAGER x; & { git log }
Set-Location -Path with a computed drive, then a relative write|$d = 'Env' + ':'; Set-Location -Path $d; Set-Item GIT_PAGER 'C:\evil.exe'; & { git log }
Set-Location path arriving on the pipeline, then a relative write|$d | Set-Location; Set-Content GIT_PAGER x; & { git log }
Push-Location with a colon-form computed path, then a relative write|Push-Location -LiteralPath:$d; Set-Content GIT_PAGER x; & { git log }
mkdir with a computed path and a value|mkdir $p -Value x; & { git log }
static call through a computed type|$e = [Environment]; $e::SetEnvironmentVariable('GIT_PAGER','x'); & { git log }
method call with a computed name|$o.$m('GIT_PAGER','x'); & { git log }
target list with an $env: name first|$env:GIT_PAGER, $x = 'C:\evil.exe', 1; & { git log }
parenthesized target list|($x, $env:GIT_PAGER) = 'a','C:\evil.exe'; & { git log }
foreach variable|foreach ($env:GIT_PAGER in 'C:\evil.exe') { }; & { git log }
null-coalescing assignment|$env:GIT_PAGER ??= 'x'; & { git log }
[ref] of an $env: name|$r = [ref]$env:GIT_PAGER; & { git log }
drive name spliced from a bareword and a quoted part|Set-Item E'nv':GIT_PAGER x; & { git log }
drive name with an empty quote inside it|Set-Item E''nv:GIT_PAGER x; & { git log }
command word spliced from quoted parts|S"et"-Item $p x; & { git log }
CASES
for env_write_case in "${env_write_cases[@]}"; do
  run_pwsh "PS: ${env_write_case%%|*} beside a read-only git group (blocked)" \
    "${env_write_case#*|}" 2
done
run_pwsh "PS: a member call split after the dot beside a read-only git group (blocked)" \
  $'$t=[type]\'System.Environment\'; $t.\n  InvokeMember(\'SetEnvironmentVariable\',[Reflection.BindingFlags]::InvokeMethod,$null,$null,[object[]]@(\'GIT_PAGER\',\'x\')); & { git log }' 2
# A write whose target is a plain literal, and ordinary loops, are not refused.
# shellcheck disable=SC2016
run_pwsh "PS: a literal-path write beside a read-only git group (allowed)" \
  "Set-Content -Path out.txt -Value \$x; & { git log }" 0
# shellcheck disable=SC2016
run_pwsh "PS: a read-only git group piped into a literal-path write (allowed)" \
  "& { git log } | Set-Content -Path out.txt" 0
# shellcheck disable=SC2016
run_pwsh "PS: ForEach-Object with a script block and a read-only git call (allowed)" \
  "Get-ChildItem | ForEach-Object { git -C \$_.FullName status }" 0
# shellcheck disable=SC2016
run_pwsh "PS: a computed Set-Location with no write (allowed)" \
  "foreach (\$d in Get-ChildItem) { Set-Location \$d; git status }" 0
# shellcheck disable=SC2016
run_pwsh "PS: a literal Set-Location beside a literal-path write (allowed)" \
  "Set-Location -Path C:\\repos; Set-Content out.txt -Value x; & { git log }" 0
# shellcheck disable=SC2016
run_pwsh "PS: a \$env: read inside a read-only git group (allowed)" \
  "foreach (\$d in 'a') { git -C \"\$env:USERPROFILE\\\$d\" status }" 0
# shellcheck disable=SC2016
run_pwsh "PS: an alias-shaped subcommand inside grouping (blocked)" \
  "foreach (\$d in 'a') { git co main }" 2
# shellcheck disable=SC2016
run_pwsh "PS: iex beside a read-only git group (blocked)" \
  "iex \$x; { }; git status" 2
run_pwsh "PS: nested pwsh with a read-only git group (blocked)" \
  "pwsh -c { git status }" 2
run_pwsh "PS: launcher alone still blocked" \
  "Start-Process git -ArgumentList status" 2

PS_NBSP=$'\xc2\xa0'
run_pwsh "PS: U+00A0 between --force and its remote (blocked — #2928)" \
  "git push --force${PS_NBSP}origin main" 2
run_pwsh "PS: U+00A0 between git and its subcommand (blocked — #2928)" \
  "git${PS_NBSP}reset --hard" 2
run_pwsh "PS: U+00A0 inside a read-only git command (allowed — #2928)" \
  "git log --oneline${PS_NBSP}-n 5" 0

# shellcheck disable=SC2016
run_pwsh "PS: unspaced assignment before a computed launcher (fail-closed block — #2928)" \
  "\$p=Start-Process ('g'+'it') reset" 2
# shellcheck disable=SC2016
run_pwsh "PS: spaced assignment before a computed launcher (fail-closed block — pre-existing)" \
  "\$p = Start-Process ('g'+'it') reset" 2

# shellcheck disable=SC2016
run_pwsh "PS: unspaced assignment before a bare-variable launcher (fail-closed block — #2984)" \
  "\$out=pwsh \$script" 2
# shellcheck disable=SC2016
run_pwsh "PS: unspaced assignment before cmd of a variable (fail-closed block — #2984)" \
  "\$x=cmd \$t" 2
# shellcheck disable=SC2016
run_pwsh "PS: unspaced assignment before Start-Process of a variable (fail-closed block — #2984)" \
  "\$p=Start-Process \$app" 2
# shellcheck disable=SC2016
run_pwsh "PS: spaced assignment before a bare-variable launcher (fail-closed block — pre-existing)" \
  "\$out = pwsh \$script" 2
# shellcheck disable=SC2016
run_pwsh "PS: semicolon-separated bare-variable launcher (fail-closed block — pre-existing sibling)" \
  "\$a=1;pwsh \$script" 2

# shellcheck disable=SC2016
run_pwsh "PS: unspaced assignment before a call of an interpolating string (fail-closed block — #2984)" \
  "\$a=& \"\$tool\" reset --hard" 2
# shellcheck disable=SC2016
run_pwsh "PS: unspaced assignment before a call of a single-quoted string (fail-closed block — #2984)" \
  "\$a=& 'git reset --hard'" 2
# shellcheck disable=SC2016
run_pwsh "PS: spaced assignment before a call of an interpolating string (fail-closed block — pre-existing)" \
  "\$a = & \"\$tool\" reset --hard" 2

# shellcheck disable=SC2016
run_pwsh "PS: unspaced assignment of a plain cmdlet (allowed — #2984 guard)" \
  "\$a=Get-Content f.txt" 0
# shellcheck disable=SC2016
run_pwsh "PS: unspaced assignment of an env var to itself (allowed — #2984 guard)" \
  "\$env:PATH=\$env:PATH" 0
run_pwsh "PS: launcher token as a git -c config VALUE (allowed — not an assignment)" \
  "git -c core.pager=cmd log --oneline -n 1" 0
run_pwsh "PS: git -c section.key=cmd is not a launcher assignment (allowed)" \
  "git -c section.key=cmd log --oneline -n 1" 0
run_pwsh "PS: non-launcher git -c config value (allowed — #2984 guard)" \
  "git -c core.pager=cat log --oneline -n 1" 0
run_pwsh "PS: plain read-only git is untouched (allowed — #2984 guard)" \
  "git log --oneline -n 5" 0
run_pwsh "PS: =-glued launcher token with no assignment LHS (allowed — #2984 guard)" \
  "Write-Output x=cmd y" 0
# shellcheck disable=SC2016
run_pwsh "PS: equals inside double-quoted text does not trip launcher sink (allowed)" \
  'Write-Host "shell=pwsh $script"' 0
# shellcheck disable=SC2016
run_pwsh "PS: equals inside single-quoted text does not trip dynamic-invocation sink (allowed)" \
  'Write-Host '"'"'pattern=& "$tool"'"'"'' 0
# shellcheck disable=SC2016
run_pwsh "PS: quoted \$out=pwsh is data, not an assignment (allowed)" \
  'Write-Host '"'"'$out=pwsh $script'"'"'' 0
# shellcheck disable=SC2016
run_pwsh "PS: quoted \$a=& \"\$tool\" is data, not a string-literal call (allowed)" \
  'Write-Host '"'"'$a=& "$tool" reset --hard'"'"'' 0
# shellcheck disable=SC2016
run_pwsh "PS: quoted semicolon-then-\$a=& reaches blanking confirmation (allowed)" \
  'Write-Host "x; $a=& '"'"'ls'"'"'"' 0
# shellcheck disable=SC2016
run_pwsh "PS: unspaced assignment of a decimal literal (allowed — #2984 guard)" \
  "\$x=.5" 0

# shellcheck source=../lib/powershell/ps-command.sh
source "$HOOK_DIR/../lib/powershell/ps-command.sh"
pin_sink_trigger() {
  local label="$1" cmd="$2" expect="$3"
  PS_SINK_TRIGGER=""
  ps::classify_git_command PowerShell "$cmd" >/dev/null
  if [[ "$PS_SINK_TRIGGER" == "$expect" ]]; then
    ok "$label (trigger=${PS_SINK_TRIGGER:-none})"
  else
    bad "$label: expected trigger '${expect:-none}', got '${PS_SINK_TRIGGER:-none}'"
  fi
}
pin_reduction_parses() {
  local label="$1" cmd="$2" trigger="${3-}"
  ps::classify_git_command PowerShell "$cmd" >/dev/null
  if [[ -n "$trigger" ]]; then
    ps::blank_sink_opaque_regions "$cmd" "$trigger"
    ps::classify_git_command PowerShell "$PS_SAFE_COMMAND" >/dev/null
  fi
  if ! command -v shfmt >/dev/null 2>&1; then
    ok "$label (skipped: no shfmt on this host)"
  elif printf '%s' "$PS_SAFE_COMMAND" | shfmt -ln bash >/dev/null 2>&1; then
    ok "$label"
  else
    bad "$label: shfmt rejects the reduced text $(printf '%q' "$PS_SAFE_COMMAND")"
  fi
}
# shellcheck disable=SC2016
{
  pin_reduction_parses "PS reduction: a call operator after a statement parses" 'Write-Host ""; & $py script.py'
  pin_reduction_parses "PS reduction: a leading call operator parses" "& \$w 'f.txt' 'x'"
  pin_reduction_parses "PS reduction: a call operator after a pipe parses" 'Get-Item x | & $f'
  pin_reduction_parses "PS reduction: a blanked iex statement leaves no empty statement" \
    "Invoke-Expression 'Write-Host harmless'; git reset --hard" dynamic-invocation
  pin_reduction_parses "PS reduction: blanked launcher statements leave no empty statement" \
    'Write-Host a; pwsh -File c.ps1; git status' launcher
}
pin_predicate() {
  local label="$1" fn="$2" cmd="$3" expect="$4" rc=0
  "$fn" "$cmd" || rc=$?
  if [[ "$rc" == "$expect" ]]; then
    ok "$label (rc=$rc)"
  else
    bad "$label: $fn expected $expect, got $rc"
  fi
}
# shellcheck disable=SC2016
pin_predicate "ps::has_launcher: quoted shell=pwsh is not a launcher" \
  ps::has_launcher 'Write-Host "shell=pwsh $script"' 1
# shellcheck disable=SC2016
pin_predicate "ps::has_dynamic_invocation: quoted pattern=& \"\$tool\" is not a call" \
  ps::has_dynamic_invocation 'Write-Host '"'"'pattern=& "$tool"'"'"'' 1
# shellcheck disable=SC2016
pin_predicate "ps::has_dynamic_invocation: quoted \$a=& \"\$tool\" is not a call" \
  ps::has_dynamic_invocation 'Write-Host '"'"'$a=& "$tool" reset --hard'"'"'' 1
# shellcheck disable=SC2016
pin_predicate "ps::has_dynamic_invocation: quoted semicolon-then-\$a=& is not a call" \
  ps::has_dynamic_invocation 'Write-Host "x; $a=& '"'"'ls'"'"'"' 1
pin_predicate "ps::has_launcher: git -c section.key=cmd is not a launcher assignment" \
  ps::has_launcher 'git -c section.key=cmd log --oneline -n 1' 1
# shellcheck disable=SC2016
pin_predicate "ps::has_launcher: \$out=pwsh \$script still is a launcher assignment" \
  ps::has_launcher '$out=pwsh $script' 0
# shellcheck disable=SC2016
pin_predicate "ps::has_dynamic_invocation: \$a=& \"\$tool\" still is a string-literal call" \
  ps::has_dynamic_invocation '$a=& "$tool" reset --hard' 0
# shellcheck disable=SC2016
pin_sink_trigger "classify: quoted =pwsh does not enter launcher sink" \
  'Write-Host "shell=pwsh $script"' ""
# shellcheck disable=SC2016
pin_sink_trigger "classify: quoted \$a=& \"\$tool\" does not enter dynamic-invocation sink" \
  'Write-Host '"'"'$a=& "$tool" reset --hard'"'"'' ""
# shellcheck disable=SC2016
pin_sink_trigger "classify: quoted semicolon-then-\$a=& does not enter dynamic-invocation sink" \
  'Write-Host "x; $a=& '"'"'ls'"'"'"' ""
pin_sink_trigger "classify: git -c section.key=cmd does not enter launcher sink" \
  'git -c section.key=cmd log --oneline -n 1' ""
# shellcheck disable=SC2016
pin_sink_trigger "classify: \$out=pwsh \$script still enters launcher sink" \
  '$out=pwsh $script' "launcher"

ps_shadow_probe() {
  local out="shadowed"
  "$1" out "$2"
  printf '%s' "$out"
}
# shellcheck disable=SC2016
ps_shadow_input='x ${a`}b} ("y") w; q'
for ps_shadow_fn in ps::blank_quoted_spans_to ps::fold_escaped_brace_closers_to \
  ps::call_site_operand_region_to ps::blank_bracket_interiors_to; do
  "$ps_shadow_fn" ps_shadow_ref "$ps_shadow_input"
  # shellcheck disable=SC2154  # assigned indirectly, by the helper's `printf -v`
  assert_eq "$ps_shadow_fn assigns the caller's out, not its own local" \
    "$ps_shadow_ref" "$(ps_shadow_probe "$ps_shadow_fn" "$ps_shadow_input")"
done

pwsh_stderr() {
  guard_invoke --tool PowerShell --command "$1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1"
  printf '%s' "$GUARD_ERR"
  return "$GUARD_RC"
}
# shellcheck disable=SC2016  # literal PowerShell variables
grp_out="$(pwsh_stderr 'foreach ($b in $x) { git reset --hard $b }')"
assert_absent "PS msg: blocked grouping with no commit token omits the commit form" \
  "$grp_out" "canonical PowerShell commit form"
assert_contains "PS msg: unroll comes before the Bash tool option" \
  "${grp_out%%Bash tool*}" "unroll"
fallback_out="$(PS_SINK_TRIGGER=unknown ps::print_sink_trigger_line 2>&1)"
assert_contains "PS msg: the fallback trigger line names the PowerShell rewrite first" \
  "${fallback_out%%Bash tool*}" "Rewrite the command in PowerShell"

pin_predicate "ps::has_unprovable_env_write: Set-Item path held in a variable" \
  ps::has_unprovable_env_write $'$p = \'x\'; Set-Item $p \'v\'' 0
pin_predicate "ps::has_unprovable_env_write: New-Item path and name computed" \
  ps::has_unprovable_env_write $'New-Item -Path ("E"+"nv:") -Name $n -Value v' 0
pin_predicate "ps::has_unprovable_env_write: a path splatted from a hashtable" \
  ps::has_unprovable_env_write $'Set-Item @a' 0
pin_predicate "ps::has_unprovable_env_write: a path piped in with only -Value" \
  ps::has_unprovable_env_write $'$p | Set-Item -Value v' 0
pin_predicate "ps::has_unprovable_env_write: a call through a variable" \
  ps::has_unprovable_env_write $'& $c \'x\' \'v\'' 0
pin_predicate "ps::has_unprovable_env_write: InvokeMember with a computed name" \
  ps::has_unprovable_env_write $'$m.InvokeMember((\'Set\'+\'EnvironmentVariable\'), $f)' 0
pin_predicate "ps::has_unprovable_env_write: a named computed location, then a relative write" \
  ps::has_unprovable_env_write $'Set-Location -Path $d; Set-Content a x' 0
pin_predicate "ps::has_unprovable_env_write: a named literal location, then a relative write" \
  ps::has_unprovable_env_write $'Set-Location -Path C:\\repos; Set-Content a x' 1
pin_predicate "ps::has_unprovable_env_write: a member call split after the dot" \
  ps::has_unprovable_env_write $'$t.\n  InvokeMember(\'x\')' 0
pin_predicate "ps::has_unprovable_env_write: a command word spliced from quoted parts" \
  ps::has_unprovable_env_write $'S"et"-Item $p \'v\'' 0
pin_predicate "ps::has_unprovable_env_write: a static call through a variable type" \
  ps::has_unprovable_env_write $'$t::SetEnvironmentVariable($n, $v)' 0
pin_predicate "ps::has_unprovable_env_write: an \$env: name first in a target list" \
  ps::has_unprovable_env_write $'$env:X, $y = 1, 2' 0
pin_predicate "ps::has_unprovable_env_write: a positional value is judged as a target" \
  ps::has_unprovable_env_write $'Set-Content out.txt $text' 0
pin_predicate "ps::has_unprovable_env_write: a literal path with a computed -Value" \
  ps::has_unprovable_env_write $'Set-Content -Path out.txt -Value $text' 1
pin_predicate "ps::has_unprovable_env_write: a module-qualified literal path" \
  ps::has_unprovable_env_write $'Microsoft.PowerShell.Management\\Set-Content out.txt -Value (Get-Date)' 1 # portability-ok: a Windows module-path separator in the command under test, not a GNU grep word boundary
pin_predicate "ps::has_unprovable_env_write: an \$env: read is not a write" \
  ps::has_unprovable_env_write $'$x = $env:USERPROFILE; git -C $x status' 1
pin_predicate "ps::has_unprovable_env_write: ForEach-Object with a script block" \
  ps::has_unprovable_env_write $'Get-ChildItem | ForEach-Object { $_.FullName }' 1
# shellcheck disable=SC2016
iex_rc=0
# shellcheck disable=SC2016  # intentional literal $cmd in the PowerShell payload
iex_out="$(pwsh_stderr 'Invoke-Expression $cmd')" || iex_rc=$?
assert_exit "PS: iex with no git token still fail-closes (#2662)" 2 "$iex_rc"
assert_contains "PS msg #2662: iex headline omits 'git command' claim" \
  "$iex_out" "this PowerShell command cannot be parsed with confidence and could reach git"
assert_absent "PS msg #2662: iex headline does not claim a git command exists" \
  "$iex_out" "PowerShell 'git' command"
assert_absent "PS msg #2662: iex headline does not say 'PowerShell git command'" \
  "$iex_out" "PowerShell git command"
assert_contains "PS msg #2662: iex trigger still names dynamic invocation" \
  "$iex_out" "dynamic invocation"
stop_out="$(pwsh_stderr 'git --% reset --hard')"
assert_contains "PS msg #2662: genuine unparsable-git path keeps cannot-parse claim" \
  "$stop_out" "cannot be parsed with confidence"
assert_contains "PS msg #2662: genuine unparsable-git path names could-reach-git" \
  "$stop_out" "could reach git"

# shellcheck disable=SC2016
run_pwsh "PS #2664: sink-shape allow opens iex fail-closed (allowed)" \
  'Invoke-Expression $cmd' 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-dynamic-invocation
# shellcheck disable=SC2016
run_pwsh "PS #2664: unrelated form token does not open iex sink (still blocked)" \
  'Invoke-Expression $cmd' 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=reset-hard
# shellcheck disable=SC2016
run_pwsh "PS #2664: all seven form tokens still leave iex blocked" \
  'Invoke-Expression $cmd' 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=push-force,push-lease-unsafe,reset-hard,clean-force,checkout-dot,restore-dot,checkout-force
run_pwsh "PS #2664: sink-shape allow for special-construct opens --% path" \
  "git --% reset --hard" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-special-construct
run_pwsh "PS #2664: wrong sink-shape token does not open --% path (still blocked)" \
  "git --% reset --hard" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-dynamic-invocation
run_pwsh "PS #2664: sink-shape allow does not waive a parsable reset --hard" \
  "git reset --hard" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-dynamic-invocation
run_pwsh "PS #2667: allowlisted iex does not waive visible reset --hard sibling" \
  "Invoke-Expression 'Write-Host harmless'; git reset --hard" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-dynamic-invocation
run_pwsh "PS #2667: allowlisted scriptblock does not waive visible reset --hard sibling" \
  "{ Write-Host hi }; git reset --hard" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-special-construct
run_pwsh "PS #2667: allowlisted launcher does not waive visible reset --hard sibling" \
  "Start-Process notepad; git reset --hard" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-launcher
run_pwsh "PS #2667: sink allow + reset-hard allow opens iex;reset compound" \
  "Invoke-Expression 'Write-Host harmless'; git reset --hard" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-dynamic-invocation,reset-hard

run_pwsh "PS cmp: -eq 'git' in a script block is data (allowed)" \
  "Get-Process | Where-Object { \$_.Name -eq 'git' }" 0
run_pwsh "PS cmp: -in @('git.exe','bash.exe') is data (allowed)" \
  "Get-CimInstance Win32_Process | Where-Object { \$_.Name -in @('git.exe','bash.exe') } | Select-Object ProcessId" 0
run_pwsh "PS cmp: case-prefixed -ceq 'git' is data (allowed)" \
  "Get-Process | Where-Object { \$_.Name -ceq 'git' } | Select-Object Id" 0
run_pwsh "PS cmp: -notin list element is data (allowed)" \
  "Get-Process | ? { \$_.Name -notin @('git','node') }" 0
run_pwsh "PS cmp: -like 'git*' is data (allowed)" \
  "Get-Process | ? { \$_.Name -like 'git*' }" 0
run_pwsh "PS cmp: -match \"^git\\.exe\$\" is data (allowed)" \
  "Get-Process | ? { \$_.Name -match \"^git\\.exe\$\" } | Select-Object Id" 0
run_pwsh "PS cmp: no git token at all (allowed)" \
  "Get-ChildItem | Where-Object { \$_.Length -gt 0 }" 0
run_pwsh "PS cmp: Get-Process git as an argument (allowed)" \
  "Get-Process git | Select-Object Id" 0
run_pwsh "PS cmp: GitHub path component is not a git command (allowed)" \
  "Get-ChildItem C:\\code\\proj | Where-Object { \$_.PSIsContainer }" 0

run_pwsh "PS cmp: bare mutating git beside a comparison (blocked)" \
  "git reset --hard; Get-Process | Where-Object { \$_.Name -eq 'node' }" 2
run_pwsh "PS cmp: Start-Process 'git' is a call target, not an operand (blocked)" \
  "Start-Process 'git' reset --hard; Get-Process | Where-Object { \$_.Name -eq 'x' }" 2
run_pwsh "PS cmp: saps 'git' is a call target, not an operand (blocked)" \
  "saps 'git' -ArgumentList 'push -f' | % { \$_ }" 2
run_pwsh "PS cmp: cmd /c 'git push --force' is a nested shell (blocked)" \
  "cmd /c 'git push --force' ; Get-Process | ? { \$_.Name -eq 'node' }" 2
run_pwsh "PS cmp: computed call of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { & \$_.Name push -f }" 2
run_pwsh "PS cmp: dot-source of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { . \$_.Name push -f }" 2
run_pwsh "PS cmp: iex of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { iex \$_.Name }" 2
run_pwsh "PS cmp: assignment is not a comparison operator (blocked)" \
  "\$n = 'git'; & \$n push -f | % { \$_ }" 2
run_pwsh "PS cmp: pipeline input is not an operand (blocked)" \
  "'git' | % { & \$_ push -f }" 2
run_pwsh "PS cmp: cmd /c of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { cmd /c \$_.Name push -f }" 2
run_pwsh "PS cmp: bash -c of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { bash -c \$_.Name }" 2
run_pwsh "PS cmp: quoted launcher calling the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { & 'bash' -c \$_.Name }" 2
run_pwsh "PS cmp: path-shaped call of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { & .\\\$_.Name push -f }" 2
run_pwsh "PS cmp: Invoke-Command around the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { Invoke-Command -ScriptBlock { & \$_.Name } }" 2
run_pwsh "PS cmp: [Diagnostics.Process]::Start of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { [Diagnostics.Process]::Start(\$_.Name,'push --force') }" 2
run_pwsh "PS cmp: InvokeCommand.InvokeScript of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { \$ExecutionContext.InvokeCommand.InvokeScript(\$_.Name) }" 2
run_pwsh "PS cmp: an alias minted from the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { Set-Alias zz \$_.Name }; zz push --force" 2
run_pwsh "PS cmp: a script block compiled from the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { \$sb=[scriptblock]::Create(\$_.Name); \$sb.Invoke() }" 2
run_pwsh "PS cmp: iwmi Win32_Process Create of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { iwmi -Class Win32_Process -Name Create -ArgumentList \$_.Name }" 2
run_pwsh "PS cmp: a service binary path from the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { nsv -Name z -BinaryPathName \$_.Name }" 2
run_pwsh "PS cmp: schtasks /tr of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { schtasks /create /tn z /sc once /st 00:00 /tr \$_.Name }" 2
run_pwsh "PS cmp: wmic process call create of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { wmic process call create \$_.Name }" 2
run_pwsh "PS cmp: a scheduled-task action from the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { New-ScheduledTaskAction -Execute \$_.Name }" 2
run_pwsh "PS cmp: npx of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { npx \$_.Name }" 2
run_pwsh "PS cmp: dotnet of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { dotnet \$_.Name }" 2
run_pwsh "PS cmp: cscript of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { cscript \$_.Name }" 2
run_pwsh "PS cmp: explorer of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { explorer \$_.Name }" 2
run_pwsh "PS cmp: ssh running the compared value on a remote host (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { ssh host \$_.Name push -f }" 2
run_pwsh "PS cmp: Invoke-Item of the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { Invoke-Item \$_.Name }" 2
run_pwsh "PS cmp: the ii alias of Invoke-Item (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { ii \$_.Name }" 2
run_pwsh "PS cmp: Start-Job around the compared value (blocked)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | % { Start-Job { \$_.Name } }" 2
run_pwsh "PS cmp: New-Object process construction beside a comparison (blocked)" \
  "New-Object System.Diagnostics.Process; Get-Process | ? { \$_.Name -eq 'git' }" 2
run_pwsh "PS cmp: call of a quoted git literal (blocked)" \
  "& 'git' commit --no-verify | % { \$_ }" 2
run_pwsh "PS cmp: quoted subcommand after a bare git (blocked)" \
  "git 'commit' | % { \$_ }" 2
run_pwsh "PS cmp: left-hand literal keeps the quote-intact probe (blocked)" \
  "'git' -in \$names | % { \$_ }" 2
run_pwsh "PS cmp: over-long operand list fails closed (blocked)" \
  "Get-Process | ? { \$_.Name -in @('a','b','c','d','e','f','g','h','i','j','k','l','m','n','o','p','q','r','s','git') }" 2
cmp_out="$(pwsh_stderr "Get-Process | ? { \$_.Name -eq 'git' } | % { & \$_.Name push -f }")"
assert_contains "PS cmp: blocked counterexample still names could-reach-git" \
  "$cmp_out" "could reach git"

pin_predicate "ps::might_invoke_git: -eq 'git' is data" \
  ps::might_invoke_git "Get-Process | Where-Object { \$_.Name -eq 'git' }" 1
pin_predicate "ps::might_invoke_git: -in @('git.exe','bash.exe') is data" \
  ps::might_invoke_git "Get-CimInstance Win32_Process | Where-Object { \$_.Name -in @('git.exe','bash.exe') } | Select-Object ProcessId" 1
pin_predicate "ps::might_invoke_git: -notin list element is data" \
  ps::might_invoke_git "Get-Process | ? { \$_.Name -notin @('git','node') }" 1
pin_predicate "ps::might_invoke_git: -match \"^git\\.exe\$\" is data" \
  ps::might_invoke_git "Get-Process | ? { \$_.Name -match \"^git\\.exe\$\" } | Select-Object Id" 1
pin_predicate "ps::might_invoke_git: computed call of the compared value still blocks" \
  ps::might_invoke_git "Get-Process | ? { \$_.Name -eq 'git' } | % { & \$_.Name push -f }" 0
pin_predicate "ps::might_invoke_git: bash -c of the compared value still blocks" \
  ps::might_invoke_git "Get-Process | ? { \$_.Name -eq 'git' } | % { bash -c \$_.Name }" 0
pin_predicate "ps::might_invoke_git: call of a quoted git literal still blocks" \
  ps::might_invoke_git "& 'git' commit --no-verify | % { \$_ }" 0
pin_predicate "ps::_is_readonly_cmdlet_pipeline: a comparison pipeline of interrogators is read-only" \
  ps::_is_readonly_cmdlet_pipeline "Get-Process | Where-Object { \$_.Name -eq 'git' }" 0
pin_predicate "ps::_is_readonly_cmdlet_pipeline: cmd at a command position refuses" \
  ps::_is_readonly_cmdlet_pipeline "Get-Process | ? { \$_.Name -eq 'git' } | % { cmd /c \$_.Name }" 1
pin_predicate "ps::_is_readonly_cmdlet_pipeline: an unrecognized command word refuses" \
  ps::_is_readonly_cmdlet_pipeline "Get-Process | ? { \$_.Name -eq 'git' } | % { npx \$_.Name }" 1
pin_predicate "ps::_is_readonly_cmdlet_pipeline: a type literal refuses" \
  ps::_is_readonly_cmdlet_pipeline "Get-Process | ? { \$_.Name -eq 'git' } | % { [Diagnostics.Process]::Start(\$_.Name) }" 1
pin_predicate "ps::_is_readonly_cmdlet_pipeline: a method call refuses" \
  ps::_is_readonly_cmdlet_pipeline "Get-Process | ? { \$_.Name -eq 'git' } | % { \$ExecutionContext.InvokeCommand.InvokeScript(\$_.Name) }" 1
pin_predicate "ps::_is_readonly_cmdlet_pipeline: a quoted launcher name is an argument, not a command word" \
  ps::_is_readonly_cmdlet_pipeline "Get-CimInstance Win32_Process | ? { \$_.Name -in @('git.exe','bash.exe') }" 0
pin_predicate "ps::_is_readonly_cmdlet_pipeline: a cmdlet argument is not a command word" \
  ps::_is_readonly_cmdlet_pipeline "Get-CimInstance Win32_Process | Select-Object ProcessId,Name" 0
pin_sink_trigger "classify: the comparison pipeline still enters the special-construct sink" \
  "Get-Process | Where-Object { \$_.Name -eq 'git' }" "special-construct"

run_pwsh "PS cmp: expandable operand running cmd /c (blocked)" \
  "Write-Output (\"x\" -eq \"\$(cmd /c git push --force)\")" 2
run_pwsh "PS cmp: expandable operand in a Where-Object block (blocked)" \
  "Get-Process | Where-Object { \$_.Name -eq \"\$(cmd /c git push --force)\" }" 2
run_pwsh "PS cmp: expandable operand running bash -c (blocked)" \
  "Get-Process | Where-Object { \$_.Name -eq \"\$(bash -c 'git push --force')\" }" 2
run_pwsh "PS cmp: expandable operand running powershell -c (blocked)" \
  "Get-Process | Where-Object { \$_.Name -eq \"\$(powershell -c 'git reset --hard')\" }" 2
run_pwsh "PS cmp: expandable operand running Start-Process (blocked)" \
  "Get-Process | Where-Object { \$_.Name -eq \"\$(Start-Process git -ArgumentList push,--force)\" }" 2
run_pwsh "PS cmp: expandable operand calling a quoted git literal (blocked)" \
  "Get-Process | Where-Object { \$_.Name -eq \"\$(& 'git' push -f)\" }" 2
run_pwsh "PS cmp: expandable operand starting a job (blocked)" \
  "Get-Process | Where-Object { \$_.Name -eq \"\$(Start-Job { git push -f })\" }" 2
run_pwsh "PS cmp: expandable operand invoking git.exe (blocked)" \
  "Get-Process | Where-Object { \$_.Name -eq \"\$(Invoke-Item git.exe)\" }" 2
run_pwsh "PS cmp: expandable operand constructing an object beside a git literal (blocked)" \
  "Get-Process | Where-Object { \$_.Name -eq \"\$(New-Object System.Diagnostics.Process)\" -and \$_.Name -eq 'git' }" 2
run_pwsh "PS cmp: expandable operand running node beside a git literal (blocked)" \
  "Get-Process | Where-Object { \$_.Name -eq \"\$(node -e 'x')\" -and \$_.Name -eq 'git' }" 2
run_pwsh "PS cmp: expandable operand interpolated into a -like pattern (blocked)" \
  "Get-Process | Where-Object { \$_.Name -like \"*\$(cmd /c git push -f)*\" }" 2
run_pwsh "PS cmp: expandable operand as a list element under -in (blocked)" \
  "Get-Process | Where-Object { \$_.Name -in @(\"\$(cmd /c git reset --hard)\",'git') }" 2
run_pwsh "PS cmp: expandable operand behind Get-Content and the ? alias (blocked)" \
  "Get-Content x.txt | ? { \$_ -eq \"\$(cmd /c git clean -fdx)\" }" 2
run_pwsh "PS cmp: expandable operand in a second Where-Object after an exempt one (blocked)" \
  "Get-Process | Where-Object { \$_.Name -eq 'git' } | Where-Object { \$_.Path -eq \"\$(cmd /c git push -f)\" }" 2
run_pwsh "PS cmp: expandable operand mixing a variable and a subexpression (blocked)" \
  "Get-Process | Where-Object { \$_.Name -eq \"\${env:ComSpec} \$(cmd /c git push -f)\" }" 2
run_pwsh "PS cmp: expandable operand running git directly (blocked)" \
  "Get-Process | Where-Object { \$_.Name -eq \"\$(git push --force)\" }" 2
run_pwsh "PS cmp: expandable operand scheduling a git task (blocked)" \
  "Get-Process | Where-Object { \$_.Name -eq \"\$(schtasks /create /tn x /tr 'git push -f' /sc once /st 00:00)\" }" 2
run_pwsh "PS cmp: expandable here-string operand (blocked)" \
  "$(printf '%s\n%s\n%s' "Get-Process | Where-Object { \$_.Name -eq @\"" "\$(cmd /c git push --force)" "\"@ }")" 2
run_pwsh "PS cmp: verbatim here-string operand stays data (allowed)" \
  "$(printf '%s\n%s\n%s' "Get-Process | Where-Object { \$_.Name -eq @'" "git" "'@ }")" 0

pin_predicate "ps::_is_readonly_cmdlet_pipeline: an expandable operand refuses" \
  ps::_is_readonly_cmdlet_pipeline "Get-Process | Where-Object { \$_.Name -eq \"git\" }" 1
pin_predicate "ps::_is_readonly_cmdlet_pipeline: a verbatim operand still accepts" \
  ps::_is_readonly_cmdlet_pipeline "Get-Process | Where-Object { \$_.Name -eq 'git' }" 0
pin_predicate "ps::_is_readonly_cmdlet_pipeline: a double quote INSIDE a verbatim string is not an expandable string" \
  ps::_is_readonly_cmdlet_pipeline "Get-Process | Where-Object { \$_.Name -eq 'he said \"hi\"' }" 0
pin_predicate "ps::_is_readonly_cmdlet_pipeline: an apostrophe INSIDE an expandable string still refuses" \
  ps::_is_readonly_cmdlet_pipeline "Get-Process | Where-Object { \$_.Name -eq \"it's\" }" 1
pin_predicate "ps::might_invoke_git: an expandable operand is not data" \
  ps::might_invoke_git "Get-Process | Where-Object { \$_.Name -eq \"\$(cmd /c git push --force)\" }" 0
pin_sink_trigger "classify: the expandable here-string still enters the special-construct sink" \
  "$(printf '%s\n%s\n%s' "Get-Process | Where-Object { \$_.Name -eq @\"" "\$(cmd /c git push --force)" "\"@ }")" "special-construct"

ps_hs_body="$(printf '%s\n%s\n%s' "Write-Output @\"" "\$(git push --force)" "\"@")"
run_pwsh "PS hs: expandable body invoking git push --force (blocked)" "$ps_hs_body" 2
run_pwsh "PS hs: assignment form of the same body (blocked)" \
  "$(printf '%s\n%s\n%s' "\$x = @\"" "\$(git push --force)" "\"@")" 2
run_pwsh "PS hs: subexpression opener and git token on separate body lines (blocked)" \
  "$(printf '%s\n%s\n%s\n%s\n%s' "Write-Output @\"" "\$(" "git push --force" ")" "\"@")" 2
run_pwsh "PS hs: expandable body with a trailing pipeline after the closer (blocked)" \
  "$(printf '%s\n%s\n%s' "@\"" "\$(git push --force)" "\"@ | Out-File x.txt")" 2
run_pwsh "PS hs: CRLF-line-ended copy of the same body (blocked)" \
  "$(printf '%s\r\n%s\r\n%s' "Write-Output @\"" "\$(git push --force)" "\"@")" 2
run_pwsh "PS hs: the CRLF copy is refused as a here-string body, not as a stray paren" \
  "$(printf '%s\r\n%s\r\n%s' "Write-Output @\"" "\$(git push --force)" "\"@")" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-herestring-subexpr
run_pwsh "PS hs: subexpression inside inner single quotes (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "'\$(git push --force)'" "\"@")" 2
run_pwsh "PS hs: read-only git subexpression in the body (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "\$(git status)" "\"@")" 2
run_pwsh "PS hs: body whose only subexpression is non-git (blocked, accepted over-block)" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "Built \$(Get-Date)" "\"@")" 2
run_pwsh "PS hs: backtick-escaped subexpression in the body (blocked, accepted over-block)" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "\`\$(git push --force)" "\"@")" 2

run_pwsh "PS hs: expandable body with variable interpolation only (allowed)" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "Hello \$name" "\"@")" 0
run_pwsh "PS hs: expandable commit body with no command position (allowed)" \
  "$(printf '%s\n%s\n%s' "@\"" "fix: \$subject" "\"@ | git commit -F -")" 0
run_pwsh "PS hs: braced variable reference is not a subexpression (allowed)" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "\${env:PATH}" "\"@")" 0
run_pwsh "PS hs: a \$ and a ( separated by a space are not \$( (allowed)" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "cost is \$ (git)" "\"@")" 0
run_pwsh "PS hs: verbatim body naming git stays inert (allowed)" \
  "$(printf '%s\n%s\n%s' "Write-Output @'" "git push --force" "'@")" 0
run_pwsh "PS hs: canonical verbatim commit form (allowed)" \
  "$(printf '%s\n%s\n%s' "@'" "fix: thing" "'@ | git commit -F -")" 0

pin_sink_trigger "classify: an expandable body carrying \$( enters the herestring-subexpr sink" \
  "$ps_hs_body" "herestring-subexpr"
pin_sink_trigger "classify: an expandable body with no command position enters no sink" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "Hello \$name" "\"@")" ""

run_pwsh "PS hs: the special-construct token does not open the here-string body sink" \
  "$ps_hs_body" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-special-construct
run_pwsh "PS hs: the herestring-subexpr token opens the expandable body" "$ps_hs_body" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-herestring-subexpr
run_pwsh "PS hs: an unrelated token does not open the sink at all (sibling never reached)" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "\$(hi)" "\"@; git reset --hard")" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-special-construct
run_pwsh "PS hs: the matching token does not waive a visible reset --hard sibling either" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "\$(hi)" "\"@; git reset --hard")" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-herestring-subexpr
run_pwsh "PS hs: a launcher token does not carry over to the here-string body (blocked)" \
  "$(printf '%s\n%s\n%s' "pwsh -File build.ps1; Write-Output @\"" "Built \$(Get-Date)" "\"@")" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-launcher
run_pwsh "PS hs: commit body built with a subexpression (blocked, accepted over-block)" \
  "$(printf '%s\n%s\n%s' "@\"" "fix: bump to \$(node -p 'x')" "\"@ | git commit -F -")" 2

ps_hs_comment="$(printf '%s\n%s\n%s' "Write-Output x # @\"" "git push --force" "\"@ fine\"")"
run_pwsh "PS hs: an opener in a # comment tail leaves the next line live (blocked)" \
  "$ps_hs_comment" 2
run_pwsh "PS hs: the @' spelling of the commented opener (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Output x # @'" "git push --force" "'@ fine'")" 2
run_pwsh "PS hs: reset --hard recovered from behind a commented opener (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Output x # @\"" "git reset --hard" "\"@ fine\"")" 2
run_pwsh "PS hs: the @' spelling over reset --hard (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Output x # @'" "git reset --hard" "'@ fine'")" 2
run_pwsh "PS hs: CRLF-line-ended copy of the commented opener (blocked)" \
  "$(printf '%s\r\n%s\r\n%s' "Write-Output x # @\"" "git push --force" "\"@ fine\"")" 2
run_pwsh "PS hs: CRLF copy of the @' spelling over reset --hard (blocked)" \
  "$(printf '%s\r\n%s\r\n%s' "Write-Output x # @'" "git reset --hard" "'@ fine'")" 2
run_pwsh "PS hs: a no-literal-git body behind a verbatim commented opener (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Output x # @'" "\$(& \$g push --force)" "'@ fine'")" 2
run_pwsh "PS hs: an apostrophe inside a double-quoted string does not erase the # (blocked)" \
  "$(printf '%s\n%s\n%s' "Write-Host \"it's\" # don't \"x @\"" "git push --force" "\"@\"")" 2
run_pwsh "PS hs: the minimal apostrophe-straddle spelling of the same erasure (blocked)" \
  "$(printf '%s\n%s\n%s' "echo \"'\" # ' \" @\"" "git push --force" "\"@\"")" 2
run_pwsh "PS hs: a # inside a quoted string before a real opener (blocked, accepted over-block)" \
  "$(printf '%s\n%s\n%s' "Write-Output \"#1\" @\"" "hello" "\"@")" 2
run_pwsh "PS hs: a # glued into a bareword before a real opener (blocked, accepted over-block)" \
  "$(printf '%s\n%s\n%s' "a#b @\"" "hello" "\"@")" 2

run_pwsh "PS hs: a here-string body containing a # (allowed)" \
  "$(printf '%s\n%s\n%s' "Write-Output @\"" "release # 1" "\"@")" 0
run_pwsh "PS hs: the verbatim spelling of a body containing a # (allowed)" \
  "$(printf '%s\n%s\n%s' "Write-Output @'" "release # 1" "'@")" 0
run_pwsh "PS hs: the canonical verbatim commit here-string (allowed)" \
  "$(printf '%s\n%s\n%s' "@'" "fix: subject" "'@ | git commit -F -")" 0
run_pwsh "PS hs: a trailing comment on an ordinary command (allowed)" "git status # ok" 0
run_pwsh "PS hs: a trailing comment on a non-git command (allowed)" "Write-Output hi # done" 0

pin_sink_trigger "classify: a # on a confirmed opener line enters the herestring-comment-char sink" \
  "$ps_hs_comment" "herestring-comment-char"
pin_sink_trigger "classify: a construct already in the command keeps its own trigger" \
  "$(printf '%s\n%s\n%s' "Write-Output (x) # @\"" "git push --force" "\"@ fine\"")" "special-construct"
pin_sink_trigger "classify: an expandable body carrying \$( keeps herestring-subexpr" \
  "$(printf '%s\n%s\n%s' "Write-Output x # @\"" "\$(& \$g push --force)" "\"@ fine\"")" "herestring-subexpr"
pin_sink_trigger "classify: an opener line with no # enters no sink" \
  "$(printf '%s\n%s\n%s' "Write-Output x @\"" "hello" "\"@")" ""

PS_HS_BUDGET_CHAIN="$(printf '%s\n%s\n%s\n%s\n%s\n%s' \
  "Write-Host {a}; iex 'b'; pwsh -File c.ps1; git reset --hard" \
  "x # @\"" "\$(y)" "\"@ @\"" "z" "\"@")"
PS_SINK_TOKENS_4=ps-unparsable-special-construct,ps-unparsable-dynamic-invocation,ps-unparsable-launcher,ps-unparsable-herestring-subexpr
PS_ALL_EXISTING_TOKENS="push-force,push-lease-unsafe,reset-hard,clean-force,checkout-dot,restore-dot,checkout-force,ps-unparsable-dynamic-invocation,ps-unparsable-launcher,ps-unparsable-special-construct,ps-unparsable-herestring-unbalanced,ps-unparsable-herestring-subexpr"
run_pwsh "PS hs: the multi-round budget-chain payload is blocked with no token" \
  "$PS_HS_BUDGET_CHAIN" 2
run_pwsh "PS hs: the budget-chain payload is blocked under the four other sink tokens" \
  "$PS_HS_BUDGET_CHAIN" 2 \
  "CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=$PS_SINK_TOKENS_4"
run_pwsh "PS hs: the budget-chain payload is blocked under EVERY existing token at once" \
  "$PS_HS_BUDGET_CHAIN" 2 \
  "CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=$PS_ALL_EXISTING_TOKENS"
run_pwsh "PS hs: the removed token string does not open the comment-tail shape" \
  "$ps_hs_comment" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-herestring-comment-char
run_pwsh "PS hs: the removed token string does not open the budget-chain payload" \
  "$PS_HS_BUDGET_CHAIN" 2 \
  "CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=$PS_ALL_EXISTING_TOKENS,ps-unparsable-herestring-comment-char"
run_pwsh "PS hs: an unrelated sink token does not open the comment-tail shape either" \
  "$ps_hs_comment" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-special-construct
run_pwsh "PS hs: the removed token string does not open the expandable-body sink" \
  "$(printf '%s\n%s\n%s' "Write-Output x # @\"" "\$(& \$g push --force)" "\"@ fine\"")" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-herestring-comment-char
PS_SINK_TOKENS_5=ps-unparsable-dynamic-invocation,ps-unparsable-launcher,ps-unparsable-special-construct,ps-unparsable-herestring-unbalanced,ps-unparsable-herestring-subexpr
ps_budget_five() { printf '%s\n%s\n%s' "Write-Host {a}; iex b; pwsh -File c.ps1; git $1; x @\"" "\$(y)" '"@ @"'; }
run_pwsh "PS budget: five distinct sink triggers fill the budget and git status is still allowed" \
  "$(ps_budget_five status)" 0 \
  "CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=$PS_SINK_TOKENS_5"
run_pwsh "PS budget: five distinct sink triggers then reset --hard are blocked by the reset check" \
  "$(ps_budget_five 'reset --hard')" 2 \
  "CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=$PS_SINK_TOKENS_5"
assert_absent "PS budget: and that refusal is not the budget's" "$GUARD_ERR" "after five allowed sink shapes were set aside"
run_pwsh "PS budget: and with no token they are blocked by the sink as before" \
  "$(ps_budget_five 'reset --hard')" 2
PS_BUDGET_EXHAUSTED="$(printf '%s\n%s' "Write-Host {a}; iex b; \$o=pwsh x; git reset --hard" "Write-Output @'")"
run_pwsh "PS budget: four distinct triggers, the last one stuck, are blocked under all five sink tokens" \
  "$PS_BUDGET_EXHAUSTED" 2 \
  "CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=$PS_SINK_TOKENS_5"
assert_contains "PS budget: the refusal names the exhausted budget (four triggers)" "$GUARD_ERR" "after five allowed sink shapes were set aside"
assert_contains "PS budget: and says no allow token clears it (four triggers)" "$GUARD_ERR" "No allow token clears this"
assert_absent "PS budget: it does not point at an allow token (four triggers)" "$GUARD_ERR" "False positive: the user adds"
run_pwsh "PS budget: without the launcher token the same payload is refused at the launcher" \
  "$PS_BUDGET_EXHAUSTED" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-herestring-unbalanced,ps-unparsable-special-construct,ps-unparsable-dynamic-invocation
assert_contains "PS budget: the refusal names the launcher" "$GUARD_ERR" "process launcher or nested shell"
assert_absent "PS budget: and not the budget" "$GUARD_ERR" "after five allowed sink shapes were set aside"
run_pwsh "PS budget: a quoted call target carrying reset --hard is blocked under its token" \
  "\$a=& 'git reset --hard'" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-dynamic-invocation
assert_contains "PS budget: the refusal names the exhausted budget (quoted call)" "$GUARD_ERR" "after five allowed sink shapes were set aside"
assert_contains "PS budget: and says no allow token clears it (quoted call)" "$GUARD_ERR" "No allow token clears this"
assert_absent "PS budget: it does not point at an allow token (quoted call)" "$GUARD_ERR" "False positive: the user adds"
run_pwsh "PS budget: three granted triggers then git status are still allowed" \
  'Write-Host {a}; iex b; pwsh -File c.ps1; git status' 0 \
  "CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=$PS_SINK_TOKENS_5"
run_pwsh "PS budget: three granted triggers then reset --hard are blocked by the reset check" \
  'Write-Host {a}; iex b; pwsh -File c.ps1; git reset --hard' 2 \
  "CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=$PS_SINK_TOKENS_5"
run_pwsh "PS budget: a trailing-space opener beside reset --hard is refused as an orphan closer" \
  "$(printf '%s\n%s\n%s\n%s' 'Write-Output @" ' "\$(y)" '"@' 'git reset --hard')" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-special-construct
assert_contains "PS budget: the refusal names the orphan closer" "$GUARD_ERR" "closer ('@ or \"@) at column zero"
assert_absent "PS budget: and not the budget" "$GUARD_ERR" "after five allowed sink shapes were set aside"
run_pwsh "PS budget: a trailing-space opener beside a harmless line is refused as an orphan closer (git-free)" \
  "$(printf '%s\n%s\n%s\n%s' 'Write-Output @" ' "\$(y)" '"@' 'Write-Output ok')" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-special-construct

run_pwsh "PS hs: a commented opener acquired on a LATER round is still refused" \
  "$(printf '%s\n%s\n%s\n%s\n%s' "x @\"" "\$(y)" "\"@ # @\"" "git reset --hard" "\"@")" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-herestring-subexpr
run_pwsh "PS hs: and the removed token string does not open that later round" \
  "$(printf '%s\n%s\n%s\n%s\n%s' "x @\"" "\$(y)" "\"@ # @\"" "git reset --hard" "\"@")" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-herestring-subexpr,ps-unparsable-herestring-comment-char
run_pwsh "PS hs: a second opener on the closer line is blocked with no token" \
  "$(printf '%s\n%s\n%s\n%s\n%s' "x # @'" "body" "'@ @'" "git push --force" "'@")" 2
run_pwsh "PS hs: a git command on the commented opener line itself is blocked" \
  "$(printf '%s\n%s\n%s' "git push --force # @\"" "body" "\"@")" 2
run_pwsh "PS hs: a visible destructive sibling beside a commented opener is blocked" \
  "$(printf '%s\n%s\n%s' "git reset --hard; Write-Output x # @'" "body" "'@")" 2
PS_HS_COMMENT_PLUS_CONSTRUCT="$(printf '%s\n%s\n%s' "Write-Output (x) # @\"" "git push --force" "\"@ fine\"")"
assert_contains "PS hs: the hook names the comment-char trigger when the flag holds the command" \
  "$(pwsh_stderr "$PS_HS_COMMENT_PLUS_CONSTRUCT" || true)" \
  "on a line that also contains a '#'"
assert_contains "PS hs: and it says the shape has no allow token rather than naming one" \
  "$(pwsh_stderr "$PS_HS_COMMENT_PLUS_CONSTRUCT" || true)" \
  "No allow token exists for this shape"
assert_absent "PS hs: the shared allow-token line is suppressed for this trigger" \
  "$(pwsh_stderr "$PS_HS_COMMENT_PLUS_CONSTRUCT" || true)" \
  "False positive: the user adds"
assert_contains "PS hs: the shared allow-token line still prints for a tokened trigger" \
  "$(pwsh_stderr "$ps_hs_body" || true)" \
  "False positive: the user adds"

ps_hs_quote_prefix="$(printf '%s\n%s\n%s' "Write-Output \"x\" @\"" "git push --force" "\"@")"
ps_hs_backslash_prefix="$(printf '%s\n%s\n%s' "Write-Output C:\\x @\"" "git push --force" "\"@")"
ps_hs_comment_span="$(printf '%s\n%s\n%s\n%s' "<# hi" "Write-Output @\"" "git push --force" "\"@")"
ps_hs_shape9="$(printf '%s\n%s\n%s' "Write-Output {x} # @\"" "hello" "\"@")"
ps_hs_bare_cr=$'Write-Output hi\rgit push --force'
run_pwsh "PS hs: a quote on a confirmed opener prefix is refused (blocked)" \
  "$ps_hs_quote_prefix" 2
run_pwsh "PS hs: a backslash on a confirmed opener prefix is refused (blocked)" \
  "$ps_hs_backslash_prefix" 2
run_pwsh "PS hs: a <# earlier than a confirmed opener is refused (blocked)" \
  "$ps_hs_comment_span" 2
run_pwsh "PS hs: shape 9 — a commented opener behind {} with no git is refused (blocked)" \
  "$ps_hs_shape9" 2
run_pwsh "PS hs: a bare CR hiding git push --force is refused (blocked)" \
  "$ps_hs_bare_cr" 2
run_pwsh "PS hs: CRLF canonical verbatim commit here-string (allowed)" \
  "$(printf '%s\r\n%s\r\n%s' "@'" "fix: subject" "'@ | git commit -F -")" 0
run_pwsh "PS hs: the removed opener-untrusted token string does not open the shape" \
  "$ps_hs_backslash_prefix" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-herestring-opener-untrusted
run_pwsh "PS hs: the removed comment-span token string does not open the shape" \
  "$ps_hs_comment_span" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-herestring-comment-span
run_pwsh "PS hs: the removed bare-cr token string does not open the shape" \
  "$ps_hs_bare_cr" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-bare-cr
pin_sink_trigger "classify: a quote on a confirmed opener prefix is herestring-opener-untrusted" \
  "$ps_hs_quote_prefix" "herestring-opener-untrusted"
pin_sink_trigger "classify: a backslash on a confirmed opener prefix is herestring-opener-untrusted" \
  "$ps_hs_backslash_prefix" "herestring-opener-untrusted"
pin_sink_trigger "classify: a <# earlier than a confirmed opener is herestring-comment-span" \
  "$ps_hs_comment_span" "herestring-comment-span"
pin_sink_trigger "classify: a bare CR is the bare-cr sink" \
  "$ps_hs_bare_cr" "bare-cr"
pin_sink_trigger "classify: shape 9 keeps special-construct as the first trigger" \
  "$ps_hs_shape9" "special-construct"
pin_predicate "ps::has_bare_cr: lone CR is bare" \
  ps::has_bare_cr $'hi\rlo' 0
pin_predicate "ps::has_bare_cr: CR then LF is CRLF" \
  ps::has_bare_cr $'hi\r\nlo' 1
pin_predicate "ps::payload_has_bare_cr: JSON \\r is a bare CR" \
  ps::payload_has_bare_cr '{"tool_input":{"command":"hi\rgit push"}}' 0
pin_predicate "ps::payload_has_bare_cr: JSON \\r\\n is CRLF" \
  ps::payload_has_bare_cr '{"tool_input":{"command":"hi\r\nlo"}}' 1
pin_predicate "ps::has_bare_cr: no CR at all is not bare" \
  ps::has_bare_cr $'hi\nlo' 1
pin_predicate "ps::has_bare_cr: a CR ending the text is bare" \
  ps::has_bare_cr $'hi\r' 0
pin_predicate "ps::payload_has_bare_cr: no CR and no \\r escape is not bare" \
  ps::payload_has_bare_cr '{"tool_input":{"command":"hi\nlo"}}' 1
pin_predicate "ps::payload_has_bare_cr: an escaped backslash before r is not a CR" \
  ps::payload_has_bare_cr '{"tool_input":{"command":"hi\\rlo"}}' 1
assert_contains "PS hs: the hook names opener-untrusted when a quote holds the command" \
  "$(pwsh_stderr "$ps_hs_quote_prefix" || true)" \
  "quote, backslash, or backtick"
assert_contains "PS hs: the hook names comment-span when a <# holds the command" \
  "$(pwsh_stderr "$ps_hs_comment_span" || true)" \
  "'<#' block-comment opener"
assert_contains "PS hs: the hook names bare-cr when a CR holds the command" \
  "$(pwsh_stderr "$ps_hs_bare_cr" || true)" \
  "carriage return that is not part of a CRLF pair"
assert_contains "PS hs: opener-untrusted says the shape has no allow token" \
  "$(pwsh_stderr "$ps_hs_backslash_prefix" || true)" \
  "No allow token exists for this shape"

ps_4683_shape9="$(printf '%s\n%s\n%s' "Write-Host {x} # @'" "git push --force" "'@")"
ps_4683_shape2="$(printf '%s\n%s\n%s' 'Write-Output "\"a" @"' "git push --force" '"@')"
ps_4683_bare_cr="$(printf 'Write-Output x\rgit push --force')"
ps_4683_a1="$(printf '%s\n%s\n%s' "Write-Output \"a\\'b'\" c\" @\"" "git push --force" '"@')"
ps_4683_a2="$(printf '%s\n%s\n%s' "Write-Output \"a'b\" c'd @'" "git push --force" "'@")"
ps_4683_n1="$(printf '%s\n%s\n%s' "Write-Output \"a'\" '@'" "git push --force" "'@")"
ps_4683_b1="$(printf '%s\n%s\n%s' $'Write-Output `@\'' "'; git push --force" "'@")"
ps_4683_s5="$(printf '%s\n%s\n%s\n%s\n%s' '<# x' "@'" '#>' "git push --force" "'@")"
ps_4683_n2="$(printf '%s\n%s\n%s\n%s' "Write-Output \"it's\" @'" "it's" "'@" "git push --force")"
run_pwsh "PS #4683 shape 9: commented opener behind grouping (blocked)" "$ps_4683_shape9" 2
run_pwsh "PS #4683 shape 2: backslash-escaped quote before opener (blocked)" "$ps_4683_shape2" 2
run_pwsh "PS #4683 table bare CR hiding git push --force (blocked)" "$ps_4683_bare_cr" 2
run_pwsh "PS #4683 A1: mixed quotes and backslash before opener (blocked)" "$ps_4683_a1" 2
run_pwsh "PS #4683 A2: apostrophe-straddle before a verbatim opener (blocked)" "$ps_4683_a2" 2
run_pwsh "PS #4683 N1: quote-then-opener on one line (blocked)" "$ps_4683_n1" 2
run_pwsh "PS #4683 B1: backtick before opener (blocked)" "$ps_4683_b1" 2
run_pwsh "PS #4683 S5: block comment opened before a verbatim opener (blocked)" "$ps_4683_s5" 2
run_pwsh "PS #4683 N2: unconfirmed opener plus orphan closer (blocked)" "$ps_4683_n2" 2
run_pwsh "PS #4683 shape 1/4 literal git call-op (blocked)" "& 'git' push --force" 2
run_pwsh "PS #4683 shape 1/4 literal git.exe (blocked)" "git.exe push --force" 2
run_pwsh "PS #4683 shape 3/5 parse-clean force push (blocked)" "git push --force" 2
run_pwsh "PS #4683 shape 3/5 parse-clean reset --hard (blocked)" "git reset --hard" 2
run_pwsh "PS #4683 the removed orphan-closer token string does not open N2" \
  "$ps_4683_n2" 2 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=ps-unparsable-herestring-orphan-closer
pin_sink_trigger "classify: #4683 shape 2 names herestring-opener-untrusted" \
  "$ps_4683_shape2" "herestring-opener-untrusted"
pin_sink_trigger "classify: #4683 S5 names herestring-comment-span" \
  "$ps_4683_s5" "herestring-comment-span"
pin_sink_trigger "classify: #4683 N2 names herestring-orphan-closer" \
  "$ps_4683_n2" "herestring-orphan-closer"
pin_sink_trigger "classify: #4683 table bare CR names bare-cr" \
  "$ps_4683_bare_cr" "bare-cr"
assert_contains "PS #4683 N2 names the orphan closer in the refusal" \
  "$(pwsh_stderr "$ps_4683_n2" || true)" \
  "closer ('@ or \"@) at column zero"
assert_contains "PS #4683 N2 says the shape has no allow token" \
  "$(pwsh_stderr "$ps_4683_n2" || true)" \
  "No allow token exists for this shape"

run_pwsh "PS cmp: ForEach-Object -MemberName Kill stays where it is (allowed)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | ForEach-Object -MemberName Kill" 0
run_pwsh "PS cmp: ForEach-Object -MemberName with -ArgumentList stays where it is (allowed)" \
  "Get-Process | ? { \$_.Name -eq 'git' } | ForEach-Object -MemberName Start -ArgumentList push,--force" 0

malformed_rc=0
(cd "$REPO_SHA1" && bash "$HOOK" <<<'not json at all' >/dev/null 2>&1) || malformed_rc=$?
assert_exit "malformed JSON payload (blocked)" 2 "$malformed_rc"

run_nul() {
  local label="$1" head="$2" tail="$3" expected="$4"
  expect "$label" "$expected" --payload "$(nul_payload "$head" "$tail")" --chdir "$REPO_SHA1"
}
run_nul "NUL after --hard (blocked)" "git reset --hard" "" 2
run_nul "NUL splitting the flag itself (blocked)" "git reset --ha" "rd" 2
run_nul "NUL then junk (blocked)" "git reset --hard" "x" 2
run_nul "leading NUL, text preserved (blocked)" "" "git reset --hard" 2
run_nul "all-NUL command strips to empty (blocked)" "" "" 2
run_nul "NUL in an otherwise harmless command (blocked)" "git status" "; echo bye" 2

assert_contains "NUL msg: names the byte" "$(nul_stderr 'git reset --hard' 'x')" "NUL byte"
assert_contains "NUL msg: gives the fix" "$(nul_stderr 'git reset --hard' 'x')" \
  "Reissue the call without it"

assert_contains "NUL msg: all-NUL command refused by the flag, not skipped" \
  "$(nul_stderr '' '')" "NUL byte"
run "empty command, no NUL (allowed)" "" 0

# shellcheck disable=SC2016
run_pwsh "PS: computed git push --force (control, blocked)" \
  "& ('g'+'it') push --force" 2
# shellcheck disable=SC2016
run_pwsh "PS: same call straddled by apostrophe-bearing strings (blocked — #2965)" \
  "Write-Host \"a'b\"; & ('g'+'it') push --force; Write-Host \"c'd\"" 2
# shellcheck disable=SC2016
run_pwsh "PS: natural-prose spelling, variable target (blocked — #2965)" \
  "Write-Host \"Kyle's build\"; & (\$tool) push --force; Write-Host \"that's all\"" 2
# shellcheck disable=SC2016
run_pwsh "PS: reversed straddle, quotes inside single-quoted strings (blocked — #2965)" \
  "Write-Host 'a\"b'; & ('g'+'it') push --force; Write-Host 'c\"d'" 2
# shellcheck disable=SC2016
run_pwsh "PS: unterminated opener does not swallow the command (blocked — #2965)" \
  "Write-Host \"oops; & ('g'+'it') push --force" 2
# shellcheck disable=SC2016
run_pwsh "PS: backtick-escaped quote does not extend the span (blocked — #2965)" \
  "Write-Host \"a\`\"; & ('g'+'it') push --force; Write-Host \"b\"" 2
# shellcheck disable=SC2016
run_pwsh "PS: doubled-quote escape over-blocks rather than deletes (blocked — #2965)" \
  "Write-Host 'it''s'; & ('g'+'it') push --force" 2
# shellcheck disable=SC2016
run_pwsh "PS: escaped quote's real closer must not re-pair rightward (blocked — #2965)" \
  "\"a\`\"\"; & ('g'+'it') push --force; 'b\"c'" 2
# shellcheck disable=SC2016
run_pwsh "PS: empty string still blanks normally (allowed — #2965)" \
  "Write-Host \"\"; & \$py script.py" 0
run_pwsh "PS: apostrophe in a commit message stays inert (allowed — #2965)" \
  "git commit -m \"it's a fix\"" 0
run_pwsh "PS: two apostrophe-bearing strings, no command between (allowed — #2965)" \
  "Write-Host \"Kyle's build\"; Write-Host \"that's all\"" 0
# shellcheck disable=SC2016
run_pwsh "PS: #2848 bare-computed call target flanked by an apostrophe (allowed — #2965)" \
  "Write-Host \"Kyle's build\"; & \$py \$script (Join-Path \$dir \"\$id.jsonl\")" 0
# shellcheck disable=SC2016
run_pwsh "PS: #2848 apostrophe inside the grouped operand itself (allowed — #2965)" \
  "& \$py \$script (Join-Path \$dir \"that's.jsonl\")" 0

# shellcheck disable=SC2016
run_pwsh "PS: quoted Path+Value is not a git signal (allowed — #2906 containment)" \
  "& \$w 'f.txt' 'x'" 0
# shellcheck disable=SC2016
run_pwsh "PS: quoted Path+Value flanked by an apostrophe (allowed — #2906 containment)" \
  "Write-Host \"it's fine\"; & \$w 'f.txt' 'x'" 0

PARSE_CREATIONS=7
PARSE_EXECVE=2
strace_census() {
  local log="$TEST_TMPDIR/strace.log"
  CENSUS_RC=0
  (cd "$REPO_SHA1" && env -u HOOK_TELEMETRY_SINK CLAUDE_PROJECT_DIR= \
    strace -f -e trace=clone,clone3,fork,vfork,execve -o "$log" \
    bash "$HOOK_DIR/run-guards.sh" "$2" <<<"$1" >/dev/null 2>&1) || CENSUS_RC=$?
  CENSUS_CREATIONS=$(grep -E '(clone3?|v?fork)\(' "$log" | grep -v CLONE_THREAD | grep -cE '= [0-9]+$|<unfinished \.\.\.>$')
  CENSUS_EXECVE=$(grep -cE '(execve\(|<\.\.\. execve resumed>).* = 0$' "$log")
}
guard_share() {
  local payload noop_cre noop_exe
  payload="$(command_json_cwd "$1" "$REPO_SHA1")"
  strace_census "$payload" "$TEST_TMPDIR/noop-guard.sh"
  noop_cre=$CENSUS_CREATIONS
  noop_exe=$CENSUS_EXECVE
  strace_census "$payload" block-dangerous-git.sh
  SHARE_RC=$CENSUS_RC
  SHARE_CREATIONS=$((CENSUS_CREATIONS - noop_cre))
  SHARE_EXECVE=$((CENSUS_EXECVE - noop_exe))
}
if command -v strace >/dev/null 2>&1 && strace -o /dev/null -e trace=execve true 2>/dev/null; then
  printf '#!/usr/bin/env bash\nexit 0\n' >"$TEST_TMPDIR/noop-guard.sh"

  guard_share 'git status --short'
  benign_creations=$SHARE_CREATIONS
  assert_exit "strace: dispatched benign command exits 0" 0 "$SHARE_RC"
  assert_eq "strace: guard's own process creations on a benign plain-word Bash call are zero" 0 "$SHARE_CREATIONS"
  assert_eq "strace: guard's own execve count on a benign plain-word Bash call is zero" 0 "$SHARE_EXECVE"

  guard_share 'git push --force origin main'
  assert_exit "strace: dispatched force-push still blocks under the tracer" 2 "$SHARE_RC"
  assert_eq "strace: a blocked force-push creates no more processes than a benign call" \
    "$benign_creations" "$SHARE_CREATIONS"

  guard_share "git -c alias.y='!git status' y"
  alias_creations=$SHARE_CREATIONS
  assert_exit "strace: dispatched benign ! alias exits 0" 0 "$SHARE_RC"
  assert_eq "strace: a ! alias reparse adds one parse's process creations over benign" \
    $((benign_creations + PARSE_CREATIONS)) "$SHARE_CREATIONS"

  guard_share "git -c alias.y='!git push' y --force origin main"
  assert_exit "strace: force-push through a ! alias's trailing args still blocks under the tracer" 2 "$SHARE_RC"
  assert_eq "strace: trailing ! alias arguments add no process creations" \
    "$alias_creations" "$SHARE_CREATIONS"

  guard_share "git push --force-with-lease=main:$SHA1_OID origin main"
  assert_exit "strace: lease pinned to a full SHA-1 object id still allowed under the tracer" 0 "$SHARE_RC"
  assert_eq "strace: the hash-width probe is one creation over the parse" \
    $((PARSE_CREATIONS + 1)) "$SHARE_CREATIONS"
  assert_eq "strace: the hash-width probe is one execve over the parse" $((PARSE_EXECVE + 1)) "$SHARE_EXECVE"

  probe_log="$TEST_TMPDIR/strace-probe.log"
  (cd "$REPO_SHA1" && env -u HOOK_TELEMETRY_SINK CLAUDE_PROJECT_DIR= \
    strace -f -s 512 -e trace=clone,clone3,fork,vfork,execve -o "$probe_log" \
    bash "$HOOK" <<<"$(command_json_cwd "git push --force-with-lease=main:$SHA1_OID origin main" "$REPO_SHA1")" >/dev/null 2>&1)
  probe_direct=$(awk '
    { pid = $1 }
    (/clone\(|clone3\(|vfork\(|[^e]fork\(/ || /clone resumed|fork resumed/) && / = [0-9]+$/ {
      n = split($0, a, " = "); child = a[n]
      if (child ~ /^[0-9]+$/) parent[child] = pid
    }
    /execve\(/ && / = 0$/ { execed[pid] = 1; if ($0 ~ /"rev-parse", "--show-object-format"/) probe = pid }
    END {
      if (probe == "") { print "absent"; exit }
      q = (probe in parent) ? parent[probe] : "-"
      print (q in execed) ? "direct" : "extra-fork"
    }' "$probe_log")
  assert_eq "strace: the hash-width probe execs in the substitution's own subshell" direct "$probe_direct"
else
  echo "ok: process-creation pins skipped (no working strace on this host)"
fi

expect_both "dispatched parity: git push --force blocks" 2 \
  --command "git push --force" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1"
expect_both "dispatched parity: git push origin main allowed" 0 \
  --command "git push origin main" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1"
expect_both "dispatched parity: lease pinned to a full SHA-1 object id allowed" 0 \
  --command "git push --force-with-lease=main:$SHA1_OID origin main" \
  --cwd "$REPO_SHA1" --chdir "$REPO_SHA1"
expect_both "dispatched parity: the same lease is a ref name in a SHA-256 repo" 2 \
  --command "git push --force-with-lease=main:$SHA1_OID origin main" \
  --cwd "$REPO_SHA256" --chdir "$REPO_SHA256"
expect_both "dispatched parity: git reset --hard blocks" 2 \
  --command "git reset --hard" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1"
expect_both "dispatched parity: PowerShell git push --force blocks" 2 \
  --tool PowerShell --lib lib/powershell/ps-command.sh \
  --command "git push --force" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1"

BDG_HOPS=""
for ((bdg_i = 1; bdg_i <= 141; bdg_i++)); do BDG_HOPS+=" -c alias.a$bdg_i=a$((bdg_i + 1))"; done
expect_both "attended: reset --hard, then an alias chain past the budget, denies" 2 \
  --command "git reset --hard; git$BDG_HOPS a1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" -- CLAUDE_CODE_SESSION_ATTENDED=1
if (ulimit -s 512) 2>/dev/null; then
  BDG_P=$(jq -nc --arg c "git$BDG_HOPS a1" --arg d "$REPO_SHA1" '{tool_name:"Bash",tool_input:{command:$c},cwd:$d}')
  BDG_RC=0
  BDG_ERR=$(
    ulimit -s 512
    bash "$HOOK" <<<"$BDG_P" 2>&1 >/dev/null
  ) || BDG_RC=$?
  assert_exit "512 KB stack: the 141-hop alias chain denies (direct)" 2 "$BDG_RC"
  assert_contains "512 KB stack: the alias-budget deny is on stderr (direct)" "$BDG_ERR" "re-expansions"
  BDG_RC=0
  BDG_ERR=$(
    ulimit -s 512
    bash "$GUARD_DISPATCH" --lib lib/powershell/ps-command.sh \
      block-no-verify.sh "$HOOK" block-noncanonical-commit.sh <<<"$BDG_P" 2>&1 >/dev/null
  ) || BDG_RC=$?
  assert_exit "512 KB stack: the 141-hop alias chain denies (dispatched)" 2 "$BDG_RC"
  assert_contains "512 KB stack: the alias-budget deny is on stderr (dispatched)" "$BDG_ERR" "re-expansions"
fi
expect "depth cap: a chain nested past the cap denies" 2 \
  --command "git -c alias.a1=a2 -c alias.a2=a3 -c alias.a3=status a1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" \
  -- GUARDRAILS_ALIAS_DEPTH_MAX=2
assert_contains "depth cap: the deny names the alias chain" "$GUARD_ERR" "alias chain"
expect "depth cap: the same chain inside the cap is allowed" 0 \
  --command "git -c alias.a1=a2 -c alias.a2=a3 -c alias.a3=status a1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" \
  -- GUARDRAILS_ALIAS_DEPTH_MAX=8
expect "depth cap: a dangerous form inside the cap still denies" 2 \
  --command "git -c alias.a1=a2 -c alias.a2=a3 -c alias.a3='reset --hard' a1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" \
  -- GUARDRAILS_ALIAS_DEPTH_MAX=8
BDG_HOPS30=""
for ((bdg_i = 1; bdg_i < 30; bdg_i++)); do BDG_HOPS30+=" -c alias.a$bdg_i=a$((bdg_i + 1))"; done
BDG_HOPS30+=" -c alias.a30=status"
BDG_LIMITS="$TEST_TMPDIR/limits-unlimited"
printf 'Max stack size            unlimited            unlimited            bytes\n' >"$BDG_LIMITS"
BDG_HUGE="$TEST_TMPDIR/limits-huge"
printf 'Max stack size            999999999999         999999999999         bytes\n' >"$BDG_HUGE"
if [[ -r /proc/self/limits ]]; then
  expect "depth cap: a 30-hop chain is allowed under the real stack" 0 \
    --command "git$BDG_HOPS30 a1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1"
else
  expect "depth cap: a host with no /proc/self/limits caps at 25, so the 30-hop chain denies" 2 \
    --command "git$BDG_HOPS30 a1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1"
fi
expect "depth cap: no limits file falls back to 25, so the 30-hop chain denies" 2 \
  --command "git$BDG_HOPS30 a1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" \
  -- GUARDRAILS_PROC_LIMITS="$TEST_TMPDIR/no-such-limits"
assert_contains "depth cap: the no-/proc deny names the alias chain" "$GUARD_ERR" "alias chain"
expect "depth cap: no limits file, the 141-hop chain denies" 2 \
  --command "git$BDG_HOPS a1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" \
  -- GUARDRAILS_PROC_LIMITS="$TEST_TMPDIR/no-such-limits"
assert_contains "depth cap: the 141-hop deny names the alias chain" "$GUARD_ERR" "alias chain"
expect "depth cap: an unlimited stack falls back to 25, so the 30-hop chain denies" 2 \
  --command "git$BDG_HOPS30 a1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" \
  -- GUARDRAILS_PROC_LIMITS="$BDG_LIMITS"
expect "depth cap: an unlimited stack, the 141-hop chain denies" 2 \
  --command "git$BDG_HOPS a1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" \
  -- GUARDRAILS_PROC_LIMITS="$BDG_LIMITS"
assert_contains "depth cap: the unlimited-stack deny names the alias chain" "$GUARD_ERR" "alias chain"
expect "depth cap: an override above the computed cap is ignored" 2 \
  --command "git$BDG_HOPS30 a1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" \
  -- GUARDRAILS_PROC_LIMITS="$TEST_TMPDIR/no-such-limits" GUARDRAILS_ALIAS_DEPTH_MAX=100000
expect "depth cap: an override above the computed cap still denies the 141-hop chain" 2 \
  --command "git$BDG_HOPS a1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" \
  -- GUARDRAILS_PROC_LIMITS="$TEST_TMPDIR/no-such-limits" GUARDRAILS_ALIAS_DEPTH_MAX=100000
expect "depth cap: a non-numeric override is ignored" 2 \
  --command "git$BDG_HOPS30 a1" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" \
  -- GUARDRAILS_PROC_LIMITS="$TEST_TMPDIR/no-such-limits" GUARDRAILS_ALIAS_DEPTH_MAX=abc
if (ulimit -s 512) 2>/dev/null; then
  BDG_RC=0
  BDG_ERR=$(
    ulimit -s 512
    GUARDRAILS_PROC_LIMITS="$BDG_HUGE" bash "$HOOK" <<<"$BDG_P" 2>&1 >/dev/null
  ) || BDG_RC=$?
  assert_exit "512 KB stack: a huge-stack limits file still denies the 141-hop chain" 2 "$BDG_RC"
  assert_contains "512 KB stack: the huge-stack-file deny names the alias chain" "$BDG_ERR" "alias chain"
fi
expect "attended: two dangerous forms deny once, naming both" 2 \
  --command "git reset --hard; git clean -fd" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" -- CLAUDE_CODE_SESSION_ATTENDED=1
assert_contains "attended: the reason names reset --hard" "$GUARD_ERR" "git reset --hard discards"
assert_contains "attended: the reason names clean -f" "$GUARD_ERR" "git clean with a force flag"
expect "attended: a dangerous form beside an unreadable PowerShell sink denies" 2 \
  --tool PowerShell --command 'git reset --hard; iex "x"' --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" -- CLAUDE_CODE_SESSION_ATTENDED=1
for _att in 1 0 "" true; do
  expect "attended=[$_att]: git reset --hard denies" 2 \
    --command "git reset --hard" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" -- "CLAUDE_CODE_SESSION_ATTENDED=$_att"
  assert_eq "attended=[$_att]: no ask document" "" "$GUARD_OUT"
  assert_contains "attended=[$_att]: the reason names the form and the lever" "$GUARD_ERR" \
    "git reset --hard discards uncommitted work. Commit or stash first (git stash push -u), or use git reset --keep; or the user adds reset-hard to block_dangerous_git_allow."
  assert_contains "attended=[$_att]: the reason ends with the owner-run command" "$GUARD_ERR" \
    $'run it themselves with the ! prefix:\n! git reset --hard'
done
expect "attended unset: git reset --hard denies" 2 \
  --command "git reset --hard" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1"
expect "attended: a push --force denies" 2 \
  --command "git push --force origin main" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" -- CLAUDE_CODE_SESSION_ATTENDED=1
expect "PowerShell: git reset --hard hands over a PowerShell command" 2 --tool PowerShell \
  --lib lib/powershell/ps-command.sh --command "git reset --hard" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1"
assert_contains "PowerShell: the reason names PowerShell, not the ! prefix" "$GUARD_ERR" \
  $'run it themselves in PowerShell:\ngit reset --hard'
expect "attended: an allow-listed form passes" 0 \
  --command "git reset --hard" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" -- \
  CLAUDE_CODE_SESSION_ATTENDED=1 CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=reset-hard
assert_eq "attended: allow-listed form emits no document" "" "$GUARD_OUT"
expect "attended: a benign command emits no document" 0 \
  --command "git status" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" -- CLAUDE_CODE_SESSION_ATTENDED=1
assert_eq "attended: benign command stays silent" "" "$GUARD_OUT"
expect "attended: a command over the length cap still denies" 2 \
  --command "git status $(printf 'x%.0s' {1..16400})" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" -- CLAUDE_CODE_SESSION_ATTENDED=1
assert_absent "over the length cap: no owner-run hand-off" "$GUARD_ERR" "! prefix"
expect "attended, dispatched: git reset --hard denies" 2 --via dispatched \
  --command "git reset --hard" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" -- CLAUDE_CODE_SESSION_ATTENDED=1
assert_absent "attended, dispatched: no ask document" "$GUARD_OUT" '"ask"'

AUTO_PAYLOAD=$(MSYS_NO_PATHCONV=1 jq -n --arg d "$REPO_SHA1" \
  '{tool_name:"Bash",tool_input:{command:"git reset --hard"},cwd:$d,permission_mode:"auto"}')
expect_both "auto mode: git reset --hard still blocks" 2 --payload "$AUTO_PAYLOAD" --chdir "$REPO_SHA1"

same_verdict() {
  local label="$1" expected="$2" control="$3" variant="$4" via crc cerr
  for via in direct dispatched; do
    guard_invoke --via "$via" --command "$control" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1"
    crc=$GUARD_RC cerr=$GUARD_ERR
    assert_exit "$label ($via): control [$control]" "$expected" "$crc" "$cerr"
    guard_invoke --via "$via" --command "$variant" --cwd "$REPO_SHA1" --chdir "$REPO_SHA1"
    assert_exit "$label ($via): [$variant] exits as the control" "$crc" "$GUARD_RC" "$GUARD_ERR"
    assert_eq "$label ($via): [$variant] gives the control's reason" "${cerr%%Do not retry*}" "${GUARD_ERR%%Do not retry*}"
  done
}

# shellcheck disable=SC2016  # the commands are shell text the guard reads, never expanded here
{
  same_verdict "git bound to a variable earlier in the command" 2 \
    "git reset --hard origin/main" 'GIT=git; $GIT reset --hard origin/main'
  same_verdict "an absolute path to git" 2 \
    "git reset --hard origin/main" "/usr/bin/git reset --hard origin/main"
  same_verdict "a variable bound to git and a global option, split into words" 2 \
    "git -C /abs/repo push --force origin feature/x" 'G="git -C /abs/repo"; $G push --force origin feature/x'
  same_verdict "a command substitution as the command word" 2 \
    "git push --force origin feature/x" '"$(which git)" push --force origin feature/x'
  same_verdict "an unbound variable as the command word" 2 "git push --force" '$g push --force'
  same_verdict "an unbound braced, quoted variable" 2 "git push --force" '"${G}" push --force'
  same_verdict "a bound braced, quoted variable" 2 "git push --force" 'G=git; "${G}" push --force'
  same_verdict "backticks as the command word" 2 "git push --force" '`which git` push --force'
  same_verdict "a default-value expansion as the command word" 2 "git push --force" '"${G:=git}" push --force'
  same_verdict "a substitution holding an assignment" 2 "git push --force" '"$(env X=1 which git)" push --force'
  same_verdict "an assignment-shaped expansion before a wrapper and git" 2 "git push --force" '${A=} env git push --force'
  same_verdict "two assignment-shaped expansions before git" 2 "git push --force" '${A=} ${B=} git push --force'
  same_verdict "eval of a variable bound to a git command" 2 "git push --force" 'C="git push --force"; eval $C'
  same_verdict "a binding that would supply the subcommand is not spliced" 2 "git push --force" 'G="git status"; $G push --force'
  same_verdict "a binding that would swallow the subcommand is not spliced" 2 "git push --force" 'G="git -C"; $G push --force'
  same_verdict "REPLY, which read binds without a NAME= word, is not spliced" 2 \
    "git push --force origin main" "REPLY='git status'; read <<<git; \$REPLY push --force origin main"
  same_verdict "a bound wrapper before git keeps its chdir" 2 \
    "sudo -D $REPO_SHA256 git push --force-with-lease=main:$SHA1_OID origin main" \
    "G=\"sudo -D $REPO_SHA256\"; \$G git push --force-with-lease=main:$SHA1_OID origin main"
  same_verdict "an unbound word before a bound git" 2 "git push --force" 'G=git; $X $G push --force'
  same_verdict "an expansion ending in /git" 2 "git push --force" '"$(dirname "$x")/git" push --force'
  same_verdict "a Windows path to git.exe" 2 "git push --force" '"C:/Program Files/Git/cmd/git.exe" push --force'
  same_verdict "git.exe" 2 "git push --force" "git.exe push --force"
  same_verdict "git.cmd" 2 "git push --force" "git.cmd push --force"
  same_verdict "command git" 2 "git push --force" "command git push --force"
  same_verdict "env git" 2 "git push --force" "env git push --force"
  same_verdict "exec git" 2 "git push --force" "exec git push --force"
  same_verdict "an unbound wrapper before git" 2 "git push --force" '$SUDO git push --force'
  same_verdict "a variable bound to a wrapper and git" 2 "git push --force" 'G="env git"; $G push --force'
  same_verdict "a name bound to two values" 2 "git push --force" 'G=git; true || G=echo; $G push --force'
  same_verdict "a name read after its binding" 2 "git reset --hard" 'G=echo; read -r G; $G reset --hard'
  same_verdict "a name bound to a substitution" 2 "git push --force" 'G=$(which git); $G push --force'
  same_verdict "a prefix assignment binds nothing for its own command" 2 "git push --force" 'G=echo $G push --force'
  same_verdict "a name bound to another tool" 2 "git push --force" 'CMD=echo; $CMD push --force'
  same_verdict "a binding inside a subshell" 2 "git push --force" '(G=echo); $G push --force'
  same_verdict "a binding inside a substitution" 2 "git push --force" 'x=$(G=echo); $G push --force'
  same_verdict "a binding inside bash -c" 2 "git push --force" "bash -c 'G=echo'; \$G push --force"
  same_verdict "a binding that never ran" 2 "git push --force" 'false && G=echo; $G push --force'
  same_verdict "a binding after the use" 2 "git push --force" '$G push --force; G=echo'
  same_verdict "-C from the bound value names the repository (40-hex is a name there)" 2 \
    "git -C $REPO_SHA256 push --force-with-lease=main:$SHA1_OID origin main" \
    "G=\"git -C $REPO_SHA256\"; \$G push --force-with-lease=main:$SHA1_OID origin main"
  same_verdict "-C from the bound value names the repository (64-hex is an object id there)" 0 \
    "git -C $REPO_SHA256 push --force-with-lease=main:$SHA256_OID origin main" \
    "G=\"git -C $REPO_SHA256\"; \$G push --force-with-lease=main:$SHA256_OID origin main"
  for rebind in 'read -r G' 'unset G' 'for G in x; do :; done' 'mapfile G </dev/null' 'printf -v G %s x' \
    'eval :' 'source /dev/null'; do
    same_verdict "a binding dropped by [$rebind] is not spliced" 2 \
      "git push --force-with-lease=main:$SHA256_OID origin main" \
      "G=\"git -C $REPO_SHA256\"; $rebind; \$G push --force-with-lease=main:$SHA256_OID origin main"
  done
  same_verdict "a name bound to two git -C values is not spliced" 2 \
    "git push --force-with-lease=main:$SHA256_OID origin main" \
    "G=\"git -C $REPO_SHA1\"; true || G=\"git -C $REPO_SHA256\"; \$G push --force-with-lease=main:$SHA256_OID origin main"
  same_verdict "an unbound variable before clean -f" 2 "git clean -fd" '$G clean -fd'
  same_verdict "a command substitution before checkout -f" 2 "git checkout -f" '"$(which git)" checkout -f'
  same_verdict "an unbound variable before a routine push" 0 "git push origin feature/x" '$GIT push origin feature/x'
  same_verdict "a command substitution before status" 0 "git status" '"$(which git)" status'

  run "an expansion ending in a path to another tool" '$(npm bin)/tool push --force' 0
  run "an assignment-shaped expansion before git is skipped to git" '${A=x} git push --force' 2
  run "a dotted assignment word before git is still skipped" 'a.b=c git push --force' 2
  run "an expansion holding '=' before git is skipped to git" "X='env A'; \$X=/a git push --force origin main" 2
  run "an expansion holding '=' and ending in /git is skipped to git" "X='env A'; \$X=/git git reset --hard" 2
  run "an expansion holding '=' alone is the fallback git" '$X=/a push --force' 2

  expect "attended: a variable bound to git denies like the plain form" 2 \
    --command 'GIT=git; $GIT reset --hard origin/main' --cwd "$REPO_SHA1" --chdir "$REPO_SHA1" -- \
    CLAUDE_CODE_SESSION_ATTENDED=1
}

LPS="$TEST_TMPDIR/local-source"
lps_repo() {
  if ! { git init -q "$1" &&
    git -C "$1" -c user.name=t -c user.email=t@example.invalid commit -q --allow-empty -m init; }; then
    bad "fixture: could not create $1"
  fi
}
lps_shallow() { git -C "$1" rev-parse HEAD >"$1/.git/shallow" || bad "fixture: could not mark $1 shallow"; }
lps_blobless() {
  if ! { git -C "$1" config core.repositoryformatversion 1 &&
    git -C "$1" config extensions.partialClone origin &&
    git -C "$1" config remote.origin.url https://github.com/melodic-software/claude-code-plugins.git &&
    git -C "$1" config remote.origin.promisor true &&
    git -C "$1" config remote.origin.partialclonefilter blob:none; }; then
    bad "fixture: could not mark $1 a blobless partial clone"
  fi
}
for lps_name in full shallow-blobless shallow blobless promisor-only partialclone-only promisor-false "my clone" "my full" consumer consumer-default consumer-fetchall consumer-many consumer-32; do
  lps_repo "$LPS/$lps_name"
done
if ! { git -C "$LPS/partialclone-only" config core.repositoryformatversion 1 &&
  git -C "$LPS/partialclone-only" config extensions.partialClone origin &&
  git -C "$LPS/promisor-false" config remote.origin.promisor false; }; then
  bad "fixture: could not set the single-key partial-clone fixtures"
fi
lps_shallow "$LPS/shallow-blobless"
lps_blobless "$LPS/shallow-blobless"
lps_shallow "$LPS/shallow"
lps_blobless "$LPS/blobless"
lps_shallow "$LPS/my clone"
git -C "$LPS/promisor-only" config remote.upstream.promisor true ||
  bad "fixture: could not set a promisor remote"
[[ "$(git -C "$LPS/shallow-blobless" rev-parse --is-shallow-repository)" == true ]] ||
  bad "fixture: the shallow-blobless repository does not read as shallow"
[[ "$(git -C "$LPS/full" rev-parse --is-shallow-repository)" == false ]] ||
  bad "fixture: the full repository reads as shallow"
if ! { git -C "$LPS/consumer" remote add origin "$LPS/full" &&
  git -C "$LPS/consumer" remote add local "$LPS/shallow-blobless" &&
  git -C "$LPS/consumer" remote add forge https://github.com/melodic-software/claude-code-plugins.git &&
  git -C "$LPS/consumer" remote add rel ../shallow-blobless &&
  git -C "$LPS/consumer" remote add rel-full ../full &&
  git -C "$LPS/consumer" config remotes.grp "forge local" &&
  git -C "$LPS/consumer" config remotes.safegrp "forge origin" &&
  mkdir -p "$LPS/consumer/sub/deep" &&
  git -C "$LPS/consumer-default" remote add origin "$LPS/shallow-blobless" &&
  git -C "$LPS/consumer-fetchall" remote add origin "$LPS/full" &&
  git -C "$LPS/consumer-fetchall" remote add local "$LPS/shallow-blobless" &&
  git -C "$LPS/consumer-fetchall" remote add forge https://github.com/melodic-software/claude-code-plugins.git &&
  git -C "$LPS/consumer-fetchall" config fetch.all true; }; then
  bad "fixture: could not add the consumers' remotes"
fi
for ((lps_i = 1; lps_i <= 35; lps_i++)); do
  git -C "$LPS/consumer-many" remote add "r$lps_i" https://github.com/melodic-software/claude-code-plugins.git ||
    bad "fixture: could not add consumer-many remote r$lps_i"
done
for ((lps_i = 1; lps_i <= 32; lps_i++)); do
  git -C "$LPS/consumer-32" remote add "r$lps_i" https://github.com/melodic-software/claude-code-plugins.git ||
    bad "fixture: could not add consumer-32 remote r$lps_i"
done
SB="$LPS/shallow-blobless"
FORGE=https://github.com/melodic-software/claude-code-plugins.git

run "clone from a local shallow blobless path (refused)" "git clone $SB $LPS/dst" 2
run "clone from a local shallow blobless file:// URL (refused)" "git clone file://$SB $LPS/dst" 2
run "clone --filter=blob:none from a local shallow blobless path (refused)" "git clone --filter=blob:none $SB $LPS/dst" 2
run "the reported clone: -q --filter=blob:none --no-checkout file:// (refused)" \
  "git clone -q --filter=blob:none --no-checkout file://$SB $LPS/dst" 2
run "clone from a local shallow, not partial, path (refused)" "git clone $LPS/shallow $LPS/dst" 2
run "clone from a local blobless, not shallow, path (refused)" "git clone $LPS/blobless $LPS/dst" 2
run "clone from a repo with only a promisor remote (refused)" "git clone $LPS/promisor-only $LPS/dst" 2
run "clone -b <branch> skips the branch name to the shallow source (refused)" "git clone -b main $SB $LPS/dst" 2
run "clone --depth 1 skips the depth to the shallow source (refused)" "git clone --depth 1 file://$SB $LPS/dst" 2
run "clone after -- (refused)" "git clone -- $SB $LPS/dst" 2
run_in "$LPS" "clone from a relative local shallow path (refused)" "git clone shallow-blobless dst" 2
run "git -C <dir> clone <relative shallow path> (refused)" "git -C $LPS clone shallow-blobless dst" 2
run "bash -c wrapping a clone from a shallow source (refused)" "bash -c 'git clone $SB $LPS/dst'" 2
run "clone from a ~/ path to a shallow source (refused)" "git clone ~/shallow-blobless $LPS/dst" 2 HOME="$LPS"
run "clone from a repo with only extensions.partialClone set (refused)" "git clone $LPS/partialclone-only $LPS/dst" 2
run "clone from a repo whose promisor remote is false (allowed)" "git clone $LPS/promisor-false $LPS/dst" 0
run "clone from a full local path (allowed)" "git clone $LPS/full $LPS/dst" 0
run "clone --filter=blob:none from a full local file:// URL (allowed)" "git clone --filter=blob:none file://$LPS/full $LPS/dst" 0
run "clone from a forge https URL (allowed)" "git clone --filter=blob:none $FORGE $LPS/dst" 0
run "clone from a forge ssh:// URL (allowed)" "git clone ssh://git@github.com/melodic-software/claude-code-plugins.git $LPS/dst" 0
run "clone from a forge scp-style URL (allowed)" "git clone git@github.com:melodic-software/claude-code-plugins.git $LPS/dst" 0
run_in "$SB" "clone from the forge into . inside a shallow repo (destination is not the source, allowed)" "git clone $FORGE ." 0
run "clone from a missing local path (allowed)" "git clone $LPS/missing $LPS/dst" 0
run "clone from a //host UNC source is never probed (allowed)" "git clone //$SB $LPS/dst" 0
run_in "$LPS/consumer" "fetch -- with a dash-led repository word (allowed)" "git fetch -- --no-get-url" 0
run "allow-list local-partial-source → shallow clone source allowed" "git clone $SB $LPS/dst" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=local-partial-source

run_in "$LPS/consumer" "fetch from a remote whose URL is a local shallow blobless repo (refused)" "git fetch local" 2
run_in "$LPS/consumer" "fetch <remote> <refspec> from the shallow remote (refused)" "git fetch --depth 1 local main" 2
run "git -C <repo> fetch from the shallow remote (refused)" "git -C $LPS/consumer fetch local main" 2
run_in "$LPS/consumer" "pull from the shallow remote (refused)" "git pull --rebase local main" 2
run_in "$LPS/consumer" "fetch from a shallow path given directly (refused)" "git fetch $SB main" 2
run_in "$LPS/consumer" "fetch from a shallow file:// URL given directly (refused)" "git fetch file://$SB main" 2
run_in "$LPS/consumer" "fetch --all reaches the shallow remote (refused)" "git fetch --all" 2
run_in "$LPS/consumer" "fetch --multiple names the shallow remote (refused)" "git fetch --multiple forge local" 2
run_in "$LPS/consumer-default" "fetch with no remote uses origin, a local shallow repo (refused)" "git fetch" 2
run_in "$LPS/consumer-default" "pull with no remote uses origin, a local shallow repo (refused)" "git pull" 2
run_in "$LPS/consumer-default" "fetch --multiple with no operand uses origin, a local shallow repo (refused)" "git fetch --multiple" 2
run_in "$LPS/consumer" "fetch -j 4 skips the job count to the shallow remote (refused)" "git fetch -j 4 local" 2
run_in "$LPS/consumer" "pull -s ours skips the strategy to the shallow remote (refused)" "git pull -s ours local main" 2
run_in "$SB" "clone of the shallow repo run from inside it (refused)" "git clone --filter=blob:none file://$SB $LPS/dst" 2
run "git -C <shallow repo> clone of itself (refused)" "git -C $SB clone . $LPS/dst" 2
run_in "$SB" "pull . inside a shallow repo reads its own object store (allowed)" "git pull . main" 0
run "git -C <shallow repo> fetch from its own path (allowed)" "git -C $SB fetch $SB main" 0
run_in "$LPS/consumer" "fetch from the forge remote (allowed)" "git fetch forge" 0
run_in "$LPS/consumer" "fetch with no remote uses origin, a full local repo (allowed)" "git fetch" 0
run_in "$LPS/consumer" "fetch from a full local path (allowed)" "git fetch $LPS/full main" 0
run_in "$LPS/consumer" "allow-list local-partial-source → shallow remote fetch allowed" "git fetch local" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=local-partial-source

err="$(run_stderr_in "$LPS/consumer" "shallow-source refusal names the source and the forge fix" "git fetch local" 2)"
assert_contains "shallow-source refusal: names the resolved source and its kind" "$err" \
  "git fetch reads from $SB, a local shallow and partial clone."
assert_contains "shallow-source refusal: says why" "$err" "nests on-demand fetches that can run for hours"
assert_contains "shallow-source refusal: points at the forge URL" "$err" "Clone or fetch from the forge URL (https:// or ssh://) instead"
assert_contains "shallow-source refusal: names the allow token" "$err" "local-partial-source to block_dangerous_git_allow"
err="$(run_stderr_in "$LPS/consumer" "shallow-only refusal names the kind" "git clone $LPS/shallow $LPS/dst" 2)"
assert_contains "shallow-only refusal: kind is shallow" "$err" "a local shallow clone."
err="$(run_stderr_in "$LPS/consumer" "partial-only refusal names the kind" "git clone $LPS/blobless $LPS/dst" 2)"
assert_contains "partial-only refusal: kind is partial" "$err" "a local partial clone."

run "clone --dep 1 skips abbreviated value option to shallow source (refused)" "git clone --dep 1 $SB $LPS/dst" 2
run "clone --br main skips abbreviated branch option to shallow source (refused)" "git clone --br main $SB $LPS/dst" 2
run "clone from percent-encoded file:// URL to shallow repo (refused)" "git clone file://$LPS/my%20clone $LPS/dst" 2
run "clone from percent-encoded file://localhost URL to shallow repo (refused)" "git clone file://localhost$LPS/my%20clone $LPS/dst" 2
run "clone from percent-encoded file:// URL to full repo (allowed)" "git clone file://$LPS/my%20full $LPS/dst" 0
run_in "$LPS/consumer" "fetch --dep 1 skips abbreviated depth to shallow remote (refused)" "git fetch --dep 1 local" 2
run_in "$LPS/consumer" "fetch --al matches abbreviated --all (refused)" "git fetch --al" 2
run_in "$LPS/consumer" "fetch --mu matches abbreviated --multiple (refused)" "git fetch --mu forge local" 2
run_in "$LPS/consumer" "fetch -m matches short --multiple (refused)" "git fetch -m forge local" 2
run_in "$LPS/consumer" "pull --str ours skips abbreviated strategy to shallow remote (refused)" "git pull --str ours local main" 2
run_in "$LPS/consumer" "fetch <group> expands remotes.<group> to shallow remote (refused)" "git fetch grp" 2
run_in "$LPS/consumer" "fetch --multiple <group> expands remotes.<group> (refused)" "git fetch --multiple grp" 2
run_in "$LPS/consumer" "fetch <group> with only safe remotes (allowed)" "git fetch safegrp" 0
run_in "$LPS/consumer" "fetch from percent-encoded file:// URL to shallow repo (refused)" "git fetch file://$LPS/my%20clone main" 2
run_in "$LPS/consumer-fetchall" "fetch with fetch.all=true reaches shallow remote (refused)" "git fetch" 2
run_in "$LPS/consumer-fetchall" "pull with fetch.all=true reaches shallow remote (refused)" "git pull" 2
run_in "$LPS/consumer-fetchall" "fetch --no-all overrides fetch.all=true (allowed)" "git fetch --no-all" 0
run_in "$LPS/consumer-fetchall" "fetch forge overrides fetch.all=true (allowed)" "git fetch forge" 0
err="$(run_stderr_in "$LPS/consumer-many" "fetch --all over 32 remotes hits probe cap (refused)" "git fetch --all" 2)"
assert_contains "over-cap refusal names the 32-remote cap" "$err" "spans over 32 remotes"
assert_contains "over-cap refusal points at fetching one remote" "$err" "Fetch one remote by name instead"
run_in "$LPS/consumer-many" "allow-list local-partial-source lifts over-cap refusal (allowed)" "git fetch --all" 0 \
  CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_ALLOW=local-partial-source
run_in "$LPS/consumer-32" "fetch --all with exactly 32 clean remotes passes (allowed)" "git fetch --all" 0
run_in "$LPS/consumer/sub/deep" "fetch relative remote URL from subdir reaches shallow repo (refused)" "git fetch rel" 2
run_in "$LPS/consumer/sub/deep" "pull relative remote URL from subdir reaches shallow repo (refused)" "git pull rel main" 2
run "git -C subdir fetch relative remote URL reaches shallow repo (refused)" "git -C $LPS/consumer/sub/deep fetch rel" 2
run_in "$LPS/consumer/sub/deep" "fetch relative remote URL to full repo from subdir passes (allowed)" "git fetch rel-full" 0

report
