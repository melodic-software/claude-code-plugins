#!/usr/bin/env bash
# test-scope: plugins/markdown-format/git-hooks/format.sh plugins/markdown-format/git-hooks/merge-hunks.mjs
# test-scope: plugins/markdown-format/.claude-plugin/plugin.json plugins/markdown-format/hooks/hooks.json plugins/markdown-format/prerequisites.json plugins/markdown-format/git-hooks/markdown-gates.sh
# test-scope: plugins/markdown-format/git-hooks/adapters.sh plugins/markdown-format/lib/git-hooks/resolve-tool.sh plugins/markdown-format/git-hooks/entries.json

set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG CLAUDE_PLUGIN_DATA
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PLUGIN_ROOT="${HOOK_DIR%/*}"
HOOKS_JSON="$HOOK_DIR/hooks.json"
REPO_ROOT="$(cd "$PLUGIN_ROOT/../.." && pwd)"

# shellcheck source=../git-hooks/markdown-format-test-helpers.sh
source "$PLUGIN_ROOT/git-hooks/markdown-format-test-helpers.sh"
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}
ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}

MANIFEST="$PLUGIN_ROOT/prerequisites.json"
if command -v jq >/dev/null 2>&1 && [[ -f "$MANIFEST" ]]; then
  if jq -e '(.requires | map(.id)) == ["markdownlint-cli2", "jq", "node"] and .requires[0].detect.local_bin == ["node_modules/.bin/markdownlint-cli2"]' "$MANIFEST" >/dev/null 2>&1; then
    ok "manifest: declares exactly markdownlint-cli2 (at node_modules/.bin/markdownlint-cli2), jq and node"
  else
    fail "manifest: expected tools markdownlint-cli2, jq and node with local_bin node_modules/.bin/markdownlint-cli2: $(cat "$MANIFEST")"
  fi
  MF_LOCAL="$(jq -r '.requires[0].detect.local_bin[0]' "$MANIFEST")"
  if [[ -n "$MF_LOCAL" ]] && grep -qF -- "${MF_LOCAL#node_modules/}" "$PLUGIN_ROOT/git-hooks/markdown-gates.sh"; then
    ok "manifest binding: the gates state the manifest's local_bin (${MF_LOCAL#node_modules/})"
  else
    fail "manifest binding: the gates do not state the manifest's local_bin (needle='$MF_LOCAL')"
  fi
  WANT_WHEN="$(sed -n 's/^RT_DRIFT_CONFIGS="\(.*\)"$/\1/p' "$PLUGIN_ROOT/git-hooks/adapters.sh")"
  expect "manifest: markdownlint-cli2 is needed only where one of the adapter's config names sits" "$WANT_WHEN" \
    "$(jq -r '.requires[0].when.config_any | join(" ")' "$MANIFEST")"
else
  fail "manifest binding needs jq and $MANIFEST"
fi
expect "manifest: markdownlint-cli2 is needed only where a config the gates scan is" \
  "$(sed -n 's/^ *md_scan_family [^ ]* //p' "$PLUGIN_ROOT/git-hooks/markdown-gates.sh" | tr ' ' '\n' | jq -R . | jq -sc .)" \
  "$(jq -c '.requires[0].when.config_any' "$MANIFEST")"

if [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* ]]; then
  echo "SKIP: the probe cases run git alone on PATH, which Git for Windows cannot"
elif command -v git >/dev/null 2>&1 && command -v node >/dev/null 2>&1; then
  PROBE_DIR="$(mktemp -d)" || exit 2
  ln -s "$(command -v git)" "$PROBE_DIR/git"
  PROBE_NODE="$(node -p process.execPath)"
  probe_says() {
    local r="$1" f
    shift
    git init -q "$r"
    for f in "$@"; do mkdir -p "$(dirname "$r/$f")" && : >"$r/$f"; done
    git -C "$r" add -- "$@"
    (cd "$r" && printf '{"session_id":"t"}' | env -i PATH="$PROBE_DIR" HOME="$r" CLAUDE_PROJECT_DIR="$r" \
      "$PROBE_NODE" "$PLUGIN_ROOT/lib/prerequisites.mjs" probe "$PLUGIN_ROOT") || echo "probe exited $?"
  }
  reports() {
    local label="$1" want="$2" got=no out
    shift 2
    out="$(probe_says "$@")"
    [[ "$out" == *"markdown-format: markdownlint-cli2 not on the hook PATH"* ]] && got=yes
    [[ "$out" == *"probe exited"* ]] && got="failed: $out"
    expect "$label" "$want" "$got"
  }
  reports "probe: a config tracked only in a subdirectory reports a missing markdownlint-cli2" yes "$PROBE_DIR/nested" docs/.markdownlint.jsonc
  reports "probe: a repository with no config stays quiet about markdownlint-cli2" no "$PROBE_DIR/none" docs/README.md
  rm -rf "$PROBE_DIR"
