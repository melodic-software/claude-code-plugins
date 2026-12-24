#!/usr/bin/env bash
# test-scope: .github/scripts/plugin-eval/copy-plugin.sh plugins/evals/skills/validate/scripts/validate-cases.py scripts/assemble-plugins.sh scripts/plugin-bundles/*
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SCRIPT="$ROOT/.github/scripts/plugin-eval/copy-plugin.sh"

# shellcheck source=scripts/lib/test-harness.sh
. "$ROOT/scripts/lib/test-harness.sh"

TMP_ROOT="$(mktemp -d)" || exit 2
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
_up3="$(printf '%0.s../' {1..3})"
_up4="$(printf '%0.s../' {1..4})"
pair '["../..", "'"${_up3}"'partner"]'
printf 'Hi.\n' >"$PLUGINS/solo/evals/alone/prompt.md"
printf 'Hi.\n' >"$PLUGINS/demo/evals-deterministic/alone/prompt.md"
COPIES="$TMP_ROOT/copies"
copy() {
  rm -rf "$COPIES"
  out="$(PLUGIN_COPY_ROOT="$COPIES" bash "$SCRIPT" "$@" 2>&1)"
  rc=$?
}
copies() {
  local path names=()
  for path in "$COPIES"/*; do
    if [[ -e "$path" || -L "$path" ]]; then names+=("${path##*/}"); fi
  done
  printf '%s' "${names[*]}"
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

mkdir -p "$PLUGINS/evals/.claude-plugin" "$PLUGINS/evals/evals/pair"
printf '{"name":"evals"}\n' >"$PLUGINS/evals/.claude-plugin/plugin.json"
printf 'schema_version: "1.1"\nname: pair\nplugins: ["../..", "%s"]\n' "${_up3}partner" >"$PLUGINS/evals/evals/pair/case.yaml"
copy "$PLUGINS/evals" evals
if [[ $rc -eq 0 && "$out" == "$COPIES/evals-plugin" && -f "$COPIES/evals-plugin/evals/pair/case.yaml" && ! -e "$COPIES/evals" &&
  "$(cat "$COPIES/evals-plugin.name")" == evals && "$(cat "$COPIES/evals-plugin.siblings")" == partner && -d "$COPIES/partner" ]]; then
  ok "a plugin directory named evals is copied under a name an eval run can read, with its own name and siblings beside the copy"
else
  fail "plugin named evals: rc=$rc out='$out' copies='$(copies)'"
fi

pair '["../..", "'"${_up3}"'evals"]'
copy "$PLUGINS/demo" evals
if [[ $rc -eq 0 && "$(copies)" == "demo demo.siblings evals" && "$(cat "$COPIES/demo.siblings")" == evals ]]; then
  ok "a sibling named evals keeps its directory name, which the case's plugins entry names"
else
  fail "sibling named evals: rc=$rc out='$out' copies='$(copies)'"
fi

ln -s partner "$PLUGINS/alias"
mkdir -p "$PLUGINS/bad name/.claude-plugin" "$PLUGINS/demo.checkout/.claude-plugin" "$PLUGINS/linked-file/.claude-plugin" \
  "$PLUGINS/linked-dir" "$TMP_ROOT/outside/.claude-plugin"
printf '{"name":"bad"}\n' >"$PLUGINS/bad name/.claude-plugin/plugin.json"
printf '{"name":"demo-checkout"}\n' >"$PLUGINS/demo.checkout/.claude-plugin/plugin.json"
printf '{"name":"outside"}\n' >"$TMP_ROOT/outside/.claude-plugin/plugin.json"
ln -s ../partner/.claude-plugin "$PLUGINS/linked-dir/.claude-plugin"
ln -s "$TMP_ROOT/outside/.claude-plugin/plugin.json" "$PLUGINS/linked-file/.claude-plugin/plugin.json"
ln -s "$PLUGINS" "$PLUGINS/demo/evals/pair/hop"
for entry in "${_up3}alias" "$PLUGINS/partner" "${_up4}plugins/partner" "${_up3}bad name" "${_up3}demo.checkout" \
  "${_up3}linked-dir" "${_up3}linked-file" "hop/${_up4}partner"; do
  pair "[\"../..\", \"$entry\"]"
  copy "$PLUGINS/demo" evals
  if [[ $rc -eq 0 && "$(copies)" == demo ]]; then
    ok "stages no sibling for $entry, which the validator also fails"
  else
    fail "unstageable entry $entry: rc=$rc out='$out' copies='$(copies)'"
  fi
done
rm "$PLUGINS/demo/evals/pair/hop"

mkdir -p "$PLUGINS/framed/.claude-plugin" "$PLUGINS/framed/evals/c" "$PLUGINS/framed/x/.claude-plugin"
printf '{"name":"framed"}\n' >"$PLUGINS/framed/.claude-plugin/plugin.json"
printf '{"name":"suite"}\n' >"$PLUGINS/framed/evals/plugin.json"
printf '{"name":"x"}\n' >"$PLUGINS/framed/x/.claude-plugin/plugin.json"
printf 'schema_version: "1.1"\nname: c\nplugins: ["../../x"]\n' >"$PLUGINS/framed/evals/c/case.yaml"
ln -s "$TMP_ROOT/outside" "$PLUGINS/x"
copy "$PLUGINS/framed" evals
if [[ $rc -eq 0 && "$(copies)" == framed ]]; then
  ok "a suite holding its own plugin.json stages no sibling, so nothing beside the plugin is copied"
