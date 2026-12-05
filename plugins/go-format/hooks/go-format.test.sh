#!/usr/bin/env bash
# test-scope: plugins/go-format/.claude-plugin/plugin.json plugins/go-format/hooks/hooks.json plugins/go-format/prerequisites.json
# test-scope: plugins/go-format/git-hooks/entries.json plugins/go-format/lib/git-hooks/install.mjs plugins/go-format/lib/prerequisites.mjs
# test-scope: plugins/go-format/git-hooks/adapters.sh plugins/go-format/lib/git-hooks/resolve-tool.sh

set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="${HOOK_DIR%/*}"
HOOKS_JSON="$HOOK_DIR/hooks.json"
REPO_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd)"

PASS=0
FAIL=0
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}
ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}
expect() {
  if [[ "$2" == "$3" ]]; then ok "$1"; else fail "$1: want [$2] got [$3]"; fi
}

if command -v jq >/dev/null 2>&1 && [[ -f "$HOOKS_JSON" ]]; then
  # shellcheck disable=SC2016 # the CLAUDE_PLUGIN_ROOT placeholders are literal manifest text
  EXPECTED_ROW='["${CLAUDE_PLUGIN_ROOT}/hooks/exec-bash.mjs","--run-if-unset-or-true","GO_FORMAT_ENABLED","${CLAUDE_PLUGIN_ROOT}/hooks/go-format.sh"]'
  expect "hooks.json: no PostToolBatch row" "0" "$(jq '[.hooks.PostToolBatch // [] | .[]] | length' "$HOOKS_JSON")"
  expect "hooks.json: one PostToolUse group on exactly Write and Edit" "1 Write|Edit" "$(jq -r '.hooks.PostToolUse | "\(length) \(.[0].matcher)"' "$HOOKS_JSON")"
  expect "hooks.json: one handler per tool, each gated by if" \
    "Edit(//**/*.go) Write(//**/*.go)" \
    "$(jq -r '[.hooks.PostToolUse[0].hooks[].if] | join(" ")' "$HOOKS_JSON")"
  expect "hooks.json: every handler runs node on the script behind the option gate only" \
    "node $EXPECTED_ROW" \
    "$(jq -r '[.hooks.PostToolUse[0].hooks[] | "\(.command) \(.args | tojson)"] | unique | join("\n")' "$HOOKS_JSON")"
  # shellcheck disable=SC2016
  EXPECTED_STOP='["${CLAUDE_PLUGIN_ROOT}/hooks/exec-bash.mjs","--run-if-unset-or-true","GO_FORMAT_ENABLED","--require-true","GO_FORMAT_END_OF_TURN","${CLAUDE_PLUGIN_ROOT}/hooks/go-format.sh","--end-of-turn"]'
  expect "hooks.json: the Stop row is gated on the end-of-turn option" "$EXPECTED_STOP" "$(jq -c '.hooks.Stop[0].hooks[0].args' "$HOOKS_JSON")"
  expect "hooks.json: the end-of-turn option is declared, default false" "boolean false" \
    "$(jq -r '.userConfig.go_format_end_of_turn | "\(.type) \(.default)"' "$PLUGIN_ROOT/.claude-plugin/plugin.json")"
  expect "hooks.json: no SessionStart row; harness-ops runs the probe" "false" "$(jq '.hooks | has("SessionStart")' "$HOOKS_JSON")"
else
  fail "hooks.json assertions need jq and $HOOKS_JSON"
fi

WORK="$(mktemp -d)"
UNRELATED="$(mktemp -d)"
trap 'rm -rf "$WORK" "$UNRELATED"' EXIT
expect "prerequisites.json: session_probe is gated on go_format_enabled" "GO_FORMAT_ENABLED" \
  "$(jq -r '.session_probe.run_if_unset_or_true' "$PLUGIN_ROOT/prerequisites.json" | tr -d '\r')"