else
  fail "probe cases need git and node"
fi

if command -v jq >/dev/null 2>&1 && [[ -f "$HOOKS_JSON" ]]; then
  EXPECTED_ROW='["${CLAUDE_PLUGIN_ROOT}/hooks/exec-bash.mjs","--run-if-unset-or-true","MARKDOWN_FORMAT_ENABLED","${CLAUDE_PLUGIN_ROOT}/hooks/markdown-format.sh"]'
  expect "hooks.json: no PostToolBatch row" "0" "$(jq '[.hooks.PostToolBatch // [] | .[]] | length' "$HOOKS_JSON")"
  expect "hooks.json: one PostToolUse group on exactly Write and Edit" "1 Write|Edit" "$(jq -r '.hooks.PostToolUse | "\(length) \(.[0].matcher)"' "$HOOKS_JSON")"
  expect "hooks.json: one handler per tool and extension, each gated by if" \
    "Edit(//**/*.md) Write(//**/*.md) Edit(//**/*.mdc) Write(//**/*.mdc)" \
    "$(jq -r '[.hooks.PostToolUse[0].hooks[].if] | join(" ")' "$HOOKS_JSON")"
  expect "hooks.json: every handler runs node on the script behind the option gate only" \
    "node $EXPECTED_ROW" \
    "$(jq -r '[.hooks.PostToolUse[0].hooks[] | "\(.command) \(.args | tojson)"] | unique | join("\n")' "$HOOKS_JSON")"
  expect "hooks.json: no SessionStart row; plugin-diagnostics runs the probe" "false" "$(jq '.hooks | has("SessionStart")' "$HOOKS_JSON")"
else
  fail "hooks.json assertions need jq and $HOOKS_JSON"
fi

expect "prerequisites.json: session_probe is gated on markdown_format_enabled" "MARKDOWN_FORMAT_ENABLED" \
  "$(jq -r '.session_probe.run_if_unset_or_true' "$PLUGIN_ROOT/prerequisites.json" | tr -d '\r')"

REAL_MD="$(command -v markdownlint-cli2 || true)"
[[ -n "$REAL_MD" ]] || REAL_MD="$REPO_ROOT/node_modules/.bin/markdownlint-cli2"
if [[ ! -x "$REAL_MD" ]]; then
  echo "SKIP: no markdownlint-cli2 (put it on PATH or run npm ci) -- remaining markdown-format hook tests skipped"
  echo "PASS=$PASS FAIL=$FAIL"
  exit "$((FAIL > 0 ? 1 : 0))"
fi
PATH="${REAL_MD%/*}:$PATH"
export PATH

WORK="$(mktemp -d)" || exit 2
UNRELATED="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK" "$UNRELATED"' EXIT

mapfile -t ROW_ARGS < <(jq -r '.hooks.PostToolUse[0].hooks[0].args[]' "$HOOKS_JSON" | sed "s#\${CLAUDE_PLUGIN_ROOT}#$PLUGIN_ROOT#g")

new_md_repo() {
  local r="$1" cfg="${2:-}"
  mkdir -p "$r"
  git -C "$r" init -q
  git -C "$r" config user.email t@t.t
  git -C "$r" config user.name t
  if [[ "$cfg" != "NO_CONFIG" ]]; then
    if [[ -n "$cfg" ]]; then
      printf '%s\n' "$cfg" >"$r/.markdownlint-cli2.jsonc"
    else
      printf '{ "config": { "default": true, "MD013": false } }\n' >"$r/.markdownlint-cli2.jsonc"
    fi
  fi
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
    env -u CLAUDE_PROJECT_DIR CLAUDE_PLUGIN_OPTION_MARKDOWN_FORMAT_ENABLED=true "$@" node "${ROW_ARGS[@]}" <<<"$p" 2>&1
  )
}

