#!/usr/bin/env bash
# shellcheck disable=SC2016  # fixture bodies and hooks.json commands are literal shell text carrying ${CLAUDE_PLUGIN_OPTION_*}/${CLAUDE_PLUGIN_ROOT}; expansion is never wanted
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SELF_DIR/check-killswitch-hoist.sh"
HOOK_OUTPUT="$SELF_DIR/../lib/hook-output.sh"

# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/fixture-tree.sh
. "$SELF_DIR/lib/fixture-tree.sh"

f=""

fixture_tree::build f --sut "$SCRIPT" --plugins
mkdir -p "$f/lib"

new_fixture() {
  rm -rf "${f:?}/plugins" "$f/a-root.sh"
  mkdir -p "$f/plugins"
  cp "$HOOK_OUTPUT" "$f/lib/hook-output.sh"
}

guard() {
  local fixture="$1" plugin="$2" name="$3" body="$4"
  mkdir -p "$fixture/plugins/$plugin/hooks"
  printf '%s\n' "$body" >"$fixture/plugins/$plugin/hooks/$name"
}

hooks_json() {
  local fixture="$1" plugin="$2" command="$3" event="${4:-PreToolUse}"
  mkdir -p "$fixture/plugins/$plugin/hooks"
  jq -n --arg c "$command" --arg e "$event" \
    '{hooks:{($e):[{matcher:"Bash",hooks:[{type:"command",command:$c}]}]}}' \
    >"$fixture/plugins/$plugin/hooks/hooks.json"
}

run_check() (
  cd "$1" && bash scripts/check-killswitch-hoist.sh 2>&1
)

expect() {
  local want="$1" label="$2" got=clean out rc needle
  shift 2
  out="$(run_check "$f")"
  rc=$?
  ((rc == 0)) || got=violation
  if [[ "$got" != "$want" ]]; then
    fail "$label (rc=$rc): $out"
    return
  fi
  for needle in "$@"; do
    if [[ "$out" != *"$needle"* ]]; then
      fail "$label: '$needle' not in output (rc=$rc): $out"
      return
    fi
  done
  ok "$label"
}

demo_guard() {
  guard "$f" demo "demo-guard.sh" "$1"
  hooks_json "$f" demo '"${CLAUDE_PLUGIN_ROOT}"/hooks/demo-guard.sh'
}

HOISTED='#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_DEMO_GUARD_ENABLED:-true}" == "true" ]] || exit 0

# shellcheck source=hook-utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/hook-utils.sh"

exit 0'

REVERSED='#!/usr/bin/env bash
set -uo pipefail

# shellcheck source=hook-utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/hook-utils.sh"

[[ "${CLAUDE_PLUGIN_OPTION_DEMO_GUARD_ENABLED:-true}" == "true" ]] || exit 0

exit 0'

LEGACY_CALL='#!/usr/bin/env bash
set -uo pipefail

# shellcheck source=hook-utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/hook-utils.sh"

hook::check_enabled "DEMO_GUARD"

exit 0'

NO_SWITCH='#!/usr/bin/env bash
set -uo pipefail

# shellcheck source=hook-utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/hook-utils.sh"

exit 0'

new_fixture
demo_guard "$HOISTED"
expect clean "a hoisted guard passes"

new_fixture
demo_guard "$REVERSED"
expect violation "a guard that reverses the order FAILS" "BELOW the source"

new_fixture
demo_guard "$LEGACY_CALL"
expect violation "a guard still calling hook::check_enabled FAILS" "hook::check_enabled"

new_fixture
demo_guard "$NO_SWITCH"
expect violation "a guard with no kill switch at all FAILS" "no inlined kill switch"

new_fixture
demo_guard "${HOISTED/:-true\}\" == \"true\"/:-false\}\" == \"true\"}"
expect clean "an opt-in guard (unset default false) passes"

STRICT_LOUD='#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_DEMO_GUARD_ENABLED:-true}" == "false" ]] && exit 0

# shellcheck source=hook-utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/hook-utils.sh"