if [[ -n "${GOIMPORTS_TEST_BIN:-}" && -x "${GOIMPORTS_TEST_BIN}" ]]; then
  REAL_GOIMPORTS="${GOIMPORTS_TEST_BIN}"
elif command -v goimports >/dev/null 2>&1; then
  REAL_GOIMPORTS="$(command -v goimports)"
else
  echo "SKIP: no goimports binary (set GOIMPORTS_TEST_BIN or put goimports on PATH) -- remaining go-format hook tests skipped"
  echo "PASS=$PASS FAIL=$FAIL"
  [[ $FAIL -eq 0 ]]
  exit
fi
GOIMPORTS_PATH="$(dirname "$REAL_GOIMPORTS"):$PATH"

mapfile -t ROW_ARGS < <(jq -r '.hooks.PostToolUse[0].hooks[0].args[]' "$HOOKS_JSON" | sed "s#\${CLAUDE_PLUGIN_ROOT}#$PLUGIN_ROOT#g")

new_go_repo() {
  local r="$1"
  mkdir -p "$r"
  git -C "$r" init -q
  git -C "$r" config user.email t@t.t
  git -C "$r" config user.name t
}

payload() {
  local tool="$1"
  shift
  if (($# == 1)); then
    jq -n --arg t "$tool" --arg f "$1" '{session_id: "s", hook_event_name: "PostToolUse", tool_name: $t, tool_input: {file_path: $f}, tool_use_id: "toolu_x"}'
    return
  fi
  jq -n --arg t "$tool" '{session_id: "s", hook_event_name: "PostToolBatch", tool_calls: [$ARGS.positional[] | {tool_name: $t, tool_input: {file_path: .}, tool_use_id: "toolu_x", tool_response: "ok"}]}' --args "$@"
}

fire() {
  local p="$1"
  shift
  (
    cd "$UNRELATED" || return 1
    env -u CLAUDE_PROJECT_DIR CLAUDE_PLUGIN_OPTION_GO_FORMAT_ENABLED=true PATH="$GOIMPORTS_PATH" "$@" node "${ROW_ARGS[@]}" <<<"$p" 2>&1
  )
}

run_edit() { fire "$(payload Edit "$1")"; }

UNFORMATTED=$'package main\n\nimport (\n\t"os"\n\t"fmt"\n)\n\nfunc main() {  fmt.Println("hi", os.Args) }'
FORMATTED=$'package main\n\nimport (\n\t"fmt"\n\t"os"\n)\n\nfunc main() { fmt.Println("hi", os.Args) }'

REPO="$WORK/consumer"
new_go_repo "$REPO"
mkdir -p "$REPO/src"

printf '%s\n' "$UNFORMATTED" >"$REPO/src/fix.go"
OUT=$(run_edit "$REPO/src/fix.go")
RC=$?
expect "Edit of a subdirectory file: imports sorted and spacing gofmt'd" "$FORMATTED" "$(cat "$REPO/src/fix.go")"
expect "a rewrite prints nothing to the model or the user, exit 0" "0|" "$RC|$OUT"

printf '%s\n' "$FORMATTED" >"$REPO/clean.go"
OUT=$(run_edit "$REPO/clean.go")
expect "a clean file: silent exit 0 and unchanged" "0||$FORMATTED" "$?|$OUT|$(cat "$REPO/clean.go")"

printf 'package main\n\nimport (\n\t"os"\n\t"fmt"\n)\n\nfunc main() {  fmt.Println(strings.ToUpper("hi")) }\n' >"$REPO/unused.go"
run_edit "$REPO/unused.go" >/dev/null
expect "format only: the unused import stays, the missing one is not added, and the file is formatted" \
  $'package main\n\nimport (\n\t"fmt"\n\t"os"\n)\n\nfunc main() { fmt.Println(strings.ToUpper("hi")) }' "$(cat "$REPO/unused.go")"

STUBBIN="$WORK/stubbin"
mkdir -p "$STUBBIN" "$REPO/.claude/ecosystems"
printf '#!/bin/sh\necho called >>"%s"\n' "$WORK/stub.log" >"$STUBBIN/stubfmt"
chmod +x "$STUBBIN/stubfmt"
: >"$WORK/stub.log"
printf 'globs: ["**/*.go"]\nfix-cmd: "stubfmt <files>"\n' >"$REPO/.claude/ecosystems/go.yaml"
printf '%s\n' "$UNFORMATTED" >"$REPO/record.go"
fire "$(payload Edit "$REPO/record.go")" PATH="$STUBBIN:$GOIMPORTS_PATH" >/dev/null
expect "with a go record, goimports formats the file" "$FORMATTED" "$(cat "$REPO/record.go")"
expect "with a go record, the record command is never called" "" "$(cat "$WORK/stub.log")"
rm -r "$REPO/.claude"

BROKEN=$'package main\n\nfunc main() {\n\tfmt.Println("hi"\n}'
printf '%s\n' "$BROKEN" >"$REPO/syntax.go"
OUT=$(run_edit "$REPO/syntax.go")
expect "a file that does not parse: silent, exit 0, bytes unchanged" "0||$BROKEN" "$?|$OUT|$(cat "$REPO/syntax.go")"

if command -v go >/dev/null 2>&1; then
  REPO_LOCAL="$WORK/local-grouping"
  new_go_repo "$REPO_LOCAL"
  printf 'module example.com/localtest\n\ngo 1.23\n' >"$REPO_LOCAL/go.mod"
  mkdir -p "$REPO_LOCAL/internal/pkg"
  printf 'package pkg\n\nfunc Hello() string { return "hi" }\n' >"$REPO_LOCAL/internal/pkg/pkg.go"
  printf 'package main\n\nimport (\n\t"example.com/localtest/internal/pkg"\n\t"fmt"\n\t"github.com/pkg/errors"\n)\n\nfunc main() {\n\tfmt.Println(pkg.Hello())\n\t_ = errors.New("x")\n}\n' >"$REPO_LOCAL/main.go"
  run_edit "$REPO_LOCAL/main.go" >/dev/null
  grouped="$(cat "$REPO_LOCAL/main.go")"
  expect "-local derived from go.mod: the module's own import is grouped after third-party ones" yes \
    "$([[ "$grouped" == *$'"github.com/pkg/errors"\n\n\t"example.com/localtest/internal/pkg"'* ]] && echo yes)"
else
  echo "SKIP: no go binary on PATH -- -local grouping case skipped"
fi

for f in b1 b2 b3; do printf '%s\n' "$UNFORMATTED" >"$REPO/$f.go"; done
printf 'q=1\n' >"$REPO/notes.txt"
BATCH="$(jq -n --arg d "$REPO" '{session_id: "s", hook_event_name: "PostToolBatch", tool_calls: [
  {tool_name: "Write", tool_input: {file_path: "\($d)/b1.go"}, tool_use_id: "1", tool_response: "ok"},
  {tool_name: "Edit", tool_input: {file_path: "\($d)/b2.go"}, tool_use_id: "2", tool_response: "ok"},
  {tool_name: "Edit", tool_input: {file_path: "\($d)/b1.go"}, tool_use_id: "3", tool_response: "ok"},
  {tool_name: "Edit", tool_input: {file_path: "\($d)/notes.txt"}, tool_use_id: "4", tool_response: "ok"},
  {tool_name: "Read", tool_input: {file_path: "\($d)/b3.go"}, tool_use_id: "5", tool_response: "1\tpackage main"},
  {tool_name: "Bash", tool_input: {command: "ls b3.go"}, tool_use_id: "6", tool_response: "b3.go"}]}')"