run_edit() { fire "$(payload Edit "$1")"; }

NO_NL=$'# T\n\ntext'
FIXED=$'# T\n\ntext\n'

REPO_NO="$WORK/no-config"
new_md_repo "$REPO_NO" NO_CONFIG
printf '%s' "$NO_NL" >"$REPO_NO/a.md"
OUT=$(run_edit "$REPO_NO/a.md")
RC=$?
expect "no config: exit 0 and silent" "0|" "$RC|$OUT"
expect_file "no config: file left untouched" "$NO_NL" "$REPO_NO/a.md"

REPO_PJ="$WORK/package-json"
new_md_repo "$REPO_PJ" NO_CONFIG
printf '{"markdownlint-cli2":{"config":{"default":true}}}\n' >"$REPO_PJ/package.json"
printf '%s' "$NO_NL" >"$REPO_PJ/a.md"
run_edit "$REPO_PJ/a.md" >/dev/null
expect_file "a package.json property does not opt in: file left untouched" "$NO_NL" "$REPO_PJ/a.md"

REPO="$WORK/consumer"
new_md_repo "$REPO"
mkdir -p "$REPO/docs"
printf '%s' "$NO_NL" >"$REPO/docs/fmt.md"
OUT=$(run_edit "$REPO/docs/fmt.md")
RC=$?
expect_file "Edit of a subdirectory file: fixed" "$FIXED" "$REPO/docs/fmt.md"
expect "a rewrite prints nothing to the model or the user, exit 0" "0|" "$RC|$OUT"

printf '# T\n\ntext\n' >"$REPO/clean.md"
OUT=$(run_edit "$REPO/clean.md")
RC=$?
expect "a clean file: silent exit 0 and unchanged, to the last byte" "0||$(printf '# T\n\ntext\nx')" "$RC|$OUT|$(
  cat "$REPO/clean.md"
  printf x
)"

printf '# T\n\n<b>x</b>\n' >"$REPO/html.md"
OUT=$(run_edit "$REPO/html.md")
expect "a lint finding is not reported (no additionalContext, no systemMessage)" "0|" "$?|$OUT"
expect "the finding's file is not rewritten" "$(printf '# T\n\n<b>x</b>')" "$(cat "$REPO/html.md")"

printf '%s' "$NO_NL" >"$REPO/rule.mdc"
run_edit "$REPO/rule.mdc" >/dev/null
expect_file "an Edit of a .mdc file is fixed" "$FIXED" "$REPO/rule.mdc"

printf '%s' "$NO_NL" >"$REPO/b1.md"
printf '%s' "$NO_NL" >"$REPO/b2.mdc"
printf '%s' "$NO_NL" >"$REPO/b3.md"
printf 'q' >"$REPO/notes.txt"
BATCH="$(jq -n --arg d "$REPO" '{session_id: "s", hook_event_name: "PostToolBatch", tool_calls: [
  {tool_name: "Write", tool_input: {file_path: "\($d)/b1.md"}, tool_use_id: "1", tool_response: "ok"},
  {tool_name: "Edit", tool_input: {file_path: "\($d)/b2.mdc"}, tool_use_id: "2", tool_response: "ok"},
  {tool_name: "Edit", tool_input: {file_path: "\($d)/b1.md"}, tool_use_id: "3", tool_response: "ok"},
  {tool_name: "Edit", tool_input: {file_path: "\($d)/notes.txt"}, tool_use_id: "4", tool_response: "ok"},
  {tool_name: "Read", tool_input: {file_path: "\($d)/b3.md"}, tool_use_id: "5", tool_response: "1\t# T"},
  {tool_name: "Bash", tool_input: {command: "ls b3.md"}, tool_use_id: "6", tool_response: "b3.md"}]}')"
