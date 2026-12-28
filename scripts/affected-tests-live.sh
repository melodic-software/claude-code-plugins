#!/usr/bin/env bash
set -uo pipefail

SELF_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "$SELF_DIR/.." && pwd)"
# shellcheck source=lib/test-harness.sh
. "$SELF_DIR/lib/test-harness.sh"
# shellcheck source=lib/plugin-bundle-manifests.sh
. "$SELF_DIR/lib/plugin-bundle-manifests.sh" || exit 2
cd "$REPO_ROOT" || exit 1

has_line() { [[ $'\n'$1$'\n' == *$'\n'"$2"$'\n'* ]]; }

declare -A PROBE_OUT=() PROBE_ERR=() PROBE_RC=()

prefetch() {
  local dir list i=0 n p rc
  dir="$(mktemp -d "${TMPDIR:-/tmp}/affected-tests-live.XXXXXX")" || return 0
  list="$dir/probes.list"
  : >"$list"
  for p in "$@"; do
    [[ -n "$p" ]] || continue
    printf '%d:%s\n' "$i" "$p" >>"$list"
    i=$((i + 1))
  done
  if ((i > 0)) && bash scripts/affected-tests.sh --each-from "$list" --each-out "$dir" 2>/dev/null; then
    n=0
    for p in "$@"; do
      [[ -n "$p" ]] || continue
      if [[ -f "$dir/$n.out" ]]; then
        PROBE_OUT["$p"]="$(cat "$dir/$n.out")"
        PROBE_ERR["$p"]="$(cat "$dir/$n.err")"
        if grep -q '^UNMAPPED:' "$dir/$n.err" 2>/dev/null; then
          rc=1
        else
          rc=0
        fi
        PROBE_RC["$p"]="$rc"
      fi
      n=$((n + 1))
    done
  fi
  rm -rf -- "${dir:?}"
}