OUT=$(fire "$BATCH")
expect "a mixed batch prints nothing" "0|" "$?|$OUT"
expect "batch: a Write'd .go is rewritten" "$FORMATTED" "$(cat "$REPO/b1.go")"
expect "batch: an Edit'd .go is rewritten" "$FORMATTED" "$(cat "$REPO/b2.go")"
expect "batch: a Read'd .go is never rewritten" "$UNFORMATTED" "$(cat "$REPO/b3.go")"
expect "batch: a non-Go file is untouched" "q=1" "$(cat "$REPO/notes.txt")"

printf '%s\n' "$BROKEN" >"$REPO/bad.go"
printf '%s\n' "$UNFORMATTED" >"$REPO/good.go"
fire "$(payload Edit "$REPO/bad.go" "$REPO/good.go")" >/dev/null
expect "a file that does not parse does not stop another file in the batch" "$FORMATTED" "$(cat "$REPO/good.go")"

printf '%s\n' "$UNFORMATTED" >"$REPO/multi.go"
fire "$(payload MultiEdit "$REPO/multi.go")" >/dev/null
expect "a MultiEdit'd file is rewritten" "$FORMATTED" "$(cat "$REPO/multi.go")"

GEN_BODY=$'package main\n\nfunc main() {  fmt.Println("hi") }\n'
printf '// Code generated by protoc-gen-go. DO NOT EDIT.\n%s' "$GEN_BODY" >"$REPO/gen1.go"
printf '// Copyright 2026 Example Corp.\n\n// Code generated by "stringer -type Op"; DO NOT EDIT.\n%s' "$GEN_BODY" >"$REPO/gen2.go"
printf '/*\nCopyright.\n*/\n\n// Code generated by protoc-gen-go. DO NOT EDIT.\n%s' "$GEN_BODY" >"$REPO/gen3.go"
printf '  /*\n  Copyright.\n  */\n\t\n// Code generated by protoc-gen-go. DO NOT EDIT.\n%s' "$GEN_BODY" >"$REPO/gen4.go"
printf '// Code generated by protoc-gen-go. DO NOT EDIT.\r\npackage main\r\n\r\nfunc main() {  fmt.Println("hi") }\r\n' >"$REPO/gen5.go"
printf '\xEF\xBB\xBF// Code generated by protoc-gen-go. DO NOT EDIT.\n%s' "$GEN_BODY" >"$REPO/gen6.go"
for g in gen1 gen2 gen3 gen4 gen5 gen6; do cp "$REPO/$g.go" "$WORK/$g.before"; done
fire "$(payload Edit "$REPO/gen1.go" "$REPO/gen2.go" "$REPO/gen3.go" "$REPO/gen4.go" "$REPO/gen5.go" "$REPO/gen6.go")" >/dev/null
for g in gen1 gen2 gen3 gen4 gen5 gen6; do
  expect "generated marker ($g): the file keeps its bytes" "same" "$(cmp -s "$REPO/$g.go" "$WORK/$g.before" && echo same || echo changed)"
