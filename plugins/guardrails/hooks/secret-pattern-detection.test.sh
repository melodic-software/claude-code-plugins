#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/hooks/secret-pattern-detection.sh plugins/guardrails/git-hooks/gitleaks-content.toml

set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=secret-pattern-detection-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/secret-pattern-detection-test-fixtures.sh"

scan() {
  local label="$1" want="$2" payload="$3"
  shift 3
  expect "$label" "$want" --merge-stderr --payload "$payload" -- "$@"
  OUT="$GUARD_OUT"
}

scan "AWS Access Key → exit 2" 2 "$(write_json "$FIXTURE" "config = '$AWS_TOKEN'")"
assert_contains "AWS → message" "$OUT" "AWS Access Key"

scan "GitHub PAT → exit 2" 2 "$(write_json "$FIXTURE" "token = '$GH_PAT'")"
assert_contains "GH PAT → message" "$OUT" "GitHub PAT"

scan "GitHub App token, 36-char form → exit 2" 2 "$(write_json "$FIXTURE" "token = '$GH_APP_TOKEN'")"
assert_contains "GH App token, 36-char form → message" "$OUT" "GitHub App Token"

scan "GitHub App token, ghs_<APPID>_<JWT> form → exit 2" 2 "$(write_json "$FIXTURE" "token = '$GH_APP_TOKEN_JWT'")"
assert_contains "GH App token, ghs_<APPID>_<JWT> form → message" "$OUT" "GitHub App Token"

b64url() { printf '%s' "$1" | base64 | tr -d '\n=' | tr '+/' '-_'; }
JWT_TAIL=".$(b64url '{"sub":"FAKE-not-a-real-token","iat":0}').$(b64url "$(printf 'FAKE signature, not a real token?>%.0s' {1..10})")"
for header in "$(b64url '{"alg":"RS256","typ":"JWT"}')" "$(b64url '{"kid":"k?~>","alg":"RS256","typ":"JWT"}')"; do
  for tok in "${GHS_PREFIX}$header$JWT_TAIL" "${GHS_PREFIX}123456_$header$JWT_TAIL"; do
    scan "stateless GitHub App token ${tok:0:20}... → exit 2" 2 "$(write_json "$FIXTURE" "token = '$tok'")"
    assert_contains "stateless GitHub App token ${tok:0:20}... → message" "$OUT" "GitHub App Token"
    scan "GitHub App token ${tok:0:20}... after a literal \\n → exit 2" 2 "$(write_json "$FIXTURE" "{\"log\": \"line\\n$tok\"}")"
  done
done

SLOW_SHAPES=(
  "${GHS_PREFIX}1_-:50000" "${GHS_PREFIX}1_eyJ:30000" "${GHS_PREFIX}1_eyJa.:30000" "${GHS_PREFIX}1_eyJ-:30000"
)
for shape in "${SLOW_SHAPES[@]}"; do
  unit="${shape%:*}" count="${shape##*:}"
  printf -v content '%*s' "$count" ''
  printf '%s' "${content// /$unit}" >"$TEST_TMPDIR/slow.txt"
  rc=0
  # shellcheck disable=SC2016  # expanded by the inner bash
  LC_ALL=C.UTF-8 timeout 10 bash -c 'source "$1"; secrets::scan_text "$(<"$2")" >/dev/null || :' \
    _ "$HOOK_DIR/../lib/secret-detection/secret-patterns.sh" "$TEST_TMPDIR/slow.txt" || rc=$?
  assert_exit "scan of '${unit}' x${count} finishes" 0 "$rc"
done

scan "Slack Bot Token → exit 2" 2 "$(write_json "$FIXTURE" "SLACK='$SLACK_TOKEN'")"
assert_contains "Slack → message" "$OUT" "Slack Bot Token"

