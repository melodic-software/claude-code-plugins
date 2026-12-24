#!/usr/bin/env bash
# test-scope: plugins/source-control/hooks/hooks.json

set -uo pipefail

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
HOOK="$HOOK_DIR/pr-linkage-mcp-gate.sh"

# shellcheck source=../scripts/test-helpers.sh
source "$HOOK_DIR/../scripts/test-helpers.sh"

command -v jq >/dev/null 2>&1 || skip_suite "jq not available"

WORK="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK"' EXIT

CHECK_CONTRACT_STEP='check-contract@5e18f3d6cebd6fa5e66b0941ee0f7ed6ba288d6c # v0.58.0'
new_repo() {
  local dir="$WORK/$1" step="$2" origin="$3" workflow="${4:-ci.yml}"
  git init -q "$dir"
  [[ -z "$origin" ]] || git -C "$dir" remote add origin "$origin"
  [[ -n "$step" ]] || return 0
  mkdir -p "$dir/.github/workflows"
  printf 'jobs:\n  ci-status:\n    steps:\n      - uses: melodic-software/ci-workflows/.github/actions/pr-require-checks/%s\n' \
    "$step" >"$dir/.github/workflows/$workflow"
}
ORIGIN=https://github.com/acme-corp/widgets.git
GATED="$WORK/gated"
NOGATE="$WORK/nogate"
NOORIGIN="$WORK/noorigin"
COMPOSITE="$WORK/composite"
new_repo gated "$CHECK_CONTRACT_STEP" "$ORIGIN"
new_repo nogate "" ""
new_repo noorigin "$CHECK_CONTRACT_STEP" ""
new_repo composite 'report-ci-status@9c5bedfbfdbdfe733b9ce4cd7ca80c1574bd4cb8 # v0.76.3' "$ORIGIN" pr-require-checks.yml
FIXTURE_RE='\.github/actions/pr-require-checks/(check-contract|report-ci-status)([@[:space:]]|$)'
export CLAUDE_PLUGIN_OPTION_LINKAGE_GATE_USES_PATTERN="$FIXTURE_RE"

run() {
  local expected="$1" name="$2" payload="$3" rc=0
  bash "$HOOK" <<<"$payload" >/dev/null 2>&1 || rc=$?
  assert_exit "$name" "$expected" "$rc"
}

