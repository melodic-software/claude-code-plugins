#!/usr/bin/env bash
# test-scope: plugins/guardrails/git-hooks/content-scan.sh plugins/guardrails/git-hooks/gitleaks-scan.sh plugins/guardrails/git-hooks/gitleaks-content.toml plugins/guardrails/git-hooks/pre-push-content.sh
# test-scope: plugins/guardrails/git-hooks/entries.json plugins/guardrails/hooks/resolve-convention-pattern.sh plugins/guardrails/lib/git-hooks/install.mjs
# test-scope: plugins/guardrails/.claude-plugin/plugin.json plugins/guardrails/git-hooks/pre-commit-content.sh plugins/guardrails/git-hooks/reference-verify.sh
# test-scope: plugins/guardrails/hooks/abort-boundary.sh plugins/guardrails/hooks/cli-flag-verify.sh plugins/guardrails/hooks/hook-git.sh plugins/guardrails/hooks/hook-json.sh plugins/guardrails/hooks/hook-output.sh plugins/guardrails/hooks/hook-path.sh plugins/guardrails/hooks/hook-stdin.sh plugins/guardrails/hooks/run-guards.sh
# test-scope: plugins/guardrails/hooks/skill-reference-verify.sh plugins/guardrails/hooks/stale-path-verify.sh plugins/guardrails/lib/git-hooks/check-lib.sh
# test-scope: plugins/guardrails/lib/path-detection/hardcoded-path-patterns.sh plugins/guardrails/lib/path-detection/machine-path-patterns.sh
# test-scope: plugins/guardrails/lib/secret-detection/secret-patterns.sh plugins/guardrails/lib/verification/cli-flag-cache.sh plugins/guardrails/lib/verification/verify-cli-flag.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_INDEX_FILE GIT_CONFIG CLAUDECODE AI_AGENT GIT_EDITOR
unset GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT "${!GIT_CONFIG_KEY_@}" "${!GIT_CONFIG_VALUE_@}"

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CHECK="$HERE/commit-msg-convention.sh"
PLUGIN="$(cd "$HERE/.." && pwd)"
INSTALL="$PLUGIN/lib/git-hooks/install.mjs"
if SH="$(command -v dash)"; then
  echo "running the hook under $SH"
else
  SH="sh"
  echo "note: dash is not on PATH, so the hook runs under sh"
fi

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT
export GIT_CONFIG_GLOBAL="$WORK/no-global" GIT_CONFIG_NOSYSTEM=1

# shellcheck source=../lib/git-hooks-test-helpers.sh
source "$PLUGIN/lib/git-hooks-test-helpers.sh"

n=0
new_repo() {
  n=$((n + 1))
  REPO="$WORK/r$n"
  git init -q -b main "$REPO"
  git -C "$REPO" config user.name t
  git -C "$REPO" config user.email t@example.invalid
  if [[ -n "${1:-}" ]]; then
    mkdir -p "$REPO/docs/conventions"
    printf '%s\n' "$1" >"$REPO/docs/conventions/source-control.yaml"
    git -C "$REPO" add docs/conventions/source-control.yaml
  fi
  return 0
}
folder() {
  mkdir -p "$1/docs/conventions/source-control"
  printf '%s\n' "$2" >"$1/docs/conventions/source-control/commit-convention.yml"
  git -C "$1" add docs/conventions/source-control/commit-convention.yml
}

msg() {
  local repo="$1" text="$2" script="${3:-$CHECK}"
  printf '%s\n' "$text" >"$WORK/msg"
  (cd "$repo" && "$SH" "$script" "$WORK/msg") >/dev/null 2>&1
  echo $?
}

TICKET=$'subject_pattern: \047^[A-Z]+-[0-9]+: .+\047'
CC='subject_pattern: Conventional Commits'
PCRE=$'subject_pattern: \047^(?:feat|fix): .+\047'

new_repo ""
expect "no tracked pattern: any subject passes" 0 "$(msg "$REPO" "whatever subject")"
new_repo "$PCRE"
expect "a PCRE-only pattern is not enforced" 0 "$(msg "$REPO" "whatever subject")"
new_repo ""
mkdir -p "$REPO/.claude"
printf '%s\n' $'## subject_pattern\n^[A-Z]+-[0-9]+: .+' >"$REPO/.claude/source-control.md"
git -C "$REPO" add .claude/source-control.md
expect "a tracked .claude/source-control.md pattern is not enforced" 0 "$(msg "$REPO" "whatever subject")"

