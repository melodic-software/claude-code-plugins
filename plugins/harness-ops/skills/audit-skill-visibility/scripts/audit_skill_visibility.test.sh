#!/usr/bin/env bash
# test-scope: plugins/harness-ops/skills/audit-skill-visibility/scripts/test_audit_skill_visibility.py plugins/harness-ops/skills/audit-skill-visibility/scripts/test_audit_skill_visibility_results.py plugins/harness-ops/skills/audit-skill-visibility/scripts/test_claude_state_file.py plugins/harness-ops/skills/audit-skill-visibility/tests/fixtures/*
set -euo pipefail
shopt -s inherit_errexit

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/harness-ops/lib/python-probe.sh
source "${SCRIPT_DIR%/*/*/*}/lib/python-probe.sh"

ENGINE="$SCRIPT_DIR/audit_skill_visibility.py"
FLOOR=""
python_probe::floor_to FLOOR "$ENGINE"
if [[ -z "$FLOOR" ]]; then
  echo "FAIL: could not parse MIN_PYTHON from $ENGINE" >&2
  exit 1
fi

PYTHON=""
python_probe::interpreter_to PYTHON
if [[ -z "$PYTHON" ]]; then
  echo "SKIP: Python ${FLOOR}+ not found" >&2
  exit 0
fi

FLOOR_MET=""
python_probe::floor_met_to FLOOR_MET "$PYTHON" "$FLOOR"
if [[ -z "$FLOOR_MET" ]]; then
  echo "SKIP: Python ${FLOOR}+ required" >&2
  exit 0
fi

if [[ "${CI_SKIP_PYTHON_UNIT:-}" != "1" ]]; then
  (cd "$SCRIPT_DIR" && "$PYTHON" -m unittest -v test_audit_skill_visibility test_audit_skill_visibility_results test_claude_state_file)
fi

FIXTURE="$SCRIPT_DIR/../tests/fixtures/fleet-basic.json"
OUT="$("$PYTHON" "$ENGINE" --fixture "$FIXTURE" --render json)"
COUNTS="$(printf '%s' "$OUT" | "$PYTHON" -c 'import json,sys; s=json.load(sys.stdin)["skills"]; print(len(s), sum(1 for r in s if r["observation"]["value"]=="not-observable"))')"
read -r TOTAL UNOBS <<<"$COUNTS"
if [[ "$TOTAL" != "$UNOBS" ]]; then
  echo "FAIL: fresh-install fixture resolved $UNOBS/$TOTAL rows not-observable; expected all" >&2
  exit 1
fi
echo "ok: fresh-install fixture withheld every cold verdict ($UNOBS/$TOTAL)"

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
mkdir -p "$WORK/repo/plugins/alpha/skills/one" "$WORK/repo/.claude-plugin" "$WORK/cfg"

host_path() { cygpath -m "$1" 2>/dev/null || printf '%s' "$1"; }
REPO="$(host_path "$WORK/repo")"
CFG="$(host_path "$WORK/cfg")"

printf -- '---\nname: one\ndescription: "does a thing"\n---\n' \
  >"$WORK/repo/plugins/alpha/skills/one/SKILL.md"
printf '{"plugins":[{"name":"alpha","source":"./plugins/alpha"}]}\n' \
  >"$WORK/repo/.claude-plugin/marketplace.json"
printf '{"mkt":{"source":{"source":"directory","path":"%s"},"installLocation":"%s"}}\n' \
  "$REPO" "$REPO" >"$WORK/cfg/known_marketplaces.json"
printf '{"version":2,"plugins":{"alpha@mkt":[{"scope":"project","version":"1.0.0","installPath":"/nowhere","projectPath":"%s"},{"scope":"user","version":"2.0.0","installPath":"/nowhere-else"}]}}\n' \
  "$REPO" >"$WORK/cfg/installed_plugins.json"

INST="$(CLAUDE_CONFIG_DIR="$CFG" CLAUDE_PROJECT_DIR="$REPO" "$PYTHON" "$ENGINE" --installed "$CFG" --render json)"
read -r ENTRIES PLUGINS SKILLS <<EOF
$(printf '%s' "$INST" | "$PYTHON" -c 'import json,sys; m=json.load(sys.stdin); f=m["fleet"]; print(f["manifest_entries"], f["plugins_resolved"], len(m["skills"]))')
EOF
if [[ "$ENTRIES" != "2" || "$PLUGINS" != "1" || "$SKILLS" != "1" ]]; then
  echo "FAIL: --installed gave entries=$ENTRIES plugins=$PLUGINS skills=$SKILLS; expected 2/1/1" >&2
  exit 1
fi
echo "ok: --installed collapsed $ENTRIES install records to $PLUGINS plugin ($SKILLS skill)"