exit 0'
new_fixture
demo_guard "$STRICT_LOUD"
expect clean "a strict-and-loud guard hoisting only its disabled arm passes"

NO_SOURCE='#!/usr/bin/env bash
set -uo pipefail

[[ "${CLAUDE_PLUGIN_OPTION_DEMO_GUARD_ENABLED:-true}" == "true" ]] || exit 0

exit 0'
new_fixture
demo_guard "$NO_SOURCE"
expect clean "a guard that sources nothing passes on its switch alone"

new_fixture
guard "$f" demo "run-guards.sh" '#!/usr/bin/env bash
exit 0'
guard "$f" demo "alpha.sh" "$HOISTED"
guard "$f" demo "beta.sh" "$REVERSED"
hooks_json "$f" demo '"${CLAUDE_PLUGIN_ROOT}"/hooks/run-guards.sh alpha.sh beta.sh'
out="$(run_check "$f")"
rc=$?
if ((rc != 0)) && [[ "$out" == *"beta.sh"* && "$out" != *"run-guards.sh — no inlined"* ]]; then
  ok "run-guards.sh arguments are scanned and the launcher itself is not"
else
  fail "run-guards.sh arguments are scanned and the launcher itself is not (rc=$rc): $out"
fi

new_fixture
guard "$f" demo "run-guards.sh" '#!/usr/bin/env bash
exit 0'
guard "$f" demo "alpha.sh" "$HOISTED"
hooks_json "$f" demo '"${CLAUDE_PLUGIN_ROOT}"/hooks/run-guards.sh --lib lib/powershell/ps-command.sh alpha.sh'
expect clean "a --lib value is not treated as a guard"

new_fixture
guard "$f" demo "run-guards.sh" '#!/usr/bin/env bash
exit 0'
guard "$f" demo "alpha.sh" "$HOISTED"
hooks_json "$f" demo 'node exec-bash.mjs --bps-seed "${CLAUDE_PLUGIN_ROOT}"/hooks/hook-utils.sh "${CLAUDE_PLUGIN_ROOT}"/hooks/run-guards.sh alpha.sh'
expect clean "a --bps-seed value is not treated as a guard"

new_fixture
guard "$f" demo "alpha.sh" "$HOISTED"
hooks_json "$f" demo '"${CLAUDE_PLUGIN_ROOT}"/hooks/alpha.sh'
mkdir -p "$f/plugins/pynode/hooks"
jq -n '{hooks:{PreToolUse:[{matcher:"Bash",hooks:[{type:"command",command:"node"}]}]}}' \
  >"$f/plugins/pynode/hooks/hooks.json"
expect clean "a non-shell PreToolUse handler is reported as NOT SCANNED" "NOT SCANNED" "pynode"

new_fixture
guard "$f" demo "alpha.sh" "$HOISTED"
guard "$f" demo "post.sh" "$REVERSED"
jq -n '{hooks:{
  PreToolUse:[{matcher:"Bash",hooks:[{type:"command",command:"\"${CLAUDE_PLUGIN_ROOT}\"/hooks/alpha.sh"}]}],
  PostToolUse:[{matcher:"Write",hooks:[{type:"command",command:"\"${CLAUDE_PLUGIN_ROOT}\"/hooks/post.sh"}]}]
}}' >"$f/plugins/demo/hooks/hooks.json"
expect violation "a reversed PostToolUse hook FAILS" "post.sh" "BELOW the source"

new_fixture
guard "$f" demo "post.sh" "$HOISTED"
hooks_json "$f" demo '"${CLAUDE_PLUGIN_ROOT}"/hooks/post.sh' PostToolUse
expect clean "a hoisted PostToolUse hook passes and is counted" "1 PreToolUse and PostToolUse hook script(s)"

