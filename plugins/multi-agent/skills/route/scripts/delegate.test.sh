#!/usr/bin/env bash
# test-scope: plugins/multi-agent/skills/route/scripts/delegate
# test-scope: plugins/multi-agent/scripts/resolve-roles.sh plugins/multi-agent/scripts/yaml-subset.awk
# test-scope: plugins/multi-agent/reference/defaults.yaml plugins/multi-agent/lib/config-root.sh
# test-scope: plugins/multi-agent/lib/resolve-convention-home.sh
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
T="$(mktemp -d)" || exit 2
trap 'rm -rf "$T"' EXIT

# shellcheck source=plugins/multi-agent/lib/test-helpers.sh
source "${HERE%/*/*/*}/lib/test-helpers.sh"

mkdir -p "$T/bin"
cat >"$T/bin/external-agents" <<'EOF'
#!/usr/bin/env bash
for a in "$@"; do printf '[%s]' "$a"; done
printf '\n'
while [[ $# -gt 0 ]]; do
  [[ "$1" == --prompt-file ]] && printf 'prompt=%s\n' "$(cat "$2")"
  shift
done
EOF
chmod +x "$T/bin/external-agents"
mkdir -p "$T/home" "$T/repo"
printf 'schema: 1\nvendors:\n  auto_delegation: %s\n' true >"$T/home/on.yaml"
printf 'schema: 1\nvendors:\n  auto_delegation: %s\n' false >"$T/home/off.yaml"
git -C "$T/repo" init -q
cp "$T/home/on.yaml" "$T/repo/on.yaml"

run_as() {
  local f="$1"
  shift
  (cd "$T" && PATH="$T/bin:$PATH" "$HERE/delegate" --user-file "$f" "$@")
}
run() { run_as "$T/home/on.yaml" "$@"; }
fixed_flags() { head -1 <<<"$1" | sed 's/\[[^]]*prompt\.md\]//'; }

out="$(printf 'draw a cat' | run codex 2>&1)"
assert_eq "codex runs with the fixed flags" "[run][codex][--use][task][--mode][write][--prompt-file]" "$(fixed_flags "$out")"
assert_eq "the prompt file holds stdin" "prompt=draw a cat" "$(sed -n 2p <<<"$out")"

out="$(printf 'x' | run antigravity --model gpt-5.5 --effort high 2>&1)"
assert_eq "model and effort pass through after the fixed flags" "[--model][gpt-5.5][--effort][high]" "$(head -1 <<<"$out" | sed 's/.*prompt\.md\]//')"

out="$(printf 'review this' | run codex --use investigate 2>&1)"
assert_eq "investigate runs read-only" "[run][codex][--use][investigate][--mode][read-only][--prompt-file]" "$(fixed_flags "$out")"
out="$(printf 'x' | run antigravity --use task --effort high 2>&1)"
assert_eq "an explicit --use task keeps write mode" "[run][antigravity][--use][task][--mode][write][--prompt-file][--effort][high]" "$(fixed_flags "$out")"

for bad in "--add-dir /" "--unsandboxed auto" "--resume" "--last" "--prompt-file /etc/hosts" "--mode read" "--mode write" "--use review" "--use" "--use investigate --use task" "--image /tmp/ref.png" "--image=/tmp/ref.png" "-i /tmp/ref.png"; do
  read -ra flags <<<"$bad"
  printf 'x' | run codex "${flags[@]}" >/dev/null 2>&1
  assert_eq "rejects $bad" 2 "$?"
done
printf 'x' | run claude >/dev/null 2>&1
assert_eq "rejects an unknown product" 2 "$?"
printf 'x' | run codex --model 'a b' >/dev/null 2>&1
assert_eq "rejects a model id with a space" 2 "$?"
run codex </dev/null >/dev/null 2>&1
assert_eq "rejects an empty prompt" 2 "$?"

printf 'x' | run_as "$T/home/off.yaml" codex >/dev/null 2>&1
assert_eq "refuses when the user layer has auto-delegation off" 2 "$?"
printf 'x' | run_as "$T/home/missing.yaml" codex >/dev/null 2>&1
assert_eq "refuses when the user layer file is missing" 2 "$?"
printf 'x' | run_as "$T/repo/on.yaml" codex >/dev/null 2>&1
assert_eq "refuses a user file inside a git work tree" 2 "$?"
# shellcheck disable=SC2088 # false-positive: the unexpanded ~/ is the input under test
out="$(printf 'x' | (cd "$T" && HOME="$T/home" PATH="$T/bin:$PATH" "$HERE/delegate" --user-file '~/on.yaml' codex) 2>&1)"
assert_eq "expands a leading ~/ in --user-file to HOME" "[run][codex][--use][task][--mode][write][--prompt-file]" "$(fixed_flags "$out")"
printf 'x' | (cd "$T" && PATH="$T/bin:$PATH" "$HERE/delegate" codex) >/dev/null 2>&1
assert_eq "refuses without --user-file" 2 "$?"

((FAILED == 0))
