#!/usr/bin/env bash
# test-scope: plugins/harness-ops/skills/observability/scripts/*.jq
set -uo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/harness-ops/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"
fail() {
  CASE_NUM=$((CASE_NUM + 1))
  printf 'FAIL: [%d] %s — expected %q got %q\n' "$CASE_NUM" "$1" "$2" "$3" >&2
  FAILED=$((FAILED + 1))
}

redact() { printf '%s\n' "$1" | bash "$SCRIPT_DIR/redact.sh" | tr -d '\r'; }
same() { assert_eq "$1 stays readable" "$2" "$(redact "$2")"; }

same "a long repository path" "plugins/harness-ops/skills/observability/context/operator-setup-emission-privacy.md"
same "a path holding digits" "docs/upstream/haiku-5-5-launch/observability-notes-2026.md"
same "a short commit SHA" "commit 82051314615"
same "a report table row" "| claude-opus-5-6 | high | 1200 | 400 | \$1.25 |"
same "a long lowercase branch name with a slash" "refactor/shorten-the-setup-text-of-every-skill"
token="$(printf 'a1%.0s' {1..20})"
slashed="$(printf 'Ab3/%.0s' {1..10})"
assert_eq "a 40-character key holding slashes is redacted" "key [redacted-token] end" "$(redact "key $slashed end")"
assert_eq "a key with a short and a long segment is redacted whole" "key [redacted-token] end" "$(redact "key Zq${slashed:0:24}xW/$token end")"
assert_eq "a mixed-case path with a digit reads like a key and is redacted" "bash [redacted-token].sh" "$(redact "bash /Srv/Agent2/Projects/webapp/scripts/lint-hook.sh")"
assert_eq "a full session id is redacted" "[redacted-token]" "$(redact 0a1b2c3d-1111-4222-8333-444455556666)"
assert_eq "a run of 32 characters with a digit is redacted, a branch name included" "[redacted-token]" "$(redact worktree-fix-1234-shorten-the-setup-text)"
assert_eq "a 40-character hex token is redacted" "key [redacted-token] end" "$(redact "key $token end")"
assert_eq "a credential assignment is redacted" "GITHUB_TOKEN=[redacted]" "$(redact "GITHUB_TOKEN=short")"
assert_eq "URL userinfo is redacted" "https://[redacted]@example.test/x" "$(redact "https://user:pw@example.test/x")"
label() { jq -rn --arg c "$1" "$(<"$SCRIPT_DIR/redact.jq") \$c | hook_label" | tr -d '\r'; }
dir=/Srv/Agent2/Projects/webapp/scripts
assert_eq "a label keeps a script name before a semicolon" "bash .../a.sh; bash .../b.sh;" "$(label "bash $dir/a.sh; bash $dir/b.sh;")"
assert_eq "a label keeps a script name before & and |" "bash .../a.sh&& bash .../b.sh|cat" "$(label "bash $dir/a.sh&& bash $dir/b.sh|cat")"
assert_eq "a label keeps a script name before a closing parenthesis" "(bash .../a.sh)" "$(label "(bash $dir/a.sh)")"
assert_eq "a label keeps a hyphenated name without an extension" "env A=1 .../lint-hook" "$(label "env A=1 $dir/lint-hook")"
assert_eq "a label keeps a one-word name after an interpreter" "A=1 bash \".../lint\"" "$(label "A=1 bash \"$dir/lint\"")"
assert_eq "a label keeps a one-word name at the start of a command" ".../lint; .../test" "$(label "$dir/lint; $dir/test")"
assert_eq "a label keeps a script name under a relative folder" "bash .../a.sh" "$(label "bash Tools/${dir#/}/a.sh")"
assert_eq "a label leaves a readable path whole" "bash /srv/webapp/scripts/a.sh --key [redacted-token]" "$(label "bash /srv/webapp/scripts/a.sh --key $slashed")"
assert_eq "a label hides a key that starts with a slash, its last segment too" "bash x.sh --key [redacted-token]" "$(label "bash x.sh --key /${slashed}tail")"
assert_eq "a label hides a path given to a credential name" "bash x.sh API_KEY=[redacted]" "$(label "bash x.sh API_KEY=\"$dir/lint-hook\"")"
assert_eq "a label hides a long name" "bash .../[redacted-token].sh" "$(label "bash $dir/$token.sh")"
assert_eq "a label hides a slashed key given to a script after an interpreter" "bash x.sh [redacted-token]" "$(label "bash x.sh ${slashed}tail")"
assert_eq "a label hides a slashed key given to a script run by path" "/path/x.sh [redacted-token]" "$(label "/path/x.sh ${slashed}tail")"
assert_eq "a label keeps a script name after an interpreter given by path" "/usr/bin/bash .../lint" "$(label "/usr/bin/bash $dir/lint")"
assert_eq "a label hides URL userinfo before a long host" "curl https://[redacted]@[redacted-token].example.io" "$(label "curl https://user:pw@${token:0:32}.example.io")"
assert_eq "a label hides URL userinfo before a long path" "curl https://[redacted]@example.[redacted-token].sh" "$(label "curl https://user:pw@example.test$dir/a.sh")"
assert_eq "a label hides URL userinfo that holds a semicolon" "curl https://[redacted]@example.[redacted-token].sh" "$(label "curl https://user:p;w@example.test$dir/a.sh")"
assert_eq "a label hides a URL password that holds slashes" "curl https://user:[redacted-token]@host.com" "$(label "curl https://user:${slashed}tail@host.com")"
assert_eq "a label hides a slashed URL password after a semicolon" "curl https://user:p;[redacted-token]@host.com" "$(label "curl https://user:p;${slashed}tail@host.com")"
assert_eq "every line is processed" 2 "$(redact "$(printf 'x_KEY=a\ny_KEY=b')" | grep -c redacted)"

planted="$(mktemp -d)" || exit 2
trap 'rm -rf "$planted"' EXIT
echo 'def redact: .;' >"$planted/redact.jq"
assert_eq "a redact.jq in the working directory does not replace the rule" "GITHUB_TOKEN=[redacted]" "$(cd "$planted" && redact "GITHUB_TOKEN=short")"

if ((FAILED)); then exit 1; fi
echo "All $CASE_NUM checks passed."