new_repo "$TICKET"
expect "ticket pattern: a matching subject passes" 0 "$(msg "$REPO" $'ABC-123: do the thing\n\nBody.')"
expect "ticket pattern: another subject fails" 1 "$(msg "$REPO" $'junk subject\n\nBody.')"
expect "comment lines before the subject are skipped" 0 "$(msg "$REPO" $'# template comment\nABC-9: real subject')"
expect "fixup! passes (autosquash)" 0 "$(msg "$REPO" "fixup! anything at all")"
expect "squash! passes (autosquash)" 0 "$(msg "$REPO" "squash! anything")"
expect "amend! passes (autosquash)" 0 "$(msg "$REPO" "amend! anything")"
expect "an empty message is git's to refuse" 0 "$(msg "$REPO" "")"
noedit() {
  printf '%s\n' "$2" >"$WORK/msg"
  (cd "$1" && GIT_EDITOR=: "$SH" "$CHECK" "$WORK/msg") >/dev/null 2>&1
  echo $?
}
expect "no editor: a # subject is the subject" 1 "$(noedit "$REPO" "#123 fix thing")"
expect "no editor: a # subject is the subject even with a body" 1 "$(noedit "$REPO" $'#123 fix thing\n\nABC-1: body')"
git -C "$REPO" config commit.cleanup strip
expect "commit.cleanup=strip: # lines are comments though no editor ran" 0 "$(noedit "$REPO" $'#123 note\nABC-9: real subject')"
git -C "$REPO" config commit.cleanup verbatim
expect "commit.cleanup=verbatim: a # line is the subject though an editor ran" 1 "$(msg "$REPO" $'#123 note\nABC-9: real subject')"
git -C "$REPO" config --unset commit.cleanup
git -C "$REPO" config core.commentChar ';'
expect "core.commentChar lines are skipped" 0 "$(msg "$REPO" $'; junk comment\nABC-1: subject')"
expect "core.commentChar: a # line is the subject" 1 "$(msg "$REPO" $'# not a comment now\nABC-1: subject')"

new_repo ""
folder "$REPO" "$CC"
expect "Conventional Commits keyword: feat: passes" 0 "$(msg "$REPO" "feat: add thing")"
expect "Conventional Commits keyword: a plain subject fails" 1 "$(msg "$REPO" "junk subject")"
expect "Conventional Commits keyword: a git-written Merge subject passes" 0 "$(msg "$REPO" "Merge branch 'x'")"
expect "Conventional Commits keyword: a git-written Revert subject passes" 0 "$(msg "$REPO" 'Revert "feat: y"')"
expect "Conventional Commits keyword: a git-written Reapply subject passes" 0 "$(msg "$REPO" 'Reapply "feat: y"')"
expect "Conventional Commits keyword: Reapply without a quote still fails" 1 "$(msg "$REPO" "Reapply the thing")"
expect "Conventional Commits keyword: update stuff still fails" 1 "$(msg "$REPO" "update stuff")"
expect "Conventional Commits keyword: Merging without the git form still fails" 1 "$(msg "$REPO" "Mergers and acquisitions")"
expect "Conventional Commits keyword: Revert without a quote still fails" 1 "$(msg "$REPO" "Revert the thing")"
err="$( (cd "$REPO" && printf 'junk subject\n' >"$WORK/msg" && "$SH" "$CHECK" "$WORK/msg") 2>&1 >/dev/null)"
expect "the failure names the subject and how to fix it, never a skip" "yes|no" \
  "$(grep -q 'subject: junk subject' <<<"$err" && echo yes || echo no)|$(grep -qi 'no-verify' <<<"$err" && echo yes || echo no)"
expect "the failure names the folder-form file that holds the pattern" yes \
  "$(grep -q 'subject_pattern in docs/conventions/source-control/commit-convention.yml' <<<"$err" && echo yes || echo no)"

