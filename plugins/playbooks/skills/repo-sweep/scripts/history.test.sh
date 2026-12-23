#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/history.sh"
TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$TMP"' EXIT

_sd="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/playbooks/lib/test-helpers.sh
source "${_sd%/*/*/*}/lib/test-helpers.sh"
unset _sd

mkdir -p "$TMP/bin" "$TMP/gh"
cat >"$TMP/bin/gh" <<'EOF'
#!/usr/bin/env bash
printf '%s\n' "$*" >>"$GH_LOG"
case "$*" in
"pr list --state merged --search head:chore/repo-sweep- --limit 1000 "*) cat "$GH_DIR/merged.json" ;;
*) printf 'gh stub: unexpected: %s\n' "$*" >&2; exit 64 ;;
esac
EOF
chmod +x "$TMP/bin/gh"
printf '#!/usr/bin/env bash\necho "2.1.283 (Claude Code)"\n' >"$TMP/bin/claude"
chmod +x "$TMP/bin/claude"

gitf() { git -c user.name=fixture -c user.email=fixture@example.invalid -c commit.gpgsign=false -c core.hooksPath=/dev/null "$@"; }
repo="$TMP/repo"
mkdir -p "$repo"
gitf -C "$repo" init --quiet
commit() { gitf -C "$repo" commit --quiet --no-verify --allow-empty -m "$1"; }
trailers() { printf 'step\n\nScope decisions:\n- q: a\n\nPlaybook: fixture\n%s\nCo-Authored-By: F <f@example.invalid>\n' "$1"; }
commit "$(trailers $'Playbook-Step: a:x@1.9\nPlaybook-Step: b:x@1.0')"
commit "$(trailers $'Playbook-Step: claude-api@builtin\nPlaybook-Step: loop@builtin-2.1.283')"
gitf -C "$repo" update-ref refs/remotes/origin/main HEAD
gitf -C "$repo" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
commit "$(trailers 'Playbook-Step: new:x@1.0')"
assert_eq "fixture trailers parse" "claude-api@builtin
loop@builtin-2.1.283" \
  "$(git -C "$repo" log -1 --format='%(trailers:key=Playbook-Step,valueonly)' origin/HEAD | awk NF)"

jq -n '{version: 2, plugins: {
  "a@m": [{scope: "user", version: "2.0"}], "b@m": [{scope: "user", version: "1.0"}],
  "c@m": [{scope: "user", version: "3.0"}], "d@m": [{scope: "user", version: "1.0"}],
  "new@m": [{scope: "user", version: "1.0"}], "p@m": [{scope: "user", version: "1.0"}], "n@m": [{scope: "user", version: "1.0"}]}}' >"$TMP/installed.json"

body() {
  printf 'Summary\n<!-- repo-sweep:begin playbook=fixture -->\r\n'
  printf '%s\r\n' "$@"
  printf '<!-- repo-sweep:end -->\r\n'
}
# shellcheck disable=SC2016 # literal payload, never expanded
jq -n --arg old "$(body '- [x] e-rerun: a:x@0.5, committed 1111111' '- [ ] e-run: new:x' \
  '- [x] e-cleared: b:x@1.0, no findings, partial coverage: docs only' '- [x] e-still: b:x@1.0, no findings' \
  '- [x] e-na: n:x@0.5, no findings' '- [x] e-bare-x: b:x@1.0, no findings, partial coverage: docs only' \
  '- [x] e-filed-newest: b:x@1.0, no findings, partial coverage: docs only')" \
  --arg new "$(body '- [x] e-rerun: a:x@1.0, committed 2222222' '- [x] e-unknown: gone:x@3.0, no findings' \
    '- [x] e-multi: c:x@2.0, d:x, no findings' '- [x] e-bare: d:x' \
    '- [x] e-same: b:x@1.0, no findings, partial coverage: docs only' '- [x] e-commit-partial: p:x@1.0, committed abc1234, partial coverage: 2 files' '- [x] e-declined: p:x@1.0, findings declined (2)' \
    '- [x] e-still: b:x@1.0, no findings, partial coverage: docs only' '- [x] e-bare-x: b:x' \
    '- [x] e-filed: p:x@1.0, filed https://github.com/o/r/issues/1' '- [x] e-filed-changed: a:x@0.5, filed https://github.com/o/r/issues/2' \
    '- [x] e-filed-newest: b:x@1.0, filed https://github.com/o/r/issues/3')" \
  --arg decoy "$(body '- [x] e-run: new:x@9.0, no findings')" \
  --arg unsafe "$(body '- [x] e-same: b:x@$(touch pwned), no findings, partial coverage: docs only' \
    '- [x] e-cleared: b:x@1.0, no findings' '- [x] e-na: not applicable: no tracked tests 1.0' '- [x] e-na-at: not applicable: no skill@files' '- [x] e-na-partial: b:x@1.0, no findings, partial coverage: not applicable: docs')" '[
  {headRefName: "chore/repo-sweep-fixture-20260101", mergedAt: "2026-01-01T00:00:00Z", body: $old},
  {headRefName: "chore/repo-sweep-fixture-20260201", mergedAt: "2026-02-01T00:00:00Z", body: $new},
  {headRefName: "fix/chore/repo-sweep-x", mergedAt: "2026-03-01T00:00:00Z", body: $decoy},
  {headRefName: "chore/repo-sweep-fork", mergedAt: "2026-04-01T00:00:00Z", body: $decoy, isCrossRepository: true},
  {headRefName: "chore/repo-sweep-fixture-20260501", mergedAt: "2026-05-01T00:00:00Z", body: $unsafe}]' >"$TMP/gh/merged.json"

