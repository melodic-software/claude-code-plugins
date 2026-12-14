#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/copy-plugin.sh plugins/evals/skills/validate/scripts/validate-cases.py
set -uo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/plugin-eval/copy-plugin.sh"

# shellcheck source=../../../scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)"
trap 'rm -rf "$TMP_ROOT"' EXIT

PLUGINS="$TMP_ROOT/src/plugins"
for name in demo partner solo; do
  mkdir -p "$PLUGINS/$name/.claude-plugin"
  printf '{"name":"%s"}\n' "$name" >"$PLUGINS/$name/.claude-plugin/plugin.json"
done
mkdir -p "$PLUGINS/demo/evals/pair/graders" "$PLUGINS/demo/evals-deterministic/alone" "$PLUGINS/solo/evals/alone"
pair() {
  printf 'schema_version: "1.1"\nname: pair\nplugins: %s\n' "$1" >"$PLUGINS/demo/evals/pair/case.yaml"
}
pair '["../..", "../../../partner"]'
printf 'Hi.\n' >"$PLUGINS/solo/evals/alone/prompt.md"
printf 'Hi.\n' >"$PLUGINS/demo/evals-deterministic/alone/prompt.md"
COPIES="$TMP_ROOT/copies"
copy() {
  rm -rf "$COPIES"
  out="$(PLUGIN_COPY_ROOT="$COPIES" bash "$SCRIPT" "$@" 2>&1)"
  rc=$?
}

copy "$PLUGINS/demo" evals
if [[ $rc -eq 0 && "$out" == "$COPIES/demo" && -f "$COPIES/demo/evals/pair/case.yaml" &&
  -f "$COPIES/partner/.claude-plugin/plugin.json" && "$(cat "$COPIES/demo.siblings")" == partner ]]; then
  ok "copies a sibling plugin a case loads beside the plugin and lists it in <copy>.siblings"
else
  fail "sibling copy: rc=$rc out='$out' siblings='$(cat "$COPIES/demo.siblings" 2>/dev/null)'"
fi

copy "$PLUGINS/demo" evals-deterministic
if [[ $rc -eq 0 && "$out" == "$COPIES/demo" && -f "$COPIES/demo/evals/pair/case.yaml" &&
  ! -e "$COPIES/demo.siblings" && ! -e "$COPIES/partner" ]]; then
  ok "a staged suite with no case loading a sibling gets no siblings list, though the plugin's own suite has one"
else
  fail "staged subset: rc=$rc out='$out' siblings='$(cat "$COPIES/demo.siblings" 2>/dev/null)'"
fi

cp -R "$PLUGINS/demo/evals/pair" "$PLUGINS/demo/evals-deterministic/"
copy "$PLUGINS/demo" evals-deterministic
if [[ $rc -eq 0 && "$(cat "$COPIES/demo.siblings" 2>/dev/null)" == partner && -d "$COPIES/partner" ]]; then
  ok "a staged suite holding the case that loads a sibling lists it"
else
  fail "staged subset with the sibling case: rc=$rc out='$out'"
fi
rm -rf "$PLUGINS/demo/evals-deterministic/pair"

copy "$PLUGINS/solo" evals
if [[ $rc -eq 0 && "$out" == "$COPIES/solo" && -d "$COPIES/solo/evals/alone" && ! -e "$COPIES/solo.siblings" ]]; then
  ok "a suite that loads no sibling gets no siblings list"
else
  fail "no sibling: rc=$rc out='$out'"
fi

PLUGIN_COPY_ROOT="$COPIES" bash "$SCRIPT" "$PLUGINS/demo" evals >/dev/null 2>&1
pair '["../.."]'
out="$(PLUGIN_COPY_ROOT="$COPIES" bash "$SCRIPT" "$PLUGINS/demo" evals 2>&1)"
rc=$?
if [[ $rc -eq 0 && ! -e "$COPIES/demo.siblings" ]]; then
  ok "a recopy drops a stale siblings list"
else
  fail "stale siblings: rc=$rc out='$out'"
fi

ln -s partner "$PLUGINS/alias"
mkdir -p "$PLUGINS/bad name/.claude-plugin"
printf '{"name":"bad"}\n' >"$PLUGINS/bad name/.claude-plugin/plugin.json"
for entry in ../../../alias "$PLUGINS/partner" ../../../../plugins/partner "../../../bad name"; do
  pair "[\"../..\", \"$entry\"]"
  copy "$PLUGINS/demo" evals
  if [[ $rc -eq 0 && ! -e "$COPIES/demo.siblings" && ! -e "$COPIES/partner" && ! -e "$COPIES/alias" &&
    ! -e "$COPIES/bad name" ]]; then
    ok "stages no sibling for $entry, which the validator also fails"
  else
    fail "unstageable entry $entry: rc=$rc out='$out' siblings='$(cat "$COPIES/demo.siblings" 2>/dev/null)'"
  fi
done

STUB="$TMP_ROOT/stub"
mkdir -p "$STUB/.github/scripts/plugin-eval" "$STUB/plugins/evals/skills/validate/scripts"
cp "$SCRIPT" "$STUB/.github/scripts/plugin-eval/copy-plugin.sh"
printf 'def sibling_plugins(eval_dir):\n    return ["bad name"]\n' >"$STUB/plugins/evals/skills/validate/scripts/validate-cases.py"
rm -rf "$COPIES"
out="$(PLUGIN_COPY_ROOT="$COPIES" bash "$STUB/.github/scripts/plugin-eval/copy-plugin.sh" "$PLUGINS/demo" evals 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::sibling plugin directory name bad name is not a plugin name"* && ! -e "$COPIES/bad name" ]]; then
  ok "refuses a listed sibling whose directory name is not a plugin name"
else
  fail "bad sibling name: rc=$rc out='$out'"
fi

out="$(PLUGIN_COPY_ROOT="$COPIES" bash "$SCRIPT" "$PLUGINS/demo" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"usage: copy-plugin.sh <plugin-dir> <staged suite dir"* ]]; then
  ok "refuses a call that names no staged suite"
else
  fail "no suite: rc=$rc out='$out'"
fi

out="$(PLUGIN_COPY_ROOT=relative bash "$SCRIPT" "$PLUGINS/demo" evals 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::PLUGIN_COPY_ROOT must be an absolute path"* ]]; then
  ok "refuses a relative copy root"
else
  fail "relative root: rc=$rc out='$out'"
fi

test_harness::report