OUT=$(fire "$BATCH")
expect "a mixed batch prints nothing" "0|" "$?|$OUT"
expect_file "batch: a Write'd .md is rewritten" "$FIXED" "$REPO/b1.md"
expect_file "batch: an Edit'd .mdc is rewritten" "$FIXED" "$REPO/b2.mdc"
expect_file "batch: a Read'd .md is never rewritten" "$NO_NL" "$REPO/b3.md"
expect_file "batch: a non-Markdown file is untouched" "q" "$REPO/notes.txt"

printf '# T\n\n<b>x</b>\n' >"$REPO/bad.md"
printf '%s' "$NO_NL" >"$REPO/good.md"
fire "$(payload Edit "$REPO/bad.md" "$REPO/good.md")" >/dev/null
expect_file "a file with a finding does not stop another file in the batch" "$FIXED" "$REPO/good.md"

printf '%s' "$NO_NL" >"$REPO/multi.md"
fire "$(payload MultiEdit "$REPO/multi.md")" >/dev/null
expect_file "a MultiEdit'd file is rewritten" "$FIXED" "$REPO/multi.md"

mkdir -p "$REPO/.githooks/markdown-format"
printf '%s' "$NO_NL" >"$REPO/.githooks/markdown-format/copy.md"
fire "$(payload Write "$REPO/.githooks/markdown-format/copy.md")" >/dev/null
expect_file "a file under .githooks/ is skipped" "$NO_NL" "$REPO/.githooks/markdown-format/copy.md"

REPO_EX="$WORK/ignores-config"
new_md_repo "$REPO_EX" '{ "ignores": ["gen/**"] }'
mkdir -p "$REPO_EX/gen"
printf '%s' "$NO_NL" >"$REPO_EX/gen/g.md"
OUT=$(run_edit "$REPO_EX/gen/g.md")
expect "an ignored file is left untouched and silent" "0|" "$?|$OUT"
expect_file "  and its bytes stay the same" "$NO_NL" "$REPO_EX/gen/g.md"

REPO_NE="$WORK/nested"
new_md_repo "$REPO_NE" NO_CONFIG
mkdir -p "$REPO_NE/docs/deep"
printf '{ "default": true }\n' >"$REPO_NE/docs/.markdownlint.json"
printf '%s' "$NO_NL" >"$REPO_NE/docs/deep/n.md"
printf '%s' "$NO_NL" >"$REPO_NE/top.md"
fire "$(payload Edit "$REPO_NE/docs/deep/n.md" "$REPO_NE/top.md")" >/dev/null
expect_file "a nested config governs a file below it" "$FIXED" "$REPO_NE/docs/deep/n.md"
expect_file "a file outside the nested config is untouched" "$NO_NL" "$REPO_NE/top.md"

for cfg_case in "cjs" "customRules" "backslash"; do
  REPO_CODE="$WORK/code-$cfg_case"
  new_md_repo "$REPO_CODE" NO_CONFIG
  case "$cfg_case" in
    cjs) printf 'module.exports = { config: { default: true } };\n' >"$REPO_CODE/.markdownlint-cli2.cjs" ;;
    customRules) printf '{ "config": { "default": true }, "customRules": ["./rule.cjs"] }\n' >"$REPO_CODE/.markdownlint-cli2.jsonc" ;;
    backslash) printf '{ "config": { "default": true }, "ignores": ["a\\\\.md"] }\n' >"$REPO_CODE/.markdownlint-cli2.jsonc" ;;
    *) ;;
  esac
  printf '%s' "$NO_NL" >"$REPO_CODE/a.md"
  OUT=$(run_edit "$REPO_CODE/a.md")
  expect "code-capable config ($cfg_case): silent and the file untouched" "0|" "$?|$OUT"
  expect_file "  and its bytes stay the same" "$NO_NL" "$REPO_CODE/a.md"
done

DATA="$WORK/plugin-data"
OTHER="$WORK/other-plugin-data"
REPO_OK="$WORK/code-approved"
new_md_repo "$REPO_OK" NO_CONFIG
printf 'module.exports = { config: { default: true, MD013: false } };\n' >"$REPO_OK/.markdownlint-cli2.cjs"
printf '%s' "$NO_NL" >"$REPO_OK/a.md"
git -C "$REPO_OK" add a.md
MARKER="$(cd "$REPO_OK" && env -u CLAUDECODE -u AI_AGENT CLAUDE_PLUGIN_DATA="$DATA" bash "$PLUGIN_ROOT/git-hooks/markdown-lint.sh" 2>&1 >/dev/null |
  approval_marker)"