new_repo "subject_pattern: '^(feat|fix): .+'"
folder "$REPO" "$TICKET"
expect "team yaml pattern: a matching subject passes" 0 "$(msg "$REPO" "feat: add thing")"
expect "team yaml pattern: the folder-form shape now fails" 1 "$(msg "$REPO" "ABC-1: folder shape")"
err="$( (cd "$REPO" && printf 'junk subject\n' >"$WORK/msg" && "$SH" "$CHECK" "$WORK/msg") 2>&1 >/dev/null)"
expect "the failure names the team yaml as the pattern's file" yes \
  "$(grep -q 'subject_pattern in docs/conventions/source-control.yaml' <<<"$err" && echo yes || echo no)"

personal() {
  git -C "$1" config core.excludesFile "$WORK/no-global-excludes"
  mkdir -p "$1/docs/conventions"
  printf '%s\n' "subject_pattern: '^[A-Z]+-[0-9]+: .+'" >"$1/docs/conventions/source-control.local.yaml"
  printf '%s\n' 'docs/conventions/**/*.local.*' >"$1/.gitignore"
}
new_repo ""
personal "$REPO"
expect "personal pattern, no team pattern: a matching subject passes" 0 "$(msg "$REPO" "ABC-1: fine")"
expect "personal pattern, no team pattern: another subject fails" 1 "$(msg "$REPO" "junk subject")"
err="$( (cd "$REPO" && printf 'junk subject\n' >"$WORK/msg" && "$SH" "$CHECK" "$WORK/msg") 2>&1 >/dev/null)"
expect "the failure names the personal file and asks for no pull request" "yes|no" \
  "$(grep -q 'subject_pattern in docs/conventions/source-control.local.yaml' <<<"$err" && echo yes || echo no)|$(grep -q 'pull request' <<<"$err" && echo yes || echo no)"
new_repo "$CC"
personal "$REPO"
expect "personal pattern under a team pattern: a subject the team allows passes" 0 "$(msg "$REPO" "feat: add thing")"
expect "personal pattern under a team pattern: a subject only it allows fails" 1 "$(msg "$REPO" "ABC-1: fine")"

mkdir -p "$WORK/lone"
cp "$CHECK" "$WORK/lone/commit-msg-convention.sh"
new_repo "$TICKET"
expect "no resolver anywhere: passes rather than block blind" 0 "$(msg "$REPO" "junk subject" "$WORK/lone/commit-msg-convention.sh")"
lone_err="$( (cd "$REPO" && printf 'junk subject\n' >"$WORK/msg" && "$SH" "$WORK/lone/commit-msg-convention.sh" "$WORK/msg") 2>&1 >/dev/null)"
expect "no resolver anywhere: one notice that the check did not run and how to restore it" "1|yes|yes" \
  "$(grep -c . <<<"$lone_err")|$(grep -q 'did not run' <<<"$lone_err" && echo yes || echo no)|$(grep -q 'resolve-convention-pattern.sh is missing' <<<"$lone_err" && echo yes || echo no)"

mkdir -p "$WORK/stub"
cp "$CHECK" "$WORK/stub/commit-msg-convention.sh"
cat >"$WORK/stub/resolve-convention-pattern.sh" <<'EOF'
#!/bin/sh
[ -n "${STUB_ERR:-}" ] && printf '%s\n' "$STUB_ERR" >&2
[ -n "${STUB_OUT:-}" ] && printf '%s\n' "$STUB_OUT"
exit "${STUB_RC:-0}"
EOF
new_repo ""
stub() {
  printf '%s\n' "$4" >"$WORK/msg"
  STUB_STDOUT="$(cd "$REPO" && STUB_RC="$1" STUB_ERR="$2" STUB_OUT="$3" "$SH" "$WORK/stub/commit-msg-convention.sh" "$WORK/msg" 2>"$WORK/stub.err")"
  STUB_EXIT=$?
  STUB_STDERR="$(<"$WORK/stub.err")"
}
has() { grep -q -- "$1" <<<"$STUB_STDERR" && echo yes || echo no; }
stub 1 "" "" "junk subject"
expect "resolver exit 1, empty stderr: exit 0 and nothing printed" "0|" "$STUB_EXIT|$STUB_STDERR$STUB_STDOUT"
stub 1 "resolve-convention-pattern: broken pointer" "" "junk subject"
expect "resolver exit 1 with stderr: exit 0, one notice holding the diagnostic" "0|1|yes|yes" \
  "$STUB_EXIT|$(grep -c . <<<"$STUB_STDERR")|$(has 'did not run')|$(has 'broken pointer')"