done

printf 'package main\n\n// Code generated by protoc-gen-go. DO NOT EDIT.\nfunc main() {  fmt.Println("hi") }\n' >"$REPO/late.go"
run_edit "$REPO/late.go" >/dev/null
late_src="$(cat "$REPO/late.go")"
expect "the marker after the leading block does not make a file generated" yes "$([[ "$late_src" == *'func main() { fmt'* ]] && echo yes)"

printf '/* License. */ package main\n\n// Code generated by protoc-gen-go. DO NOT EDIT.\nfunc main() {  fmt.Println("hi") }\n' >"$REPO/inline.go"
run_edit "$REPO/inline.go" >/dev/null
inline_src="$(cat "$REPO/inline.go")"
expect "a package clause after a block comment on its line ends the header scan" yes "$([[ "$inline_src" == *'func main() { fmt'* ]] && echo yes)"

mkdir -p "$REPO/.githooks/go-format"
printf '%s\n' "$UNFORMATTED" >"$REPO/.githooks/go-format/copy.go"
fire "$(payload Write "$REPO/.githooks/go-format/copy.go")" >/dev/null
expect "a file under .githooks/ is skipped" "$UNFORMATTED" "$(cat "$REPO/.githooks/go-format/copy.go")"

printf '%s\n' "$UNFORMATTED" >"$REPO/kill.go"
OUT=$(fire "$(payload Edit "$REPO/kill.go")" CLAUDE_PLUGIN_OPTION_GO_FORMAT_ENABLED=false)
expect "kill switch off: silent and the file untouched" "0|$UNFORMATTED" "$?|$OUT$(cat "$REPO/kill.go")"