printf '%s\n' '# Playbook: fixture' '## Phase 1: x' \
  '### e-run' '- skill: new:x' '### e-rerun' '- skill: a:x' '### e-same' '- skill: b:x' \
  '### e-builtin' '- skill: claude-api' '### e-builtin-same' '- skill: loop' '### e-unknown' '- skill: gone:x' \
  '### e-multi' '- skill: c:x, d:x' '### e-cleared' '- skill: b:x' '### e-still' '- skill: b:x' \
  '### e-na' '- skill: n:x' '### e-commit-partial' '- skill: p:x' '### e-declined' '- skill: p:x' '### e-bare-x' '- skill: b:x' \
  '### e-filed' '- skill: p:x' '### e-filed-changed' '- skill: a:x' '### e-filed-newest' '- skill: b:x' \
  '### e-na-at' '- skill: new:x' '### e-na-partial' '- skill: b:x' >"$TMP/cat.md"

run() {
  (cd "$repo" && PATH="$TMP/bin:$PATH" GH_DIR="$TMP/gh" GH_LOG="$TMP/gh.log" CLAUDE_CONFIG_DIR="$TMP/cfg" \
    REPO_SWEEP_INSTALLED_PLUGINS="$TMP/installed.json" REPO_SWEEP_PLUGIN_DIRS="" \
    GIT_CEILING_DIRECTORIES="$TMP" bash "$SCRIPT" "$@")
}

T=$'\t'
out=$(run "$TMP/cat.md" 2>"$TMP/err")
assert_eq "exit 0" "0" "$?"
assert_eq "recommendations: PR markers beat trailers, newest merge wins, decoy branch, fork PR, unsafe version, and HEAD-only trailer ignored" \
  "e-run${T}run${T}never ran: new:x
e-rerun${T}rerun${T}version changed: a:x 1.0 -> 2.0
e-same${T}rerun${T}partial coverage on a prior sweep
e-builtin${T}rerun${T}version changed: claude-api builtin -> builtin-2.1.283
e-builtin-same${T}rerun-optional${T}same version ran: loop@builtin-2.1.283
e-unknown${T}rerun-optional${T}same version ran: gone:x@3.0 (current version unknown)
e-multi${T}run${T}never ran: d:x
e-cleared${T}rerun-optional${T}same version ran: b:x@1.0
e-still${T}rerun${T}partial coverage on a prior sweep
e-na${T}rerun${T}version changed: n:x 0.5 -> 1.0
e-commit-partial${T}rerun${T}partial coverage on a prior sweep
e-declined${T}rerun-optional${T}same version ran: p:x@1.0
e-bare-x${T}rerun${T}partial coverage on a prior sweep
e-filed${T}rerun-optional${T}same version ran: p:x@1.0
e-filed-changed${T}rerun${T}version changed: a:x 1.0 -> 2.0
e-filed-newest${T}rerun-optional${T}same version ran: b:x@1.0
e-na-at${T}run${T}never ran: new:x
e-na-partial${T}rerun${T}partial coverage on a prior sweep" "$out"
assert_eq "no warning when gh works" "" "$(cat "$TMP/err")"
case "$(cat "$TMP/gh.log")" in
  *"--limit 1000"*"--json headRefName,body,mergedAt,isCrossRepository"*) pass "gh called with --limit 1000" ;;
  *) fail "gh called with --limit 1000" "--limit 1000" "$(cat "$TMP/gh.log")" ;;
esac

mv "$TMP/gh/merged.json" "$TMP/gh/merged.json.off"
out=$(run "$TMP/cat.md" 2>"$TMP/err")
assert_eq "gh failing: exit 0" "0" "$?"
assert_eq "gh failing: trailers only" "e-rerun${T}rerun${T}version changed: a:x 1.9 -> 2.0" "$(grep '^e-rerun' <<<"$out")"
case "$(cat "$TMP/err")" in
  *"trailers only"*) pass "gh failing: warning on stderr" ;;
  *) fail "gh failing: warning on stderr" "*trailers only*" "$(cat "$TMP/err")" ;;
esac

run >/dev/null 2>&1
assert_eq "no catalog: usage exit 2" "2" "$?"

out=$(cd "$repo" && run_under_gh_cool_down "$TMP/cool" env CLAUDE_CONFIG_DIR="$TMP/cfg" \
  REPO_SWEEP_INSTALLED_PLUGINS="$TMP/installed.json" REPO_SWEEP_PLUGIN_DIRS="" \
  GIT_CEILING_DIRECTORIES="$TMP" bash "$SCRIPT" "$TMP/cat.md" 2>&1)
assert_contains "a live GitHub cool-down falls back to commit trailers" "$out" "gh unavailable or unauthenticated"
assert_eq "a live GitHub cool-down: gh goes through lib/gh.sh and is not called" absent \
  "$([[ -e "$TMP/cool/gh-called" ]] && echo present || echo absent)"

if ((FAILED)); then
  printf '%d FAILED\n' "$FAILED" >&2
  exit 1
fi
printf 'history.test.sh: all passed\n'