scan "Stripe Key → exit 2" 2 "$(write_json "$FIXTURE" "STRIPE_KEY='$STRIPE_TOKEN'")"
assert_contains "Stripe → message" "$OUT" "Stripe Key"

scan "OpenAI bare sk- key → exit 2" 2 "$(write_json "$FIXTURE" "OPENAI_KEY='$OPENAI_BARE_KEY'")"
assert_contains "OpenAI bare sk- → message" "$OUT" "OpenAI API Key"

CLAUDE_OAUTH_PREFIX='sk-ant-o'
CLAUDE_OAUTH_DIR="$TEST_TMPDIR/claude-oauth"
mkdir "$CLAUDE_OAUTH_DIR"
for kind in at01 rt01; do
  claude_oauth_token="$CLAUDE_OAUTH_PREFIX$kind-$(printf 'aB3_-%.0s' {1..19})"
  scan "Claude OAuth token, $kind → exit 2" 2 "$(write_json "$FIXTURE" "CLAUDE_CODE_OAUTH_TOKEN='$claude_oauth_token'")"
  assert_contains "Claude OAuth token, $kind → message" "$OUT" "Anthropic OAuth Token"
  printf '%s\n' "$claude_oauth_token" >"$CLAUDE_OAUTH_DIR/$kind"
done
if command -v gitleaks >/dev/null 2>&1; then
  assert_eq "gitleaks-content.toml finds both Claude OAuth tokens" \
    "at01: secret-anthropic-oauth: Anthropic OAuth Token
rt01: secret-anthropic-oauth: Anthropic OAuth Token" \
    "$(gitleaks dir "$CLAUDE_OAUTH_DIR" --config "$HOOK_DIR/../git-hooks/gitleaks-content.toml" \
      --exit-code 0 --no-banner --log-level error --redact --report-format json --report-path - |
      jq -r '.[] | "\(.File | sub(".*[/\\\\]"; "")): \(.RuleID): \(.Description)"' | sort)"
else
  echo "skip: gitleaks is not on PATH, so gitleaks-content.toml was not run"
fi

scan "PEM private key → exit 2" 2 "$(write_json "$FIXTURE" "$PEM_HEADER")"
assert_contains "PEM → message" "$OUT" "Private Key (PEM)"

scan "Edit new_string → exit 2" 2 "$(edit_json "$FIXTURE" "old to '$AWS_TOKEN'")"

scan "NotebookEdit new_source → exit 2" 2 "$(notebook_json "$FIXTURE" "secret = '$AWS_TOKEN'")"

NUL_PAYLOAD=$(MSYS_NO_PATHCONV=1 jq -nc --arg fp "$FIXTURE" --arg tok "$AWS_TOKEN" \
  '{tool_name:"Write",tool_input:{file_path:$fp,content:("harmless first line" + ([0] | implode) + "config = " + $tok)}}')
scan "secret AFTER a NUL byte in content → exit 2" 2 "$NUL_PAYLOAD"
assert_contains "secret after NUL → NUL refusal message" "$OUT" "NUL byte"

IN_PROJECT_PAYLOAD=$(write_json "$SCOPE_REPO/src/config.env" "config = '$AWS_TOKEN'")
scan "in-project secret with PROJECT_DIR set → exit 2" 2 "$IN_PROJECT_PAYLOAD" CLAUDE_PROJECT_DIR="$SCOPE_REPO"
assert_contains "in-project secret → message" "$OUT" "AWS Access Key"

scan "trailing-slash PROJECT_DIR still scans in-project file → exit 2" 2 "$IN_PROJECT_PAYLOAD" CLAUDE_PROJECT_DIR="$SCOPE_REPO/"

scan "backslash-spelled repo root still scans in-project file → exit 2" 2 "$IN_PROJECT_PAYLOAD" CLAUDE_PROJECT_DIR="${SCOPE_REPO//\//\\}"