else
  fail "suite with its own manifest: rc=$rc out='$out' copies='$(copies)'"
fi

STUB="$TMP_ROOT/stub"
mkdir -p "$STUB/.github/scripts/plugin-eval" "$STUB/plugins/evals/skills/validate/scripts"
cp "$SCRIPT" "$STUB/.github/scripts/plugin-eval/copy-plugin.sh"
REAL="$(cd -P "$PLUGINS" && pwd -P)"
for listed in "$REAL/bad name" "$REAL/demo/x" "$TMP_ROOT/outside"; do
  printf 'def sibling_plugins(eval_dir):\n    return ["%s"]\n' "$listed" >"$STUB/plugins/evals/skills/validate/scripts/validate-cases.py"
  rm -rf "$COPIES"
  out="$(PLUGIN_COPY_ROOT="$COPIES" bash "$STUB/.github/scripts/plugin-eval/copy-plugin.sh" "$PLUGINS/demo" evals 2>&1)"
  rc=$?
  if [[ $rc -ne 0 && "$out" == *"::error::$listed is not a plugin directory beside $PLUGINS/demo"* && "$(copies)" == demo ]]; then
    ok "refuses a listed sibling at $listed, which is not a plain name beside the plugin"
  else
    fail "listed sibling $listed: rc=$rc out='$out'"
  fi
done

pair '["../..", "'"${_up3}"'partner"]'
copy "$PLUGINS/demo"
if [[ $rc -eq 0 && "$out" == "$COPIES/demo" && "$(copies)" == demo ]]; then
  ok "a call that names no staged suite copies the plugin and no sibling"
else
  fail "no suite: rc=$rc out='$out' copies='$(copies)'"
fi

out="$(PLUGIN_COPY_ROOT=relative bash "$SCRIPT" "$PLUGINS/demo" evals 2>&1)"
rc=$?
if [[ $rc -ne 0 && "$out" == *"::error::PLUGIN_COPY_ROOT must be an absolute path"* ]]; then
  ok "refuses a relative copy root"
else
  fail "relative root: rc=$rc out='$out'"
fi

BREPO="$TMP_ROOT/bundle-repo"
mkdir -p "$BREPO/scripts" "$BREPO/lib" "$BREPO/plugins/demo/.claude-plugin" "$BREPO/plugins/demo/evals"
printf '{"name":"demo","version":"1.0.0"}\n' >"$BREPO/plugins/demo/.claude-plugin/plugin.json"
printf 'canonical-helper-v1\n' >"$BREPO/lib/helper.sh"
printf 'lib/helper.sh plugins/demo/lib/helper.sh\n' >"$BREPO/scripts/plugin-bundles.txt"
git init -q -b main "$BREPO"
git -C "$BREPO" add -A
git -C "$BREPO" -c user.name=t -c user.email=t@example.invalid -c commit.gpgsign=false commit -q -m init --no-verify
printf 'untracked-suite-marker\n' >"$BREPO/plugins/demo/evals/staged.txt"

rm -rf "$COPIES"
out="$(PLUGIN_COPY_ROOT="$COPIES" bash "$SCRIPT" "$BREPO/plugins/demo" 2>&1)"
rc=$?
leftovers="$(find "$BREPO/.dist" -maxdepth 1 -name 'eval-copy.*' 2>/dev/null || true)"
if [[ $rc -eq 0 && "$out" == "$COPIES/demo" &&
  "$(cat "$COPIES/demo/lib/helper.sh" 2>/dev/null)" == "canonical-helper-v1" &&
  "$(cat "$COPIES/demo/evals/staged.txt" 2>/dev/null)" == "untracked-suite-marker" &&
  -z "$leftovers" ]]; then
  ok "assembles bundled canonicals into copy, preserves untracked staged files, and cleans up .dist/eval-copy.*"
else
  fail "bundle assembly copy: rc=$rc out='$out' helper='$(cat "$COPIES/demo/lib/helper.sh" 2>/dev/null)' staged='$(cat "$COPIES/demo/evals/staged.txt" 2>/dev/null)' leftovers='$leftovers'"
fi

printf 'lib/missing.sh plugins/demo/lib/missing.sh\n' >"$BREPO/scripts/plugin-bundles.txt"
rm -rf "$COPIES"
out="$(PLUGIN_COPY_ROOT="$COPIES" bash "$SCRIPT" "$BREPO/plugins/demo" 2>&1)"
rc=$?
leftovers="$(find "$BREPO/.dist" -maxdepth 1 -name 'eval-copy.*' 2>/dev/null || true)"
if [[ $rc -ne 0 && "$out" == *"::error::assemble-plugins.sh failed for demo:"* && -z "$leftovers" ]]; then
  ok "fails loudly with ::error:: and cleans up when a bundled canonical is missing"
else
  fail "missing canonical copy: rc=$rc out='$out' leftovers='$leftovers'"
fi

test_harness::report