new_fixture
guard "$f" demo "run-guards.sh" "$NO_SWITCH"
guard "$f" demo "verify-a.sh" "$HOISTED"
guard "$f" demo "verify-b.sh" "$REVERSED"
hooks_json "$f" demo '"${CLAUDE_PLUGIN_ROOT}"/hooks/run-guards.sh verify-a.sh verify-b.sh' PostToolUse
out="$(run_check "$f")"
rc=$?
if ((rc != 0)) && [[ "$out" == *"verify-b.sh"* && "$out" != *"run-guards.sh — "* ]]; then
  ok "a PostToolUse launcher's arguments are scanned, the launcher is not"
else
  fail "a PostToolUse launcher's arguments are scanned, the launcher is not (rc=$rc): $out"
fi

new_fixture
guard "$f" demo "demo-guard.sh" "$REVERSED"
mkdir -p "$f/plugins/demo/.claude-plugin" "$f/plugins/demo/config"
printf '%s\n' '{"name":"demo","hooks":"./config/extra.json"}' >"$f/plugins/demo/.claude-plugin/plugin.json"
jq -n --arg c '"${CLAUDE_PLUGIN_ROOT}"/hooks/demo-guard.sh' \
  '{hooks:{PreToolUse:[{matcher:"Bash",hooks:[{type:"command",command:$c}]}]}}' >"$f/plugins/demo/config/extra.json"
out="$(run_check "$f")"
rc=$?
if ((rc != 0)) && [[ "$out" == *"plugins/demo/hooks/demo-guard.sh — kill switch at line"*"BELOW the source"* ]]; then
  ok "a guard registered in a manifest-pointed config outside hooks/ is checked"
else
  fail "a guard registered in a manifest-pointed config should be checked (rc=$rc): $out"
fi

new_fixture
guard "$f" demo "demo-guard.sh" "$REVERSED"
mkdir -p "$f/plugins/demo/.claude-plugin"
jq -n --arg c '"${CLAUDE_PLUGIN_ROOT}"/hooks/demo-guard.sh' \
  '{name:"demo",hooks:["./config/none.json",{PreToolUse:[{matcher:"Bash",hooks:[{type:"command",command:$c}]}]}]}' \
  >"$f/plugins/demo/.claude-plugin/plugin.json"
expect violation "a guard registered in an inline manifest map is checked" "plugins/demo/hooks/demo-guard.sh — kill switch at line"

stop_hook() {
  guard "$1" demo "stop.sh" "$3"
  jq -n --arg e "$2" --argjson a "${4:-false}" \
    '{hooks:{($e):[{hooks:[{type:"command",command:"bash stop.sh",async:$a}]}]}}' \
    >"$1/plugins/demo/hooks/hooks.json"
}

SOURCE_THEN_EXIT='#!/usr/bin/env bash
# shellcheck source=hook-utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/hook-utils.sh"
[[ -n "${DEMO_ARMED:-}" ]] || exit 0
echo work
exit 0'

EXIT_THEN_SOURCE='#!/usr/bin/env bash
[[ -n "${DEMO_ARMED:-}" ]] || exit 0
# shellcheck source=hook-utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/hook-utils.sh"
echo work
exit 0'

new_fixture
stop_hook "$f" Stop "$SOURCE_THEN_EXIT"
expect violation "a Stop hook that sources before its first early exit FAILS" "stop.sh — first early exit at line 4 is BELOW the source at line 3"

new_fixture
stop_hook "$f" Stop "$EXIT_THEN_SOURCE"
expect clean "a Stop hook that exits before sourcing passes and is counted" "1 blocking hook script(s)"

new_fixture
stop_hook "$f" Stop "$SOURCE_THEN_EXIT" true
guard "$f" other "alpha.sh" "$HOISTED"
hooks_json "$f" other '"${CLAUDE_PLUGIN_ROOT}"/hooks/alpha.sh'
expect clean "an async Stop hook is exempt"

new_fixture
stop_hook "$f" UserPromptSubmit "$SOURCE_THEN_EXIT" true
expect violation "async on a sync-only event (UserPromptSubmit) is not an exemption" "BELOW the source"

new_fixture
stop_hook "$f" SessionStart "$SOURCE_THEN_EXIT"
expect violation "a SessionStart hook is in scope" "BELOW the source"