if [[ "$OSTYPE" == msys* || "$OSTYPE" == cygwin* ]]; then NB_BASE="C:/spd-nb-root"; else NB_BASE="/spd-nb-root"; fi
NB_FILE="$NB_BASE/nb/x.ipynb"

for NB_VIA in direct dispatched; do
  guard_invoke --via "$NB_VIA" --merge-stderr --payload "$(nb_json "$NB_FILE" "secret = '$AWS_TOKEN'")" "${NB_ALSO[@]}"
  assert_exit "NotebookEdit real shape, no root ($NB_VIA) → exit 2" 2 "$GUARD_RC"
  assert_contains "NotebookEdit real shape ($NB_VIA) → names the pattern" "$GUARD_OUT" "AWS Access Key"
  assert_contains "NotebookEdit real shape ($NB_VIA) → names the notebook path" "$GUARD_OUT" "$NB_FILE"
done
nb_both "NotebookEdit edit_mode insert with a secret → exit 2" 2 "GitHub PAT" \
  "$(nb_json "$NB_FILE" "token = '$GH_PAT'" insert)"
nb_both "NotebookEdit clean new_source → exit 0" 0 "" "$(nb_json "$NB_FILE" "print('hello')")"
nb_both "NotebookEdit edit_mode delete, empty new_source → exit 0" 0 "" "$(nb_json "$NB_FILE" "" delete)"
nb_both "NotebookEdit to an allowlisted path → exit 0" 0 "" \
  "$(nb_json "$NB_BASE/tests/fixtures/x.ipynb" "secret = '$AWS_TOKEN'")"

NB_REPO="$TEST_TMPDIR/nbrepo"
mkdir -p "$NB_REPO"
git -C "$NB_REPO" init -q
[[ "$OSTYPE" == msys* || "$OSTYPE" == cygwin* ]] && NB_REPO=$(cygpath -l -m "$NB_REPO")
nb_both "NotebookEdit in a honored root → exit 2" 2 "AWS Access Key" \
  "$(nb_json "$NB_REPO/nb/x.ipynb" "secret = '$AWS_TOKEN'")" CLAUDE_PROJECT_DIR="$NB_REPO"
nb_both "NotebookEdit outside a honored root → exit 0" 0 "" \
  "$(nb_json "$NB_FILE" "secret = '$AWS_TOKEN'")" CLAUDE_PROJECT_DIR="$NB_REPO"
nb_both "NotebookEdit in-root notebook_path, out-of-root file_path → exit 2" 2 "AWS Access Key" \
  "$(nb_json "$NB_REPO/nb/x.ipynb" "secret = '$AWS_TOKEN'" "" "$NB_FILE")" CLAUDE_PROJECT_DIR="$NB_REPO"
nb_both "NotebookEdit out-of-root notebook_path, in-root file_path → exit 0" 0 "" \
  "$(nb_json "$NB_FILE" "secret = '$AWS_TOKEN'" "" "$NB_REPO/nb/x.ipynb")" CLAUDE_PROJECT_DIR="$NB_REPO"

NB_NUL=$(MSYS_NO_PATHCONV=1 jq -nc --arg np "$NB_FILE" --arg tok "$AWS_TOKEN" \
  '{tool_name:"NotebookEdit",tool_input:{notebook_path:($np + ([0] | implode) + ".ipynb"),new_source:("x = " + $tok)}}')
nb_both "NotebookEdit NUL inside notebook_path → exit 2" 2 "NUL byte" "$NB_NUL"

OUTSIDE_PAYLOAD=$(write_json "$TEST_TMPDIR/elsewhere/src/config.env" "config = '$AWS_TOKEN'")

scan "non-repo root: outside write still scanned → exit 2" 2 "$OUTSIDE_PAYLOAD" CLAUDE_PROJECT_DIR="$NONREPO"
assert_contains "non-repo root: outside write names the pattern" "$OUT" "AWS Access Key"