expect "the lint entry names an approval marker in the git directory" yes \
  "$([[ "$MARKER" == "$(cd "$REPO_OK" && pwd -P)"/.git/markdown-format/trust-approvals/md-* ]] && echo yes)"
OUT=$(fire "$(payload Edit "$REPO_OK/a.md")" CLAUDE_PLUGIN_DATA="$OTHER")
expect "unapproved: silent and the file untouched" "0|" "$?|$OUT"
expect_file "  and its bytes stay the same" "$NO_NL" "$REPO_OK/a.md"
mkdir -p "$MARKER"
OUT=$(fire "$(payload Edit "$REPO_OK/a.md")" CLAUDE_PLUGIN_DATA="$OTHER")
expect "approved: the batch row rewrites, silently" "0|${FIXED}x" "$?|$OUT$(
  cat "$REPO_OK/a.md"
  printf x
)"

printf '%s' "$NO_NL" >"$REPO/kill.md"
OUT=$(fire "$(payload Edit "$REPO/kill.md")" CLAUDE_PLUGIN_OPTION_MARKDOWN_FORMAT_ENABLED=false)
expect "kill switch off: silent and the file untouched" "0|" "$?|$OUT"
expect_file "  and its bytes stay the same" "$NO_NL" "$REPO/kill.md"

FAKEBIN="$(mktemp -d "$WORK/fakebin.XXXXXX")" || exit 2
for t in bash jq git dirname basename cat env printf mktemp mkdir find tr awk grep sed uname sleep cygpath realpath readlink node sh; do
  real_t="$(command -v "$t" 2>/dev/null)" || continue
  exec_shim "$real_t" "$FAKEBIN/$t"
done
REPO_LB="$WORK/local-bin"
new_md_repo "$REPO_LB"
mkdir -p "$REPO_LB/node_modules/.bin" "$REPO_LB/docs"
exec_shim "$REAL_MD" "$REPO_LB/node_modules/.bin/markdownlint-cli2"
printf '%s' "$NO_NL" >"$REPO_LB/docs/l.md"
fire "$(payload Edit "$REPO_LB/docs/l.md")" PATH="$FAKEBIN" >/dev/null
expect_file "repo-local shim: resolved and the file fixed" "$FIXED" "$REPO_LB/docs/l.md"

REPO_NR="$WORK/no-md"
new_md_repo "$REPO_NR"
printf '%s' "$NO_NL" >"$REPO_NR/a.md"
OUT=$(fire "$(payload Edit "$REPO_NR/a.md")" PATH="$FAKEBIN")
expect "markdownlint-cli2 absent: silent exit 0 and the file untouched" "0|" "$?|$OUT"
expect_file "  and its bytes stay the same" "$NO_NL" "$REPO_NR/a.md"

REPO_ES="$WORK/escaping-shim"
new_md_repo "$REPO_ES"
mkdir -p "$REPO_ES/node_modules/.bin" "$WORK/outside"
exec_shim "$REAL_MD" "$WORK/outside/markdownlint-cli2"
ln -s "$WORK/outside/markdownlint-cli2" "$REPO_ES/node_modules/.bin/markdownlint-cli2"
printf '%s' "$NO_NL" >"$REPO_ES/a.md"
fire "$(payload Edit "$REPO_ES/a.md")" PATH="$FAKEBIN" >/dev/null
expect_file "an escaping node_modules/.bin symlink is not run" "$NO_NL" "$REPO_ES/a.md"

REPO_IGN="$WORK/gitignored"
new_md_repo "$REPO_IGN"
git -C "$REPO_IGN" config core.excludesFile /dev/null
printf 'scratch-ignored/\n' >"$REPO_IGN/.gitignore"
mkdir -p "$REPO_IGN/scratch-ignored"
printf '%s' "$NO_NL" >"$REPO_IGN/scratch-ignored/scratch.md"
run_edit "$REPO_IGN/scratch-ignored/scratch.md" >/dev/null
expect_file "gitignored: file not rewritten" "$NO_NL" "$REPO_IGN/scratch-ignored/scratch.md"
fire "$(payload Edit "$REPO_IGN/scratch-ignored/scratch.md")" CLAUDE_PLUGIN_OPTION_MARKDOWN_FORMAT_LINT_GITIGNORED=true >/dev/null
expect_file "gitignored + markdown_format_lint_gitignored=true: file fixed" "$FIXED" "$REPO_IGN/scratch-ignored/scratch.md"