stub 2 "resolve-convention-pattern: usage" "" "junk subject"
expect "resolver exit 2: exit 0, one notice holding the diagnostic" "0|1|yes|yes" \
  "$STUB_EXIT|$(grep -c . <<<"$STUB_STDERR")|$(has 'did not run')|$(has 'usage')"
stub 2 "" "" "junk subject"
expect "resolver exit 2, no stderr: exit 0 and the notice names the status" "0|yes" \
  "$STUB_EXIT|$(has 'exit status 2')"
long_err="resolve-convention-pattern: $(printf 'x%.0s' {1..400})"
stub 2 "$long_err" "" "junk subject"
expect "a resolver diagnostic over 300 bytes is cut and says so" "0|yes" \
  "$STUB_EXIT|$(has '" (cut at 300 bytes)\.$')"
stub 2 "resolve-convention-pattern: usage" "" "junk subject"
expect "a short resolver diagnostic carries no cut marker" "no" "$(has 'cut at 300 bytes')"
stub 0 "" "^[A-Z]+-[0-9]+: .+" "junk subject"
expect "a resolved convention still rejects a non-matching subject" 1 "$STUB_EXIT"
stub 0 "" "^[A-Z]+-[0-9]+: .+" "ABC-1: fine"
expect "a resolved convention still passes a matching subject" "0|" "$STUB_EXIT|$STUB_STDERR"

expect "the sentinel marker stays on line 2 of the source" yes \
  "$(grep -q 'guardrails-commit-msg-convention' < <(sed -n 2p "$CHECK") && echo yes)"

new_repo ""
folder "$REPO" "$TICKET"
git -C "$REPO" commit -q --allow-empty -m "ABC-1: seed"
status="$(node "$INSTALL" copy --scope local --entry commit-msg-convention --repo "$REPO")"
expect "the vendored installer installs the entry" '[{"entry":"commit-msg-convention","status":"installed"}]' "$status"
expect "the resolver asset is installed beside the copy" yes \
  "$(cmp -s "$PLUGIN/hooks/resolve-convention-pattern.sh" "$REPO/.git/hooks/guardrails/resolve-convention-pattern.sh" && echo yes)"
expect "the YAML parser asset is installed beside the copy" yes \
  "$(cmp -s "$PLUGIN/hooks/yaml-subset.awk" "$REPO/.git/hooks/guardrails/yaml-subset.awk" && echo yes)"
git -C "$REPO" commit -q --allow-empty -m "junk subject" 2>/dev/null
expect "git commit runs the installed entry and refuses an off-convention subject" 1 "$?"
git -C "$REPO" commit -q --allow-empty -m "#123 fix thing" 2>/dev/null
expect "git commit -m refuses a subject that starts with #" 1 "$?"
git -C "$REPO" commit -q --allow-empty -m "ABC-2: fine subject" 2>/dev/null
expect "git commit with a matching subject succeeds" 0 "$?"
mkdir -p "$REPO/docs/conventions"
printf '%s\n' "subject_pattern: '^feat: .+'" >"$REPO/docs/conventions/source-control.yaml"
git -C "$REPO" add docs/conventions/source-control.yaml
git -C "$REPO" commit -q -m "feat: track the team yaml" 2>/dev/null
expect "the installed entry accepts a subject the team yaml allows" 0 "$?"
git -C "$REPO" commit -q --allow-empty -m "ABC-3: folder shape" 2>/dev/null
expect "the installed entry enforces the team yaml over the folder form" 1 "$?"
expect "verify reports the entry ok" "ok	commit-msg-convention" \
  "$(node "$INSTALL" verify --repo "$REPO" | grep 'commit-msg-convention')"
new_repo ""
personal "$REPO"
git -C "$REPO" commit -q --allow-empty -m "seed" 2>/dev/null
node "$INSTALL" copy --scope local --entry commit-msg-convention --repo "$REPO" >/dev/null
git -C "$REPO" commit -q --allow-empty -m "junk subject" 2>/dev/null
expect "the installed entry enforces the personal pattern" 1 "$?"
git -C "$REPO" commit -q --allow-empty -m "ABC-4: fine subject" 2>/dev/null
expect "the installed entry accepts a subject the personal pattern allows" 0 "$?"

echo "commit-msg-convention: $PASS passed, $FAIL failed"
((FAIL == 0))