HOME_REPO="$TEST_TMPDIR/homerepo"
mkdir -p "$HOME_REPO/user"
git -C "$HOME_REPO" init -q
scan "root is a repo AND home: outside write scanned → exit 2" 2 "$OUTSIDE_PAYLOAD" HOME="$HOME_REPO" CLAUDE_PROJECT_DIR="$HOME_REPO"
scan "root is home with a trailing slash on HOME → exit 2" 2 "$OUTSIDE_PAYLOAD" HOME="$HOME_REPO/" CLAUDE_PROJECT_DIR="$HOME_REPO"
scan "root is a repo that is an ancestor of home → exit 2" 2 "$OUTSIDE_PAYLOAD" HOME="$HOME_REPO/user" CLAUDE_PROJECT_DIR="$HOME_REPO"
scan "HOME unset, USERPROFILE is the repo root → exit 2" 2 "$OUTSIDE_PAYLOAD" -u HOME USERPROFILE="$HOME_REPO" CLAUDE_PROJECT_DIR="$HOME_REPO"

scan "real repo root: outside write → exit 0" 0 "$OUTSIDE_PAYLOAD" CLAUDE_PROJECT_DIR="$SCOPE_REPO"
assert_silent "real repo root: outside write → no stderr" "$OUT"

scan "backslash-spelled real repo root: outside write → exit 0" 0 "$OUTSIDE_PAYLOAD" CLAUDE_PROJECT_DIR="${SCOPE_REPO//\//\\}"
assert_silent "backslash-spelled real repo root: outside write → no stderr" "$OUT"

H="$HOME_REPO"
mkdir -p "$H/~"
for SPELLED in "$H/." "${H%/*}//${H##*/}" "$H/../${H##*/}" "$H/user/.." "$H/~/.."; do
  scan "unnormalized root '$SPELLED': outside write scanned → exit 2" 2 "$OUTSIDE_PAYLOAD" HOME="$H" CLAUDE_PROJECT_DIR="$SPELLED"
done

SPELL_HOME="$TEST_TMPDIR/spell-home"
mkdir -p "$SPELL_HOME" "$SCOPE_REPO/src" "${SCOPE_REPO%/*}/x"
for SPELLED in "${SCOPE_REPO%/*}/./${SCOPE_REPO##*/}" "$SCOPE_REPO/src/.." \
  "$SCOPE_REPO/." "${SCOPE_REPO%/*}/x/../${SCOPE_REPO##*/}"; do
  scan "dot-spelled root '$SPELLED', HOME elsewhere: in-project write scanned → exit 2" 2 "$IN_PROJECT_PAYLOAD" HOME="$SPELL_HOME" USERPROFILE="" CLAUDE_PROJECT_DIR="$SPELLED"
done

TILDE_REPO="$TEST_TMPDIR/tilde~repo"
mkdir -p "$TILDE_REPO"
git -C "$TILDE_REPO" init -q
scan "repo root containing '~': outside write scanned → exit 2" 2 "$OUTSIDE_PAYLOAD" CLAUDE_PROJECT_DIR="$TILDE_REPO"

for SPELLED in "$SCOPE_REPO//" "${SCOPE_REPO//\//\\}\\\\"; do
  scan "root '$SPELLED': in-project write scanned → exit 2" 2 "$IN_PROJECT_PAYLOAD" CLAUDE_PROJECT_DIR="$SPELLED"
  scan "root '$SPELLED': outside write scanned → exit 2" 2 "$OUTSIDE_PAYLOAD" CLAUDE_PROJECT_DIR="$SPELLED"
done

expect "relative root '.' inside a repo: outside write scanned → exit 2" 2 --merge-stderr --chdir "$SCOPE_REPO" \
  --payload "$OUTSIDE_PAYLOAD" -- CLAUDE_PROJECT_DIR=.