OUTSIDE="$WORK/outside-tree"
mkdir -p "$OUTSIDE"
printf '{ "config": { "default": true } }\n' >"$OUTSIDE/.markdownlint-cli2.jsonc"
printf '%s' "$NO_NL" >"$OUTSIDE/scratch.md"
run_edit "$OUTSIDE/scratch.md" >/dev/null
expect_file "outside a git working tree: file untouched" "$NO_NL" "$OUTSIDE/scratch.md"

if ln -s "$WORK/symlink-real" "$WORK/symlink-link" 2>/dev/null; then
  REPO_SL="$WORK/symlink-real"
  new_md_repo "$REPO_SL"
  mkdir -p "$REPO_SL/pkg"
  printf '%s' "$NO_NL" >"$REPO_SL/pkg/mod.md"
  run_edit "$WORK/symlink-link/pkg/mod.md" >/dev/null
  expect_file "symlinked root: the file is rewritten" "$FIXED" "$REPO_SL/pkg/mod.md"
else
  echo "SKIP: symlinks unavailable on this filesystem -- symlinked-root case skipped"
fi

REPO_FS="$WORK/file-symlink"
new_md_repo "$REPO_FS"
printf '%s' "$NO_NL" >"$WORK/external.md"
if ln -s "$WORK/external.md" "$REPO_FS/link.md" 2>/dev/null; then
  run_edit "$REPO_FS/link.md" >/dev/null
  expect_file "a symlinked .md pointing outside the repository is not rewritten" "$NO_NL" "$WORK/external.md"
fi

REPO_GL="$WORK/glob-names"
new_md_repo "$REPO_GL"
printf '%s' "$NO_NL" >"$REPO_GL/x.md"
printf '%s' "$NO_NL" >"$REPO_GL/[x].md"
printf '%s' "$NO_NL" >"$REPO_GL/#h.md"
fire "$(payload Edit "$REPO_GL/[x].md" "$REPO_GL/#h.md")" >/dev/null
expect_file "a name holding [ ] is rewritten as itself" "$FIXED" "$REPO_GL/[x].md"
expect_file "a name with a leading # is rewritten as itself" "$FIXED" "$REPO_GL/#h.md"
expect_file "the x.md a [x] glob would match keeps its bytes" "$NO_NL" "$REPO_GL/x.md"

REPO_RC="$WORK/record"
new_md_repo "$REPO_RC"
mkdir -p "$REPO_RC/.claude/ecosystems" "$WORK/record-bin"
printf '#!/bin/sh\n: >"%s/record-ran"\n' "$WORK" >"$WORK/record-bin/stubfmt"
chmod +x "$WORK/record-bin/stubfmt"
printf 'globs: ["*.md"]\nfix-cmd: "stubfmt <files>"\n' >"$REPO_RC/.claude/ecosystems/markdown.yaml"
printf '%s' "$NO_NL" >"$REPO_RC/a.md"
fire "$(payload Edit "$REPO_RC/a.md")" PATH="$WORK/record-bin:$PATH" >/dev/null
expect_file "with a record, the adapter formats the file" "$FIXED" "$REPO_RC/a.md"
expect "the record command was not called" "no" "$([[ -e "$WORK/record-ran" ]] && echo yes || echo no)"

REPO_EX="$WORK/excluded-dirs"
new_md_repo "$REPO_EX"
mkdir -p "$REPO_EX/.claude/plugins/data/plugin-quality/pkt" "$REPO_EX/.work/task" "$REPO_EX/custom-data/pkt"
printf '%s' "$NO_NL" >"$REPO_EX/.claude/plugins/data/plugin-quality/pkt/audit-notes.md"
printf '%s' "$NO_NL" >"$REPO_EX/.work/task/notes.md"
printf '%s' "$NO_NL" >"$REPO_EX/custom-data/pkt/evidence.md"
fire "$(payload Write "$REPO_EX/.claude/plugins/data/plugin-quality/pkt/audit-notes.md")" >/dev/null
expect_file "files under */.claude/plugins/data/* are left untouched" "$NO_NL" \
  "$REPO_EX/.claude/plugins/data/plugin-quality/pkt/audit-notes.md"