REPO_NG="$WORK/no-goimports"
new_go_repo "$REPO_NG"
printf '%s\n' "$UNFORMATTED" >"$REPO_NG/app.go"
FAKEBIN="$(mktemp -d "$WORK/fakebin.XXXXXX")"
for t in bash jq git dirname basename cat env printf mktemp mkdir find tr awk grep sed uname sleep cygpath realpath readlink rm node sh; do
  real_t="$(command -v "$t" 2>/dev/null)" || continue
  printf '#!/bin/sh\nexec "%s" "$@"\n' "$real_t" >"$FAKEBIN/$t"
  chmod +x "$FAKEBIN/$t"
done
OUT=$(fire "$(payload Edit "$REPO_NG/app.go")" PATH="$FAKEBIN")
expect "goimports absent: silent exit 0 and the file untouched" "0|$UNFORMATTED" "$?|$OUT$(cat "$REPO_NG/app.go")"

REPO_IGN="$WORK/gitignored"
new_go_repo "$REPO_IGN"
git -C "$REPO_IGN" config core.excludesFile /dev/null
printf '.work/\n' >"$REPO_IGN/.gitignore"
mkdir -p "$REPO_IGN/.work"
printf '%s\n' "$UNFORMATTED" >"$REPO_IGN/.work/scratch.go"
OUT=$(run_edit "$REPO_IGN/.work/scratch.go")
expect "gitignored: silent and the file not rewritten" "0|$UNFORMATTED" "$?|$OUT$(cat "$REPO_IGN/.work/scratch.go")"
fire "$(payload Edit "$REPO_IGN/.work/scratch.go")" CLAUDE_PLUGIN_OPTION_GO_FORMAT_LINT_GITIGNORED=true >/dev/null
expect "gitignored + go_format_lint_gitignored=true: formatted" "$FORMATTED" "$(cat "$REPO_IGN/.work/scratch.go")"

if ln -s "$WORK/symlink-real" "$WORK/symlink-link" 2>/dev/null; then
  REPO_SL="$WORK/symlink-real"
  new_go_repo "$REPO_SL"
  mkdir -p "$REPO_SL/pkg"
  printf '%s\n' "$UNFORMATTED" >"$REPO_SL/pkg/mod.go"
  run_edit "$WORK/symlink-link/pkg/mod.go" >/dev/null
  expect "symlinked root: the file is rewritten" "$FORMATTED" "$(cat "$REPO_SL/pkg/mod.go")"
else
  echo "SKIP: symlinks unavailable on this filesystem -- symlinked-root case skipped"
fi

CENSUS="$REPO_ROOT/scripts/hook-census.sh"
if [[ -f "$CENSUS" ]] && command -v strace >/dev/null 2>&1 && strace -qq -o /dev/null -e trace=execve true 2>/dev/null; then
  out="$(bash "$CENSUS" go-format PostToolUse go-format.sh \
    '{"session_id":"census","hook_event_name":"PostToolUse","cwd":"@DIR@","tool_name":"Edit","tool_input":{"file_path":"@DIR@/main.go"},"tool_use_id":"toolu_census"}' \
    --env CLAUDE_PLUGIN_OPTION_GO_FORMAT_ENABLED=false --check 'test ! -s "$HOOK_STDOUT"')"
  expect "spawn budget: with go_format_enabled off, a .go edit costs only the node launcher" "spawns=1" "${out%% *}"
else
  echo "NOTE: a working strace or scripts/hook-census.sh is absent; the spawn budget case did not run."
fi

echo
echo "PASS=$PASS FAIL=$FAIL"
[[ $FAIL -eq 0 ]]