payload() {
  local dir="$1" tool="$2" owner="$3" repo="$4"
  if (($# >= 5)); then
    jq -cn --arg d "$dir" --arg t "$tool" --arg o "$owner" --arg r "$repo" --arg b "$5" \
      '{session_id:"test", cwd:$d, tool_name:$t, tool_input:{owner:$o, repo:$r, title:"t", body:$b}}'
  else
    jq -cn --arg d "$dir" --arg t "$tool" --arg o "$owner" --arg r "$repo" \
      '{session_id:"test", cwd:$d, tool_name:$t, tool_input:{owner:$o, repo:$r, title:"t"}}'
  fi
}

CREATE=mcp__github__create_pull_request
UPDATE=mcp__github__update_pull_request
OWNER=acme-corp
REPO=widgets

SECTIONS=$'\n\n## Summary\n\nx\n\n## Fix\n\nx\n\n## Verification\n\nx\n\n## Related\n\n- N/A'
GOOD=$'Closes #12'"$SECTIONS"
NO_RELATED=$'Closes #12\n\n## Summary\n\nx\n\n## Fix\n\nx\n\n## Verification\n\nx'
EMPTY_RELATED=$'Closes #12\n\n## Summary\n\nx\n\n## Fix\n\nx\n\n## Verification\n\nx\n\n## Related\n'
NO_KEYWORD=$'## Summary\n\nx\n\n## Fix\n\nx\n\n## Verification\n\nx\n\n## Related\n\n- N/A'
OPTOUT=$'No linked issue'"$SECTIONS"
OPTOUT_ALIAS=$'No related issue: tracked in the profile file itself.'"$SECTIONS"
PAST_TENSE=$'Fixed #31'"$SECTIONS"
CROSS_REPO=$'Resolves other/repo#9'"$SECTIONS"
ISSUE_3205=$'No linked issue\n\n## Summary\n\nwhat\n\n## Verification\n\nevidence\n\n## Related\n\n- N/A'
BAD=$'Refs: #12\n\nThis does not close #12.'"$SECTIONS"

run 0 "valid body passes" "$(payload "$GATED" $CREATE $OWNER $REPO "$GOOD")"
run 2 "negated closer blocks beside a Refs: marker" "$(payload "$GATED" $CREATE $OWNER $REPO "$BAD")"
run 2 "negated closer blocks beside a real closing keyword" "$(payload "$GATED" $CREATE $OWNER $REPO $'Closes #4\n\nThis is not meant to resolve #12 here.'"$SECTIONS")"
run 0 "missing Related passes" "$(payload "$GATED" $CREATE $OWNER $REPO "$NO_RELATED")"
run 0 "empty Related passes" "$(payload "$GATED" $CREATE $OWNER $REPO "$EMPTY_RELATED")"
run 0 "missing closing line passes" "$(payload "$GATED" $CREATE $OWNER $REPO "$NO_KEYWORD")"
run 0 "#3205 body (no ## Fix) passes" "$(payload "$GATED" $CREATE $OWNER $REPO "$ISSUE_3205")"
run 0 "an empty body passes" "$(payload "$GATED" $CREATE $OWNER $REPO "")"
NESTED_TICKS=$'Refs: #5\n\nSee the format: `` does not close #5 `x` `` for reference.'"$SECTIONS"
ESCAPED_TICK=$'Refs: #5\n\nUse `` ` `` because `does not close #5` is shown.'"$SECTIONS"
COMMENTED=$'Refs: #12\n\n<!-- This does not close #12. -->'"$SECTIONS"
run 0 "a negated closer inside nested backticks is masked" "$(payload "$GATED" $CREATE $OWNER $REPO "$NESTED_TICKS")"
run 0 "a negated closer after an escaped-backtick idiom is masked" "$(payload "$GATED" $CREATE $OWNER $REPO "$ESCAPED_TICK")"
run 0 "a negated closer inside an HTML comment is stripped" "$(payload "$GATED" $CREATE $OWNER $REPO "$COMMENTED")"
run 0 "No linked issue opt-out passes" "$(payload "$GATED" $CREATE $OWNER $REPO "$OPTOUT")"
run 0 "No related issue alias passes" "$(payload "$GATED" $CREATE $OWNER $REPO "$OPTOUT_ALIAS")"
run 0 "past-tense keyword (Fixed #N) passes" "$(payload "$GATED" $CREATE $OWNER $REPO "$PAST_TENSE")"
run 0 "a negated 'close #' with no number is no closer and passes" "$(payload "$GATED" $CREATE $OWNER $REPO $'This does not close #.'"$SECTIONS")"
run 0 "owner/repo#N keyword form passes" "$(payload "$GATED" $CREATE $OWNER $REPO "$CROSS_REPO")"
run 0 "Refs: #N non-closing marker passes" "$(payload "$GATED" $CREATE $OWNER $REPO $'Refs: #12'"$SECTIONS")"
run 0 "create with no body field passes (empty body)" "$(payload "$GATED" $CREATE $OWNER $REPO)"
run 0 "update with no body field passes" "$(payload "$GATED" $UPDATE $OWNER $REPO)"
run 2 "update with bad body blocks" "$(payload "$GATED" $UPDATE $OWNER $REPO "$BAD")"
run 2 "the report-ci-status composite enforces too" "$(payload "$COMPOSITE" $CREATE $OWNER $REPO "$BAD")"
run 0 "different target repo is out of scope" "$(payload "$GATED" $CREATE other-org other-repo "$BAD")"
run 0 "gated repo with no origin remote allows (undeterminable target)" "$(payload "$NOORIGIN" $CREATE $OWNER $REPO "$BAD")"
run 0 "repo without the gate file never blocks" "$(payload "$NOGATE" $CREATE $OWNER $REPO "$BAD")"
run 0 "unrelated tool passes" "$(payload "$GATED" mcp__github__get_me $OWNER $REPO "$BAD")"
run 0 "empty stdin allows" ""

CLAUDE_PLUGIN_OPTION_LINKAGE_GATE_USES_PATTERN="" run 0 "no linkage_gate_uses_pattern: the gate is off" "$(payload "$GATED" $CREATE $OWNER $REPO "$BAD")"
YAML_REPO="$WORK/yaml-repo"
new_repo yaml-repo "$CHECK_CONTRACT_STEP" "$ORIGIN"
mkdir -p "$YAML_REPO/docs/conventions"
printf "linkage_gate_uses_pattern: '%s'\n" "$FIXTURE_RE" >"$YAML_REPO/docs/conventions/source-control.yaml"
CLAUDE_PLUGIN_OPTION_LINKAGE_GATE_USES_PATTERN="" run 2 "the team YAML alone turns the gate on" "$(payload "$YAML_REPO" $CREATE $OWNER $REPO "$BAD")"
printf "linkage_gate_uses_pattern: 'no-such-step'\n" >"$YAML_REPO/docs/conventions/source-control.yaml"
run 0 "the team YAML wins over the userConfig value" "$(payload "$YAML_REPO" $CREATE $OWNER $REPO "$BAD")"

SCOPED_CREATE=mcp__plugin_github_github__create_pull_request
SCOPED_UPDATE=mcp__plugin_my-plugin_github__update_pull_request
run 2 "scoped create with a failing body blocks" "$(payload "$GATED" $SCOPED_CREATE $OWNER $REPO "$BAD")"
run 0 "scoped create with a passing body passes" "$(payload "$GATED" $SCOPED_CREATE $OWNER $REPO "$GOOD")"
run 0 "scoped create with no body field passes (empty body)" "$(payload "$GATED" $SCOPED_CREATE $OWNER $REPO)"
run 2 "scoped update with a failing body blocks" "$(payload "$GATED" $SCOPED_UPDATE $OWNER $REPO "$BAD")"
run 0 "scoped update with a passing body passes" "$(payload "$GATED" $SCOPED_UPDATE $OWNER $REPO "$GOOD")"
run 0 "scoped update with no body field passes" "$(payload "$GATED" $SCOPED_UPDATE $OWNER $REPO)"
run 0 "scoped different target repo is out of scope" "$(payload "$GATED" $SCOPED_CREATE other-org other-repo "$BAD")"
run 0 "unrelated scoped tool is ignored" "$(payload "$GATED" mcp__plugin_x_github__get_file_contents $OWNER $REPO "$BAD")"

MATCHER=$(jq -r '.hooks.PreToolUse[] | select(.hooks[] | (.command + " " + ((.args // []) | map(tostring) | join(" "))) | contains("pr-linkage-mcp-gate.sh")) | .matcher' "$HOOK_DIR/hooks.json")
matcher_case() {
  local expected="$1" verb="$2" name="$3" rc=0
  jq -en --arg m "$MATCHER" --arg n "$name" '$n | test($m)' >/dev/null || rc=$?
  assert_exit "hooks.json matcher $verb $name" "$expected" "$rc"
}
for name in $CREATE $UPDATE $SCOPED_CREATE $SCOPED_UPDATE; do
  matcher_case 0 admits "$name"
done
for name in mcp__github__merge_pull_request mcp__github__create_pull_request_review \
  mcp__plugin_x_github__get_file_contents mcp__plugin_x_gitlab__create_pull_request mcp__gitlab__create_pull_request; do
  matcher_case 1 rejects "$name"
done

payload_raw_body() {
  jq -cn --arg d "$1" --arg t "$2" --arg o "$3" --arg r "$4" --argjson b "$5" \
    '{session_id:"test", cwd:$d, tool_name:$t, tool_input:{owner:$o, repo:$r, title:"t", body:$b}}'
}
for raw in 5 true '{"a":1}' '["x"]'; do
  run 0 "non-string body $raw is judged as text and passes" "$(payload_raw_body "$GATED" $CREATE $OWNER $REPO "$raw")"
done
run 2 "owner with a trailing newline still names this repo" "$(payload "$GATED" $CREATE "$OWNER"$'\n' $REPO "$BAD")"
run 2 "repo with a trailing newline still names this repo" "$(payload "$GATED" $CREATE $OWNER "$REPO"$'\n' "$BAD")"
run 2 "tool name with a trailing newline still matches" "$(payload "$GATED" "$CREATE"$'\n' $OWNER $REPO "$BAD")"
run 2 "cwd with a trailing newline still finds the gate file" "$(payload "$GATED"$'\n' $CREATE $OWNER $REPO "$BAD")"
run 2 "owner with a carriage return is gated (accepted stricter case)" "$(payload "$GATED" $CREATE "$OWNER"$'\r' $REPO "$BAD")"
run 0 "tool_input that is not an object allows (undeterminable target)" \
  "$(jq -cn --arg d "$GATED" --arg t $CREATE '{session_id:"test", cwd:$d, tool_name:$t, tool_input:"x"}')"

mkdir -p "$GATED/.claude"
cat >"$GATED/.claude/settings.json" <<'JSON'
{"hooks":{"PreToolUse":[{"matcher":"^mcp__github__(create|update)_pull_request$","hooks":[{"type":"command","command":"\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/pr-linkage-mcp-gate.sh"}]}]}}
JSON
run 0 "consumer's own tracked gate defers the plugin copy" "$(payload "$GATED" $CREATE $OWNER $REPO "$BAD")"
cat >"$GATED/.claude/settings.json" <<'JSON'
{"hooks":{"PreToolUse":[{"matcher":"^mcp__github__(create|update)_pull_request$","hooks":[{"type":"command","command":"bash","args":[".claude/hooks/pr-linkage-mcp-gate.sh"]}]}]}}
JSON
run 0 "exec-form wiring (gate name only in args) also defers" "$(payload "$GATED" $CREATE $OWNER $REPO "$BAD")"
cat >"$GATED/.claude/settings.json" <<'JSON'
{"hooks":{"PreToolUse":[{"matcher":"Bash","hooks":[{"type":"command","command":"\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/other-gate.sh"}]}]}}
JSON
run 2 "unrelated settings hooks do not defer" "$(payload "$GATED" $CREATE $OWNER $REPO "$BAD")"

cat >"$GATED/.claude/settings.json" <<'JSON'
{"hooks":{"PreToolUse":[{"matcher":"^mcp__github__(create|update)_pull_request$","hooks":[{"type":"command","command":"\"$CLAUDE_PROJECT_DIR\"/.claude/hooks/pr-linkage-mcp-gate.sh"}]}]}}
JSON
SINK="$WORK/capture-sink.sh"
CAPTURE="$WORK/captured-envelope.json"
printf '#!/usr/bin/env bash\ncat > "%s"\n' "$CAPTURE" >"$SINK"
chmod +x "$SINK"
HOOK_TELEMETRY_SINK="$SINK" CLAUDE_PROJECT_DIR="$GATED" \
  bash "$HOOK" <<<"$(payload "$GATED" $CREATE $OWNER $REPO "$BAD")" >/dev/null 2>&1 || true
for _ in $(seq 1 150); do
  [[ -s "$CAPTURE" ]] && break
  sleep 0.02
done
if [[ -s "$CAPTURE" ]] &&
  jq -e '.status == "skipped" and .data.outcome == "deferred"' "$CAPTURE" >/dev/null 2>&1; then
  pass "deferral envelope carries status=skipped + data.outcome=deferred"
else
  fail "deferral envelope carries status=skipped + data.outcome=deferred" "skipped + deferred" "$(cat "$CAPTURE" 2>/dev/null)"
fi
rm -rf "$GATED/.claude"

CLAUDE_PLUGIN_OPTION_PR_LINKAGE_MCP_GATE_ENABLED=false \
  run 0 "kill switch disables the gate" "$(payload "$GATED" $CREATE $OWNER $REPO "$BAD")"

printf '\n%d case(s), %d failure(s)\n' "$CASE_NUM" "$FAILED"
[[ $FAILED -eq 0 ]]