fire "$(payload Write "$REPO_EX/.work/task/notes.md")" >/dev/null
expect_file "files under */.work/* are left untouched" "$NO_NL" \
  "$REPO_EX/.work/task/notes.md"
mkdir -p "$REPO_EX/docs/.work"
printf '%s' "$NO_NL" >"$REPO_EX/docs/.work/notes.md"
fire "$(payload Write "$REPO_EX/docs/.work/notes.md")" >/dev/null
expect_file "a .work folder below the repository root is left untouched too" "$NO_NL" "$REPO_EX/docs/.work/notes.md"
REPO_NESTED="$WORK/outer/.work/nested-repo"
mkdir -p "$REPO_NESTED"
new_md_repo "$REPO_NESTED"
mkdir -p "$REPO_NESTED/.work"
printf '%s' "$NO_NL" >"$REPO_NESTED/tracked.md"
printf '%s' "$NO_NL" >"$REPO_NESTED/.work/scratch.md"
git -C "$REPO_NESTED" add tracked.md
fire "$(payload Edit "$REPO_NESTED/tracked.md" "$REPO_NESTED/.work/scratch.md")" >/dev/null
expect_file "a tracked file in a repository checked out under .work/ is formatted" "$FIXED" "$REPO_NESTED/tracked.md"
expect_file "that repository's own .work/ is left untouched" "$NO_NL" "$REPO_NESTED/.work/scratch.md"
fire "$(payload Write "$REPO_EX/custom-data/pkt/evidence.md")" \
  CLAUDE_PLUGIN_DATA="$REPO_EX/custom-data" >/dev/null
expect_file "files under CLAUDE_PLUGIN_DATA are left untouched" "$NO_NL" \
  "$REPO_EX/custom-data/pkt/evidence.md"
mkdir -p "$REPO_EX/moved-config/plugins/data/plugin-quality-mkt/pkt"
MOVED_PACKET="$REPO_EX/moved-config/plugins/data/plugin-quality-mkt/pkt/evidence.md"
printf '%s' "$NO_NL" >"$MOVED_PACKET"
fire "$(payload Write "$MOVED_PACKET")" CLAUDE_CONFIG_DIR="$REPO_EX/moved-config/" >/dev/null
expect_file "another plugin's data under a relocated CLAUDE_CONFIG_DIR is left untouched" "$NO_NL" "$MOVED_PACKET"
printf '%s' "$NO_NL" >"$REPO_EX/moved-config/notes.md"
fire "$(payload Write "$REPO_EX/moved-config/notes.md")" CLAUDE_CONFIG_DIR="$REPO_EX/moved-config" >/dev/null
expect_file "a file under CLAUDE_CONFIG_DIR outside plugins/data is still formatted" "$FIXED" \
  "$REPO_EX/moved-config/notes.md"

CENSUS="$REPO_ROOT/scripts/hook-census.sh"
if [[ -f "$CENSUS" ]] && command -v strace >/dev/null 2>&1 && strace -qq -o /dev/null -e trace=execve true 2>/dev/null; then
  out="$(bash "$CENSUS" markdown-format PostToolUse markdown-format.sh \
    '{"session_id":"census","hook_event_name":"PostToolUse","cwd":"@DIR@","tool_name":"Edit","tool_input":{"file_path":"@DIR@/README.md"},"tool_use_id":"toolu_census"}' \
    --env CLAUDE_PLUGIN_OPTION_MARKDOWN_FORMAT_ENABLED=false --check 'test ! -s "$HOOK_STDOUT"')"
  expect "spawn budget: with markdown_format_enabled off, a .md edit costs only the node launcher" "spawns=1" "${out%% *}"
else
  echo "NOTE: a working strace or scripts/hook-census.sh is absent; the spawn budget case did not run."
fi

echo
echo "PASS=$PASS FAIL=$FAIL"
[[ $FAIL -eq 0 ]]