new_fixture
stop_hook "$f" Notification '#!/usr/bin/env bash
# shellcheck source=hook-utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/hook-utils.sh"
hook::check_enabled "DEMO"
exit 0'
expect violation "a Notification hook calling hook::check_enabled after its source FAILS" "calls hook::check_enabled below the source"

new_fixture
guard "$f" demo "alpha.sh" "$HOISTED"
hooks_json "$f" demo '"${CLAUDE_PLUGIN_ROOT}"/hooks/alpha.sh'
guard "$f" broken "stop.sh" "$SOURCE_THEN_EXIT"
printf '%s\n' '{"hooks":{"Stop":[{"hooks":["bogus",{"type":"command","command":"bash stop.sh"}]}]}}' \
  >"$f/plugins/broken/hooks/hooks.json"
expect violation "a hooks.json jq cannot fully read fails closed" "broken/hooks/hooks.json — not readable"

new_fixture
guard "$f" demo "alpha.sh" "$HOISTED"
hooks_json "$f" demo '"${CLAUDE_PLUGIN_ROOT}"/hooks/alpha.sh'
mkdir -p "$f/plugins/moddy/hooks"
printf '%s\n' '{"description":"A mod.","modules":["./register.tsx"]}' >"$f/plugins/moddy/hooks/hooks.json"
expect clean "a modules-only hooks.json passes"

new_fixture
stop_hook "$f" Stop '#!/usr/bin/env bash
# shellcheck source=hook-utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/hook-utils.sh"
# hoist-ok: the arm test is a library function with no inline form
hook::demo_armed || exit 0
exit 0'
expect clean "a hoist-ok marker above the first early exit excuses the order"

new_fixture
stop_hook "$f" Stop '#!/usr/bin/env bash
# shellcheck source=hook-utils.sh
source "$(dirname "${BASH_SOURCE[0]}")/hook-utils.sh"
hook::check_enabled "DEMO" # hoist-ok: not honored here
exit 0'
expect violation "hoist-ok does not excuse a kill switch left below the source" "calls hook::check_enabled below the source"

new_fixture
guard "$f" demo "stop.sh" "$EXIT_THEN_SOURCE"
jq -n '{hooks:{Stop:[{hooks:[{type:"command",command:"bash stop.sh a*"}]}]}}' \
  >"$f/plugins/demo/hooks/hooks.json"
: >"$f/a-root.sh"
expect clean "a glob token in a Stop command is not expanded (rule 2 walk)"

new_fixture
guard "$f" demo "alpha.sh" "$HOISTED"
hooks_json "$f" demo '"${CLAUDE_PLUGIN_ROOT}"/hooks/alpha.sh a*'
: >"$f/a-root.sh"
expect clean "a glob token in a PreToolUse command is not expanded (rule 1 walk)"

new_fixture
stop_hook "$f" Stop "$NO_SWITCH"
expect clean "a Stop hook whose only exit is its last line passes"

new_fixture
mkdir -p "$f/plugins/empty/hooks"
jq -n '{hooks:{}}' >"$f/plugins/empty/hooks/hooks.json"
expect violation "finding no PreToolUse shell guard fails closed" "refusing to report clean"

new_fixture
guard "$f" demo "alpha.sh" "$HOISTED"
hooks_json "$f" demo '"${CLAUDE_PLUGIN_ROOT}"/hooks/ghost.sh'
expect violation "a registered but missing guard is a violation" "missing from the tree"

new_fixture
demo_guard "$HOISTED"
sed 's/CLAUDE_PLUGIN_OPTION_${1}_ENABLED/CLAUDE_PLUGIN_OPTION_${1}_ACTIVE/' "$f/lib/hook-output.sh" >"$f/lib/hook-output.sh.mutated" &&
  mv "$f/lib/hook-output.sh.mutated" "$f/lib/hook-output.sh"
expect violation "a changed hook::is_enabled trips the semantic pin" "no longer reads"

test_harness::report