if make_dir_link "$HOME_REPO" "$TEST_TMPDIR/home-link"; then
  scan "root is a link to home: outside write scanned → exit 2" 2 "$OUTSIDE_PAYLOAD" HOME="$HOME_REPO" CLAUDE_PROJECT_DIR="$TEST_TMPDIR/home-link"
else
  echo "skip: root is a link to home (no directory link could be made on this host)"
fi

ELSEWHERE_HOME="$TEST_TMPDIR/elsewhere-home"
mkdir -p "$ELSEWHERE_HOME"
scan "root is USERPROFILE while HOME is elsewhere: outside write scanned → exit 2" 2 "$OUTSIDE_PAYLOAD" HOME="$ELSEWHERE_HOME" USERPROFILE="$HOME_REPO" CLAUDE_PROJECT_DIR="$HOME_REPO"
scan "HOME unset, USERPROFILE elsewhere: real repo root keeps scope → exit 0" 0 "$OUTSIDE_PAYLOAD" -u HOME USERPROFILE="$ELSEWHERE_HOME" CLAUDE_PROJECT_DIR="$SCOPE_REPO"

expect "empty HOME and USERPROFILE: outside write scanned → exit 2" 2 --merge-stderr --chdir "$TEST_TMPDIR" \
  --payload "$OUTSIDE_PAYLOAD" -- HOME="" USERPROFILE="" CLAUDE_PROJECT_DIR="$SCOPE_REPO"

FAKE_FILE="$TEST_TMPDIR/fake-gitfile"
mkdir -p "$FAKE_FILE"
: >"$FAKE_FILE/.git"
scan "empty .git file: outside write scanned → exit 2" 2 "$OUTSIDE_PAYLOAD" CLAUDE_PROJECT_DIR="$FAKE_FILE"
FAKE_DIR="$TEST_TMPDIR/fake-gitdir"
mkdir -p "$FAKE_DIR/.git"
scan "empty .git directory (no HEAD): outside write scanned → exit 2" 2 "$OUTSIDE_PAYLOAD" CLAUDE_PROJECT_DIR="$FAKE_DIR"
WT_MAIN="$TEST_TMPDIR/wt-main"
WT_LINK="$TEST_TMPDIR/wt-link"
mkdir -p "$WT_MAIN"
git -C "$WT_MAIN" init -q
git -C "$WT_MAIN" -c user.email=t@t.test -c user.name=t commit -q --allow-empty -m seed
git -C "$WT_MAIN" worktree add -q "$WT_LINK" >/dev/null 2>&1
if [[ -f "$WT_LINK/.git" ]]; then
  scan "linked worktree root (.git gitdir: file): outside write → exit 0" 0 "$OUTSIDE_PAYLOAD" CLAUDE_PROJECT_DIR="$WT_LINK"
else
  bad "linked worktree root: git worktree add produced no .git file"
fi

if [[ "$OSTYPE" == msys* || "$OSTYPE" == cygwin* ]] && command -v cygpath >/dev/null 2>&1; then
  HOME_REPO_M=$(git -C "$HOME_REPO" rev-parse --show-toplevel)
  HOME_REPO_U="/${HOME_REPO_M:0:1}${HOME_REPO_M:2}"
  scan "msys: the C:/ root alone is honored when HOME is elsewhere → exit 0" 0 "$OUTSIDE_PAYLOAD" HOME="$SCOPE_REPO" CLAUDE_PROJECT_DIR="$HOME_REPO_M"
  scan "msys: C:/ root vs lower-cased /c/ HOME is home → exit 2" 2 "$OUTSIDE_PAYLOAD" HOME="${HOME_REPO_U,,}" CLAUDE_PROJECT_DIR="$HOME_REPO_M"
  scan "msys: upper-cased /C/ HOME and trailing slashes still match → exit 2" 2 "$OUTSIDE_PAYLOAD" HOME="${HOME_REPO_U^^}/" CLAUDE_PROJECT_DIR="$HOME_REPO_M/"
fi

report
