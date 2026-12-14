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
mkdir -p "$PLUGINS/demo/evals/pair/graders" "$PLUGINS/solo/evals/alone"
printf 'schema_version: "1.1"\nname: pair\nplugins: ["../..", "../../../partner"]\n' >"$PLUGINS/demo/evals/pair/case.yaml"
printf 'Hi.\n' >"$PLUGINS/solo/evals/alone/prompt.md"
COPIES="$TMP_ROOT/copies"

out="$(PLUGIN_COPY_ROOT="$COPIES" bash "$SCRIPT" "$PLUGINS/demo" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == "$COPIES/demo" && -f "$COPIES/demo/evals/pair/case.yaml" &&
  -f "$COPIES/partner/.claude-plugin/plugin.json" && "$(cat "$COPIES/demo.siblings")" == partner ]]; then
  ok "copies a sibling plugin a case loads beside the plugin and lists it in <copy>.siblings"
else
  fail "sibling copy: rc=$rc out='$out' siblings='$(cat "$COPIES/demo.siblings" 2>/dev/null)'"
fi

out="$(PLUGIN_COPY_ROOT="$COPIES" bash "$SCRIPT" "$PLUGINS/solo" 2>&1)"
rc=$?
if [[ $rc -eq 0 && "$out" == "$COPIES/solo" && -d "$COPIES/solo/evals/alone" && ! -e "$COPIES/solo.siblings" ]]; then
  ok "a suite that loads no sibling gets no siblings list"
else
  fail "no sibling: rc=$rc out='$out'"
fi

printf 'schema_version: "1.1"\nname: pair\nplugins: ["../.."]\n' >"$PLUGINS/demo/evals/pair/case.yaml"
out="$(PLUGIN_COPY_ROOT="$COPIES" bash "$SCRIPT" "$PLUGINS/demo" 2>&1)"
rc=$?
if [[ $rc -eq 0 && ! -e "$COPIES/demo.siblings" ]]; then
  ok "a recopy drops a stale siblings list"
else
  fail "stale siblings: rc=$rc out='$out'"
fi

mkdir -p "$PLUGINS/bad name/.claude-plugin"
printf '{"name":"bad"}\n' >"$PLUGINS/bad name/.claude-plugin/plugin.json"
printf 'schema_version: "1.1"\nname: pair\nplugins: ["../..", "../../../bad name"]\n' >"$PLUGINS/demo/evals/pair/case.yaml"
out="$(PLUGIN_COPY_ROOT="$COPIES" bash "$SCRIPT" "$PLUGINS/demo" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::sibling plugin directory name bad name is not a plugin name"* && ! -e "$COPIES/bad name" ]]; then
  ok "refuses a sibling whose directory name is not a plugin name"
else
  fail "bad sibling name: rc=$rc out='$out'"
fi

out="$(PLUGIN_COPY_ROOT=relative bash "$SCRIPT" "$PLUGINS/demo" 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::PLUGIN_COPY_ROOT must be an absolute path"* ]]; then
  ok "refuses a relative copy root"
else
  fail "relative root: rc=$rc out='$out'"
fi

test_harness::report
