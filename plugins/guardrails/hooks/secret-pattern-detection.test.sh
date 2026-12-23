#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/hooks.json plugins/guardrails/hooks/secret-pattern-detection.sh

set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

# shellcheck source=secret-pattern-detection-test-fixtures.sh
source "$(dirname "${BASH_SOURCE[0]}")/secret-pattern-detection-test-fixtures.sh"

OUT=$(bash "$HOOK" <<<"$(write_json "$FIXTURE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "AWS Access Key → exit 2" 2 "$RC"
assert_contains "AWS → message" "$OUT" "AWS Access Key"

OUT=$(bash "$HOOK" <<<"$(write_json "$FIXTURE" "token = '$GH_PAT'")" 2>&1)
RC=$?
assert_exit "GitHub PAT → exit 2" 2 "$RC"
assert_contains "GH PAT → message" "$OUT" "GitHub PAT"

OUT=$(bash "$HOOK" <<<"$(write_json "$FIXTURE" "token = '$GH_APP_TOKEN'")" 2>&1)
RC=$?
assert_exit "GitHub App token, 36-char form → exit 2" 2 "$RC"
assert_contains "GH App token, 36-char form → message" "$OUT" "GitHub App Token"

OUT=$(bash "$HOOK" <<<"$(write_json "$FIXTURE" "token = '$GH_APP_TOKEN_JWT'")" 2>&1)
RC=$?
assert_exit "GitHub App token, ghs_<APPID>_<JWT> form → exit 2" 2 "$RC"
assert_contains "GH App token, ghs_<APPID>_<JWT> form → message" "$OUT" "GitHub App Token"

b64url() { printf '%s' "$1" | base64 | tr -d '\n=' | tr '+/' '-_'; }
JWT_TAIL=".$(b64url '{"sub":"FAKE-not-a-real-token","iat":0}').$(b64url "$(printf 'FAKE signature, not a real token?>%.0s' {1..10})")"
for header in "$(b64url '{"alg":"RS256","typ":"JWT"}')" "$(b64url '{"kid":"k?~>","alg":"RS256","typ":"JWT"}')"; do
  for tok in "${GHS_PREFIX}$header$JWT_TAIL" "${GHS_PREFIX}123456_$header$JWT_TAIL"; do
    OUT=$(bash "$HOOK" <<<"$(write_json "$FIXTURE" "token = '$tok'")" 2>&1)
    RC=$?
    assert_exit "stateless GitHub App token ${tok:0:20}... → exit 2" 2 "$RC"
    assert_contains "stateless GitHub App token ${tok:0:20}... → message" "$OUT" "GitHub App Token"
    OUT=$(bash "$HOOK" <<<"$(write_json "$FIXTURE" "{\"log\": \"line\\n$tok\"}")" 2>&1)
    RC=$?
    assert_exit "GitHub App token ${tok:0:20}... after a literal \\n → exit 2" 2 "$RC"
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

OUT=$(bash "$HOOK" <<<"$(write_json "$FIXTURE" "SLACK='$SLACK_TOKEN'")" 2>&1)
RC=$?
assert_exit "Slack Bot Token → exit 2" 2 "$RC"
assert_contains "Slack → message" "$OUT" "Slack Bot Token"

OUT=$(bash "$HOOK" <<<"$(write_json "$FIXTURE" "STRIPE_KEY='$STRIPE_TOKEN'")" 2>&1)
RC=$?
assert_exit "Stripe Key → exit 2" 2 "$RC"
assert_contains "Stripe → message" "$OUT" "Stripe Key"

OUT=$(bash "$HOOK" <<<"$(write_json "$FIXTURE" "OPENAI_KEY='$OPENAI_BARE_KEY'")" 2>&1)
RC=$?
assert_exit "OpenAI bare sk- key → exit 2" 2 "$RC"
assert_contains "OpenAI bare sk- → message" "$OUT" "OpenAI API Key"

OUT=$(bash "$HOOK" <<<"$(write_json "$FIXTURE" "$PEM_HEADER")" 2>&1)
RC=$?
assert_exit "PEM private key → exit 2" 2 "$RC"
assert_contains "PEM → message" "$OUT" "Private Key (PEM)"

OUT=$(bash "$HOOK" <<<"$(edit_json "$FIXTURE" "old to '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "Edit new_string → exit 2" 2 "$RC"

OUT=$(bash "$HOOK" <<<"$(notebook_json "$FIXTURE" "secret = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "NotebookEdit new_source → exit 2" 2 "$RC"

NUL_PAYLOAD=$(MSYS_NO_PATHCONV=1 jq -nc --arg fp "$FIXTURE" --arg tok "$AWS_TOKEN" \
  '{tool_name:"Write",tool_input:{file_path:$fp,content:("harmless first line" + ([0] | implode) + "config = " + $tok)}}')
OUT=$(bash "$HOOK" <<<"$NUL_PAYLOAD" 2>&1)
RC=$?
assert_exit "secret AFTER a NUL byte in content → exit 2" 2 "$RC"
assert_contains "secret after NUL → NUL refusal message" "$OUT" "NUL byte"

OUT=$(CLAUDE_PROJECT_DIR="$SCOPE_REPO" bash "$HOOK" <<<"$(write_json "$SCOPE_REPO/src/config.env" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "in-project secret with PROJECT_DIR set → exit 2" 2 "$RC"
assert_contains "in-project secret → message" "$OUT" "AWS Access Key"

OUT=$(CLAUDE_PROJECT_DIR="$SCOPE_REPO/" bash "$HOOK" <<<"$(write_json "$SCOPE_REPO/src/config.env" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "trailing-slash PROJECT_DIR still scans in-project file → exit 2" 2 "$RC"

OUT=$(CLAUDE_PROJECT_DIR="${SCOPE_REPO//\//\\}" bash "$HOOK" <<<"$(write_json "$SCOPE_REPO/src/config.env" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "backslash-spelled repo root still scans in-project file → exit 2" 2 "$RC"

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

OUTSIDE_FILE="$TEST_TMPDIR/elsewhere/src/config.env"

OUT=$(CLAUDE_PROJECT_DIR="$NONREPO" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "non-repo root: outside write still scanned → exit 2" 2 "$RC"
assert_contains "non-repo root: outside write names the pattern" "$OUT" "AWS Access Key"

HOME_REPO="$TEST_TMPDIR/homerepo"
mkdir -p "$HOME_REPO/user"
git -C "$HOME_REPO" init -q
OUT=$(env HOME="$HOME_REPO" CLAUDE_PROJECT_DIR="$HOME_REPO" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "root is a repo AND home: outside write scanned → exit 2" 2 "$RC"
OUT=$(env HOME="$HOME_REPO/" CLAUDE_PROJECT_DIR="$HOME_REPO" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "root is home with a trailing slash on HOME → exit 2" 2 "$RC"
OUT=$(env HOME="$HOME_REPO/user" CLAUDE_PROJECT_DIR="$HOME_REPO" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "root is a repo that is an ancestor of home → exit 2" 2 "$RC"
OUT=$(env -u HOME USERPROFILE="$HOME_REPO" CLAUDE_PROJECT_DIR="$HOME_REPO" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "HOME unset, USERPROFILE is the repo root → exit 2" 2 "$RC"

OUT=$(CLAUDE_PROJECT_DIR="$SCOPE_REPO" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "real repo root: outside write → exit 0" 0 "$RC"
assert_silent "real repo root: outside write → no stderr" "$OUT"

OUT=$(CLAUDE_PROJECT_DIR="${SCOPE_REPO//\//\\}" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "backslash-spelled real repo root: outside write → exit 0" 0 "$RC"
assert_silent "backslash-spelled real repo root: outside write → no stderr" "$OUT"

H="$HOME_REPO"
mkdir -p "$H/~"
for SPELLED in "$H/." "${H%/*}//${H##*/}" "$H/../${H##*/}" "$H/user/.." "$H/~/.."; do
  OUT=$(env HOME="$H" CLAUDE_PROJECT_DIR="$SPELLED" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
  RC=$?
  assert_exit "unnormalized root '$SPELLED': outside write scanned → exit 2" 2 "$RC"
done

SPELL_HOME="$TEST_TMPDIR/spell-home"
mkdir -p "$SPELL_HOME" "$SCOPE_REPO/src" "${SCOPE_REPO%/*}/x"
for SPELLED in "${SCOPE_REPO%/*}/./${SCOPE_REPO##*/}" "$SCOPE_REPO/src/.." \
  "$SCOPE_REPO/." "${SCOPE_REPO%/*}/x/../${SCOPE_REPO##*/}"; do
  OUT=$(env HOME="$SPELL_HOME" USERPROFILE="" CLAUDE_PROJECT_DIR="$SPELLED" bash "$HOOK" <<<"$(write_json "$SCOPE_REPO/src/config.env" "config = '$AWS_TOKEN'")" 2>&1)
  RC=$?
  assert_exit "dot-spelled root '$SPELLED', HOME elsewhere: in-project write scanned → exit 2" 2 "$RC"
done

TILDE_REPO="$TEST_TMPDIR/tilde~repo"
mkdir -p "$TILDE_REPO"
git -C "$TILDE_REPO" init -q
OUT=$(CLAUDE_PROJECT_DIR="$TILDE_REPO" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "repo root containing '~': outside write scanned → exit 2" 2 "$RC"

for SPELLED in "$SCOPE_REPO//" "${SCOPE_REPO//\//\\}\\\\"; do
  OUT=$(CLAUDE_PROJECT_DIR="$SPELLED" bash "$HOOK" <<<"$(write_json "$SCOPE_REPO/src/config.env" "config = '$AWS_TOKEN'")" 2>&1)
  RC=$?
  assert_exit "root '$SPELLED': in-project write scanned → exit 2" 2 "$RC"
  OUT=$(CLAUDE_PROJECT_DIR="$SPELLED" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
  RC=$?
  assert_exit "root '$SPELLED': outside write scanned → exit 2" 2 "$RC"
done

OUT=$(cd "$SCOPE_REPO" && CLAUDE_PROJECT_DIR=. bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "relative root '.' inside a repo: outside write scanned → exit 2" 2 "$RC"

if make_dir_link "$HOME_REPO" "$TEST_TMPDIR/home-link"; then
  OUT=$(env HOME="$HOME_REPO" CLAUDE_PROJECT_DIR="$TEST_TMPDIR/home-link" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
  RC=$?
  assert_exit "root is a link to home: outside write scanned → exit 2" 2 "$RC"
else
  echo "skip: root is a link to home (no directory link could be made on this host)"
fi

ELSEWHERE_HOME="$TEST_TMPDIR/elsewhere-home"
mkdir -p "$ELSEWHERE_HOME"
OUT=$(env HOME="$ELSEWHERE_HOME" USERPROFILE="$HOME_REPO" CLAUDE_PROJECT_DIR="$HOME_REPO" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "root is USERPROFILE while HOME is elsewhere: outside write scanned → exit 2" 2 "$RC"
OUT=$(env -u HOME USERPROFILE="$ELSEWHERE_HOME" CLAUDE_PROJECT_DIR="$SCOPE_REPO" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "HOME unset, USERPROFILE elsewhere: real repo root keeps scope → exit 0" 0 "$RC"

OUT=$(cd "$TEST_TMPDIR" && env HOME="" USERPROFILE="" CLAUDE_PROJECT_DIR="$SCOPE_REPO" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "empty HOME and USERPROFILE: outside write scanned → exit 2" 2 "$RC"

FAKE_FILE="$TEST_TMPDIR/fake-gitfile"
mkdir -p "$FAKE_FILE"
: >"$FAKE_FILE/.git"
OUT=$(CLAUDE_PROJECT_DIR="$FAKE_FILE" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "empty .git file: outside write scanned → exit 2" 2 "$RC"
FAKE_DIR="$TEST_TMPDIR/fake-gitdir"
mkdir -p "$FAKE_DIR/.git"
OUT=$(CLAUDE_PROJECT_DIR="$FAKE_DIR" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
RC=$?
assert_exit "empty .git directory (no HEAD): outside write scanned → exit 2" 2 "$RC"
WT_MAIN="$TEST_TMPDIR/wt-main"
WT_LINK="$TEST_TMPDIR/wt-link"
mkdir -p "$WT_MAIN"
git -C "$WT_MAIN" init -q
git -C "$WT_MAIN" -c user.email=t@t.test -c user.name=t commit -q --allow-empty -m seed
git -C "$WT_MAIN" worktree add -q "$WT_LINK" >/dev/null 2>&1
if [[ -f "$WT_LINK/.git" ]]; then
  OUT=$(CLAUDE_PROJECT_DIR="$WT_LINK" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
  RC=$?
  assert_exit "linked worktree root (.git gitdir: file): outside write → exit 0" 0 "$RC"
else
  bad "linked worktree root: git worktree add produced no .git file"
fi

if [[ "$OSTYPE" == msys* || "$OSTYPE" == cygwin* ]] && command -v cygpath >/dev/null 2>&1; then
  HOME_REPO_M=$(git -C "$HOME_REPO" rev-parse --show-toplevel)
  HOME_REPO_U="/${HOME_REPO_M:0:1}${HOME_REPO_M:2}"
  OUT=$(env HOME="$SCOPE_REPO" CLAUDE_PROJECT_DIR="$HOME_REPO_M" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
  RC=$?
  assert_exit "msys: the C:/ root alone is honored when HOME is elsewhere → exit 0" 0 "$RC"
  OUT=$(env HOME="${HOME_REPO_U,,}" CLAUDE_PROJECT_DIR="$HOME_REPO_M" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
  RC=$?
  assert_exit "msys: C:/ root vs lower-cased /c/ HOME is home → exit 2" 2 "$RC"
  OUT=$(env HOME="${HOME_REPO_U^^}/" CLAUDE_PROJECT_DIR="$HOME_REPO_M/" bash "$HOOK" <<<"$(write_json "$OUTSIDE_FILE" "config = '$AWS_TOKEN'")" 2>&1)
  RC=$?
  assert_exit "msys: upper-cased /C/ HOME and trailing slashes still match → exit 2" 2 "$RC"
fi

report