select_for() {
  if [[ $# -eq 1 && -n "$1" && -n "${PROBE_RC[$1]+set}" ]]; then
    out="${PROBE_OUT[$1]}" RC="${PROBE_RC[$1]}"
    return
  fi
  out="$(bash scripts/affected-tests.sh "$@" 2>/dev/null)"
  RC=$?
}

standards_src=lib/references/standards.md
manifest=scripts/sync-shared-copies.sh
manifest_rc=0
manifest_out="$(bash "$manifest" --print-manifest)" || manifest_rc=$?
bundle_manifest_out=""
if [[ -f scripts/assemble-plugins.sh ]] && { plugin_bundle_manifests::exists || [[ -f scripts/shared-copies.txt ]]; }; then
  bundle_manifest_out="$(bash scripts/assemble-plugins.sh --print-manifest)" || manifest_rc=$?
fi
hook_src=$(node -p 'require("./package.json").imports["#lib/hook-git.sh"].slice(2)')
for src in "$hook_src" lib/parse-concern-value.sh "$standards_src"; do
  derived="$(bash scripts/affected-tests.sh --print-fanout "$src" 2>/dev/null | sort)"
  expected="$({
    printf '%s\n' "$manifest_out" | awk -F '\t' -v s="$src" '$1=="src"{on=($2==s)} on && $1=="copy" && $2!=""{print $2}' | while IFS= read -r pat; do
      if [[ -e "$pat" ]]; then
        printf '%s\n' "$pat"
      else
        for m in $pat; do [[ -e "$m" ]] && printf '%s\n' "$m"; done
      fi
    done
    printf '%s\n' "$bundle_manifest_out" | awk -F '\t' -v s="$src" '$1=="src"{on=($2==s)} on && $1=="copy" && $2!=""{print $2}' | while IFS= read -r pat; do
      if [[ -e "$pat" ]]; then
        printf '%s\n' "$pat"
      elif [[ "$pat" != *[\*\?\[]* && "$pat" == plugins/*/* ]]; then
        pdir="${pat#plugins/}"
        [[ -d "plugins/${pdir%%/*}" ]] && printf '%s\n' "$pat"
      fi
    done
  } | sort -u)"
  if [[ -n "$derived" && "$derived" == "$expected" ]]; then
    ok "live derivation for $src matches manifests ($(printf '%s\n' "$derived" | wc -l | tr -d ' ') copies)"
  else
    fail "live derivation drifted for $src: derived=[$derived] expected=[$expected]"
  fi
done

live_missing=0
for manifest in "$REPO_ROOT"/scripts/sync-*.sh; do
  [[ "$manifest" == *.test.sh ]] && continue
  live_out="$manifest_out" live_rc=$manifest_rc
  if [[ "$manifest" != "$REPO_ROOT/scripts/sync-shared-copies.sh" ]]; then
    live_rc=0
    live_out="$(bash "$manifest" --print-manifest)" || live_rc=$?
  fi
  if ((live_rc != 0)); then
    fail "live $manifest --print-manifest exited non-zero"
    live_missing=1
    continue
  fi
  if [[ $'\n'$live_out != *$'\n'src$'\t'* ]]; then
    if [[ "$manifest" == "$REPO_ROOT/scripts/sync-shared-copies.sh" && -z "$live_out" && $'\n'$bundle_manifest_out == *$'\n'src$'\t'* ]]; then
      continue
    fi
    fail "live $manifest --print-manifest did not emit a src line"
    live_missing=1
  fi
done
if [[ "$live_missing" -eq 0 ]]; then
  ok "every live scripts/sync-*.sh implements --print-manifest"
fi

absent_yaml=.github/unreferenced-$$-$RANDOM.yaml

body_probes=('plugins/github/skills/advise/S*.md|plugins/github/github.test.sh'
  'plugins/planning/skills/interview/S*.md|plugins/planning/tests/interview-defenses.test.sh')
s_session=plugins/planning/shared/tests/test_session.py
s_dims=plugins/work-items/tests/set-dimensions.test.sh
gh_adapter=plugins/work-items/tools/work-item-tracker/adapters/github
tracker_lib=plugins/work-items/tools/work-item-tracker/lib
pl_fix=plugins/planning/shared/tests/fixtures
chart=plugins/formal-verification/skills/chart/scripts
read_pairs=(
  "$s_session|plugins/planning/shared/schema/event.schema.json"
  "$s_session|plugins/planning/shared/schema/question-shape.schema.json"
  "$s_session|plugins/planning/surface/schema/event.schema.json"
  "$s_session|plugins/planning/surface/schema/ops.schema.json"
  "$s_session|plugins/planning/surface/schema/responses.schema.json"
  "$s_session|plugins/planning/surface/schema/visual.schema.json"
  "$s_dims|$gh_adapter/capabilities.json"
  "$s_dims|$gh_adapter/common.sh"
  "$s_dims|$gh_adapter/set-fields.sh"
  "$s_dims|$tracker_lib/id.sh"
  "$s_dims|$tracker_lib/lease.sh"
  "plugins/python-format/hooks/python-format.test.sh|lib/git-hooks/install.mjs"
  "plugins/python-format/hooks/python-format.test.sh|lib/git-hooks/common.mjs"
  "plugins/python-format/hooks/python-format.test.sh|lib/git-hooks/manifest.mjs"
  "plugins/python-format/hooks/python-format.test.sh|lib/git-hooks/retirement.mjs"
  "plugins/python-format/hooks/python-format.test.sh|lib/git-hooks/detection.mjs"
  "plugins/python-format/hooks/python-format.test.sh|lib/git-hooks/dispatcher.mjs"
  "plugins/python-format/hooks/python-format.test.sh|lib/git-hooks/remote.mjs"
  "plugins/python-format/hooks/python-format.test.sh|lib/git-hooks/machine.mjs"
  "plugins/python-format/hooks/python-format.test.sh|lib/git-hooks/refresh.mjs"
  "plugins/python-format/hooks/python-format.test.sh|lib/prerequisites.mjs"
  "plugins/python-format/hooks/python-format.test.sh|lib/prerequisites-manifest.mjs"
  "plugins/code-metrics/skills/audit/scripts/audit-complexity.test.sh|lib/yaml_subset.py"
  "plugins/instruction-placement/git-hooks/index-check.test.sh|plugins/instruction-placement/.claude-plugin/plugin.json"
  "lib/view-settings.test.sh|plugins/architecture/.claude-plugin/plugin.json"
  "scripts/check-data-root.test.sh|plugins/architecture/.claude-plugin/plugin.json"
  "$chart/test/cli.test.ts|$chart/statechart"
  "$chart/test/cli.test.ts|$chart/statechart.ts"
  "$chart/test/cli.test.ts|$chart/backends/cfg.ts"
  ".github/capabilities/upstream-drift/run-drift.test.ts|.github/capabilities/upstream-drift/run-drift-file.ts"
)
for fixture in events-v1 invalid-device-scope-on-prototype invalid-reaction-agree \
  invalid-recommendation-on-choice state-full state-v7-live wire-heartbeat wire-presence; do
  read_pairs+=("$s_session|$pl_fix/$fixture.json")
done

co_located_hook="$(git ls-files 'plugins/eol-normalizer/hooks/eol-normalizer.s*')"
probes=(shared-files.json "$standards_src" "$absent_yaml"
  plugins/source-control/skills/babysit-prs/scripts/babysit_lease.py
  "$co_located_hook"
  plugins/disk-hygiene/lib/hook_telemetry.py)
for probe in "${body_probes[@]}"; do probes+=("$(git ls-files "${probe%%|*}")"); done
for pair in "${read_pairs[@]}"; do probes+=("${pair#*|}"); done
prefetch "${probes[@]}"

select_for shared-files.json
if [[ "$RC" -eq 0 && "$out" != *.shared-files/* ]] &&
  has_line "$out" lib/hook-git.test.sh &&
  has_line "$out" plugins/guardrails/hooks/block-no-verify.test.sh &&
  has_line "$out" plugins/source-control/hooks/worktree-add-containment-gate.test.sh; then
  ok "live shared-lib change reaches suites in more than one carrying plugin"
else
  fail "live shared-files fan-out (rc=$RC): $out"
fi

select_for "$standards_src"
if [[ "$RC" -eq 0 ]] &&
  has_line "$out" plugins/planning/tests/standards-binding.test.sh &&
  has_line "$out" plugins/review/tests/standards-binding.test.sh; then
  ok "a structural basename that is also a sync src still fans out"
else
  fail "standards-contract fan-out (rc=$RC): $out"
fi

select_for "$absent_yaml"
reported="${PROBE_ERR[$absent_yaml]-$(bash scripts/affected-tests.sh --explain "$absent_yaml" 2>&1 >/dev/null)}"
if [[ "$RC" -eq 0 && -z "$out" && "$reported" == "no-suite: $absent_yaml "* ]]; then
  ok ".github YAML stays a recorded no-suite class via .github/*: $absent_yaml"
else
  fail ".github YAML should be a recorded no-suite class, and scripts/affected-tests.sh reported '$reported' with suites '$out' (rc=$RC) for the made-up path $absent_yaml. Fix: keep the .github/* line in scripts/affected-tests-no-suite.txt, and select no suite for a .github YAML that no code names. Not a fix: creating or listing that one path."
fi

select_for plugins/source-control/skills/babysit-prs/scripts/babysit_lease.py
if [[ "$RC" -eq 0 ]] &&
  has_line "$out" plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_lease.py; then
  ok "live: a .py whose only suite sits in tests/ maps to that suite"
else
  fail "live tests/ subdirectory suite (rc=$RC): $out"
fi

select_for "$co_located_hook"
count="$(printf '%s\n' "$out" | grep -c '.')"
if [[ "$RC" -eq 0 ]] && has_line "$out" plugins/eol-normalizer/hooks/eol-normalizer.test.sh && [[ "$count" -lt 10 ]]; then
  ok "live co-located change selects a narrow set ($count suites)"
else
  fail "live co-located selection too wide or wrong (rc=$RC, count=$count): $out"
fi

select_for plugins/disk-hygiene/lib/hook_telemetry.py
if [[ "$RC" -eq 0 ]] && has_line "$out" plugins/disk-hygiene/lib/test_hook_telemetry.py; then
  ok "live: a .py beside its test_<stem>.py is no longer UNMAPPED"
else
  fail "live python co-located selection (rc=$RC): $out"
fi

live_ref="$(git ls-files 'plugins/autonomy/reference/*.md' | head -n 1)"
if [[ -z "$live_ref" ]]; then
  fail "LIVE R7: no tracked plugins/autonomy/reference/*.md to probe"
else
  out="$(bash scripts/affected-tests.sh --explain "$live_ref" 2>&1)"
  RC=$?
  if [[ "$RC" -eq 0 && "$out" == *"select: scripts/validate-plugin-contracts.test.sh  (path class:"* ]]; then
    ok "LIVE R7: $live_ref selects the plugin-contract suite through R7"
  else
    fail "LIVE R7: $live_ref did not select the plugin-contract suite through R7 (rc=$RC): $out"
  fi
fi

for probe in "${body_probes[@]}"; do
  body="$(git ls-files "${probe%%|*}")"
  select_for "$body"
  if [[ -n "$body" && "$RC" -eq 0 ]] && has_line "$out" "${probe#*|}"; then
    ok "LIVE: $body selects ${probe#*|}"
  else
    fail "LIVE: '$body' did not select ${probe#*|} (rc=$RC): $out"
  fi
done

for pair in "${read_pairs[@]}"; do
  suite="${pair%%|*}" file="${pair#*|}"
  select_for "$file"
  if [[ -e "$file" && "$RC" -eq 0 ]] && has_line "$out" "$suite"; then
    ok "LIVE: $file selects $suite"
  else
    fail "LIVE: $file did not select $suite (rc=$RC): $out"
  fi
done

test_harness::report
