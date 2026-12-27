#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "${BASH_SOURCE[0]%/*}" && pwd)"
PLUGIN_ROOT="${CLAUDE_PLUGIN_ROOT:-$(cd "$SCRIPT_DIR/../../.." && pwd)}"
SCRIPTS="$PLUGIN_ROOT/scripts"

usage() {
  cat <<'EOF'
/code-metrics:setup check: inspect and verify, write nothing.

  setup-check.sh [--repo-root <dir>] [--home <dir>] [--user-file <f>]

--user-file takes the config_file userConfig option's value, the file that
holds the userConfig layer; empty or unsubstituted means unset.

Prints a PASS/FAIL/WARN/INFO table: the interpreter, each configuration
layer (present or absent; parseable in the YAML subset; the team file's
tracked-file guard), the resolved references with the layer that supplied each,
every collector adapter (a probe, then one measure run on a bundled fixture:
PASS with the version and the measure, FAIL when the probe passes and the
measure does not run, WARN when no fixture can exercise it, or `missing`
with its install hint), and any resolver warnings. Exit 0 when no row is
FAIL, 1 when one is; 2 on a usage or environment error. Nothing is installed
and nothing is written outside a temporary directory.
EOF
}

need_value() {
  [[ $# -ge 2 ]] || {
    echo "setup-check.sh: $1 needs a value" >&2
    exit 2
  }
}

REPO_ROOT=""
DEFAULT_HOME="${HOME:-/}"
HOME_DIR="${CODE_METRICS_HOME:-$DEFAULT_HOME}"
USER_OPTION="${CODE_METRICS_USER_FILE:-}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo-root)
      need_value "$@"
      REPO_ROOT="$2"
      shift 2
      ;;
    --home)
      need_value "$@"
      HOME_DIR="$2"
      shift 2
      ;;
    --user-file)
      need_value "$@"
      USER_OPTION="$2"
      shift 2
      ;;
    --help | -h)
      usage
      exit 0
      ;;
    *)
      echo "setup-check.sh: unknown argument $1" >&2
      exit 2
      ;;
  esac
done
if [[ -z "$REPO_ROOT" ]]; then
  REPO_ROOT="$(git rev-parse --show-toplevel 2>/dev/null | tr -d '\r' || pwd)"
fi

FAILS=0
row() {
  [[ "$1" == "FAIL" ]] && FAILS=$((FAILS + 1))
  printf '%-4s  %-28s  %s\n' "$1" "$2" "$3"
}

# shellcheck source=plugins/code-metrics/scripts/python-resolve.sh
source "$SCRIPTS/python-resolve.sh"
if cm_resolve_python; then
  row PASS "python" "$("${PY[@]}" -I -c 'import sys; print("%d.%d.%d" % sys.version_info[:3])') (floor $CM_PYTHON_FLOOR) via ${CM_PY_NATIVE[*]}"
else
  row FAIL "python" "$CM_PYTHON_MISSING; required for every skill"
  printf '\n%d FAIL\n' "$FAILS"
  exit 1
fi

check_layer() {
  local name="$1" path="$2" tracked="$3" err
  if [[ ! -f "$path" ]]; then
    row INFO "layer $name" "absent ($path); the plugin runs on the layers that exist, or the bundled defaults"
    return
  fi
  if err="$("${PY[@]}" "$SCRIPTS/yaml_subset.py" "$path" 2>&1 >/dev/null)"; then
    row PASS "layer $name" "$path parses in the YAML subset"
  else
    row FAIL "layer $name" "$path is outside the YAML subset: ${err#*: }"
    return
  fi
  case "$tracked" in
    yes | no) ;;
    *) return 0 ;;
  esac
  git -C "$REPO_ROOT" rev-parse --is-inside-work-tree >/dev/null 2>&1 || return 0
  local rel ignore
  rel="${path#"$REPO_ROOT"/}"
  if [[ "$tracked" == "yes" ]]; then
    if ignore="$(git -C "$REPO_ROOT" check-ignore -v "$rel" 2>/dev/null)"; then
      row FAIL "layer $name tracked" "the team file is ignored by ${ignore%%:*}; a team layer must be committed to reach the team"
    elif git -C "$REPO_ROOT" ls-files --error-unmatch "$rel" >/dev/null 2>&1; then
      row PASS "layer $name tracked" "committed (git ls-files sees it)"
    else
      row WARN "layer $name tracked" "written but untracked: commit it to share with the team"
    fi
  elif git -C "$REPO_ROOT" check-ignore -q "$rel" 2>/dev/null; then
    row PASS "layer $name ignored" "the personal override is gitignored"
  else
    row WARN "layer $name ignored" "the personal override is NOT gitignored; recommended consumer .gitignore line: ${rel%/*}/**/*.local.* (the plugin never edits your .gitignore)"
  fi
}
personal_file="$REPO_ROOT/config/code-metrics.local.yaml"
[[ -f "$personal_file" ]] || personal_file="$REPO_ROOT/docs/conventions/code-metrics.local.yaml"
user_warn="$(mktemp)"
user_file="$("${PY[@]}" -I -c '
import importlib.util, sys
spec = importlib.util.spec_from_file_location("cm_resolve_config", sys.argv[1])
resolver = importlib.util.module_from_spec(spec)
spec.loader.exec_module(resolver)
warnings = []
print(resolver.user_file(sys.argv[2], sys.argv[3], warnings) or "")
for warning in warnings:
    print(warning, file=sys.stderr)
' "$SCRIPTS/resolve-config.py" "$USER_OPTION" "$HOME_DIR" 2>"$user_warn")"
if [[ -s "$user_warn" ]]; then
  row WARN "layer userConfig" "$(tr '\n' ' ' <"$user_warn")"
elif [[ -z "$user_file" ]]; then
  row INFO "layer userConfig" "unset: the config_file option names no file; set it in /config to keep your own settings for every repository"
else
  check_layer "userConfig" "$user_file" n/a
fi
rm -f "$user_warn"
team_file="$REPO_ROOT/config/code-metrics.yaml"
[[ -f "$team_file" ]] || team_file="$REPO_ROOT/docs/conventions/code-metrics.yaml"
retired_file="$REPO_ROOT/.claude/code-metrics.yaml"
if [[ -n "${CLAUDE_CONFIG_DIR:-}" && "$HOME_DIR" == "$DEFAULT_HOME" ]]; then
  user_claude_dir="$CLAUDE_CONFIG_DIR"
else
  user_claude_dir="$HOME_DIR/.claude"
fi
if [[ -f "$retired_file" && ! "$retired_file" -ef "${user_claude_dir%/}/code-metrics.yaml" ]]; then
  if [[ -f "$team_file" ]]; then
    row WARN "layer team location" "$retired_file is the retired team file and is not read; delete it"
  else
    row WARN "layer team location" "$retired_file is the retired team file and is not read; /code-metrics:setup apply moves its keys to $team_file"
  fi
fi
check_layer "team" "$team_file" yes
check_layer "local" "$personal_file" no

RESOLVED="$(mktemp)"
LIVE="$(mktemp -d)"
trap 'rm -rf "$RESOLVED" "$RESOLVED.err" "$LIVE"' EXIT
resolved_ok=0
org_rc=0
org_rows="$(bash "$PLUGIN_ROOT/reference/ecosystem-org-record.sh" --root "$REPO_ROOT" 2>/dev/null)" || org_rc=$?
if ((org_rc != 0 && org_rc != 3)); then
  org_note="$(bash "$PLUGIN_ROOT/reference/ecosystem-org-record.sh" --root "$REPO_ROOT" 2>&1 >/dev/null)"
  row WARN "ecosystem org records" "${org_note#ecosystem-org-record: }"
fi
"${PY[@]}" "$SCRIPTS/resolve-config.py" --ladder "$SCRIPTS/collector-ladder.tsv" --home "$HOME_DIR" --repo-root "$REPO_ROOT" --org-records "$org_rows" --user-file "$USER_OPTION" >"$RESOLVED" 2>"$RESOLVED.err" && resolved_ok=1
if [[ $resolved_ok -eq 1 ]] && "${PY[@]}" -I -c 'import json, sys; sys.exit(0 if "lanes" in json.load(open(sys.argv[1])) else 1)' "$RESOLVED"; then
  row WARN "key lanes" "a config layer sets the retired top-level lanes key, which is not read; rename it to languages"
fi

ecos=()
languages=()
auto_ecos=()
if [[ -f "$REPO_ROOT/automation.json" ]]; then
  if ! auto_rows="$("${PY[@]}" -I -c '
import json, sys
try:
    data = json.load(open(sys.argv[1], encoding="utf-8"))
except (OSError, ValueError) as error:
    print(error)
    sys.exit(1)
ecos = (data.get("conventions") or {}) if isinstance(data, dict) else None
ecos = ecos.get("ecosystems") if isinstance(ecos, dict) else None
if isinstance(ecos, dict):
    for k in sorted(ecos):
        print(k)
' "$REPO_ROOT/automation.json")"; then
    row FAIL "ecosystem automation.json" "does not parse, so none of its conventions.ecosystems records is read: $auto_rows"
    auto_rows=""
  fi
  while IFS= read -r language; do
    [[ -n "$language" ]] || continue
    auto_ecos+=("$language")
  done <<<"$auto_rows"
fi
for eco in "$REPO_ROOT"/docs/conventions/ecosystems/*.yaml "$REPO_ROOT"/.claude/ecosystems/*.yaml; do
  [[ -f "$eco" && "$eco" != *.org.yaml ]] || continue
  language="${eco##*/}"
  language="${language%.yaml}"
  if [[ ${#auto_ecos[@]} -gt 0 ]] && grep -qxF -- "$language" <<<"$auto_rows"; then
    row WARN "ecosystem ${eco#"$REPO_ROOT"/}" "is not read: automation.json#conventions.ecosystems.$language takes its place; delete it"
    continue
  fi
  if [[ "$eco" == "$REPO_ROOT/.claude/ecosystems/"* && -f "$REPO_ROOT/docs/conventions/ecosystems/${eco##*/}" ]]; then
    row WARN "ecosystem .claude/ecosystems/${eco##*/}" "is not read: docs/conventions/ecosystems/${eco##*/} takes its place; delete it"
    continue
  fi
  language="${language%.local}"
  ecos+=("$eco")
  languages+=("$language")
done
while IFS=$'\t' read -r language eco _; do
  [[ -n "$language" ]] || continue
  ecos+=("$eco")
  languages+=("$language")
done <<<"$org_rows"
statuses=()
if [[ ${#auto_ecos[@]} -gt 0 ]]; then
  resolved_doc=""
  [[ $resolved_ok -eq 1 ]] && resolved_doc="$RESOLVED"
  mapfile -t auto_statuses < <("${PY[@]}" -I -c '
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("cm_resolve_config", sys.argv[1])
resolver = importlib.util.module_from_spec(spec)
spec.loader.exec_module(resolver)
languages = (json.load(open(sys.argv[2])).get("languages") or {}) if sys.argv[2] else None
for language in sys.argv[3:]:
    if not resolver.LANGUAGE_ID.fullmatch(language):
        print("invalid")
    elif languages is None:
        print("unknown")
    else:
        print("listed" if language in languages else "unlisted")
' "$SCRIPTS/resolve-config.py" "$resolved_doc" "${auto_ecos[@]}")
  for i in "${!auto_ecos[@]}"; do
    language="${auto_ecos[$i]}"
    case "${auto_statuses[$i]:-unknown}" in
      invalid)
        row WARN "ecosystem automation.json#$language" "parses, but its key gives language id $language, which is not lowercase kebab-case, so no language can read it"
        ;;
      listed)
        row PASS "ecosystem automation.json#$language" "parses; its globs and enabled key are honored for language detection"
        ;;
      unlisted)
        row WARN "ecosystem automation.json#$language" "parses, but no layer lists language $language under languages, so it is not used for language detection; add a languages.$language entry to a layer to use it"
        ;;
      *)
        row WARN "ecosystem automation.json#$language" "parses; whether language $language reads it is unknown because the configuration did not resolve (see the config row)"
        ;;
    esac
  done
fi
if [[ ${#ecos[@]} -gt 0 ]]; then
  resolved_doc=""
  [[ $resolved_ok -eq 1 ]] && resolved_doc="$RESOLVED"
  mapfile -t statuses < <("${PY[@]}" -I -c '
import importlib.util, json, sys
spec = importlib.util.spec_from_file_location("cm_resolve_config", sys.argv[1])
resolver = importlib.util.module_from_spec(spec)
spec.loader.exec_module(resolver)
languages = (json.load(open(sys.argv[2])).get("languages") or {}) if sys.argv[2] else None
for language in sys.argv[3:]:
    if not resolver.LANGUAGE_ID.fullmatch(language):
        print("invalid")
    elif languages is None:
        print("unknown")
    else:
        print("listed" if language in languages else "unlisted")
' "$SCRIPTS/resolve-config.py" "$resolved_doc" "${languages[@]}")
fi

for i in "${!ecos[@]}"; do
  eco="${ecos[$i]}"
  language="${languages[$i]}"
  if ! err="$("${PY[@]}" "$SCRIPTS/yaml_subset.py" "$eco" 2>&1 >/dev/null)"; then
    row FAIL "ecosystem ${eco##*/}" "outside the YAML subset: ${err#*: }"
    continue
  fi
  case "${statuses[$i]:-unknown}" in
    invalid)
      row WARN "ecosystem ${eco##*/}" "parses, but its file name gives language id $language, which is not lowercase kebab-case, so no language can read it; rename the file to a lowercase kebab-case language id to use it"
      ;;
    listed)
      row PASS "ecosystem ${eco##*/}" "parses; its globs and enabled key are honored for language detection"
      ;;
    unlisted)
      [[ "$eco" != *.org.yaml ]] || continue
      row WARN "ecosystem ${eco##*/}" "parses, but no layer lists language $language under languages, so it is not used for language detection; add a languages.$language entry to a layer to use it"
      ;;
    *)
      row WARN "ecosystem ${eco##*/}" "parses; whether language $language reads it is unknown because the configuration did not resolve (see the config row)"
      ;;
  esac
done

if [[ $resolved_ok -eq 1 ]]; then
  while IFS=$'\t' read -r measure reference provenance layer; do
    row INFO "reference $measure" "$reference (layer: $layer) $provenance"
  done < <("${PY[@]}" -I -c '
import json, sys
d = json.load(open(sys.argv[1]))
for t in d["thresholds"]:
    p = d["_provenance"].get(t["config_key"], {})
    v = p.get("value")
    print("\t".join([t["measure"], "null" if v is None else str(v), t.get("provenance", ""), p.get("layer", "bundled default")]))
' "$RESOLVED")
  while IFS= read -r warning; do
    [[ -n "$warning" ]] && row WARN "config" "${warning#resolve-config.py: warning: }"
  done <"$RESOLVED.err"
else
  row FAIL "config" "$(tr '\n' ' ' <"$RESOLVED.err")"
fi

FIXTURES="$SCRIPTS/fixtures/sources"
PROJECT_BOUND=" eslint-complexity sonarjs type-coverage "

fixture_files() {
  if [[ "$2" == duplication ]]; then
    [[ "$1" == bash ]] && echo "cluster/alpha/shared/shared-utils.sh cluster/beta/shared/shared-utils.sh"
    return 0
  fi
  case "$1" in
    typescript) echo cm-sample.ts ;;
    python) echo cm_sample.py ;;
    bash) echo cm-sample.sh ;;
    go) echo cm-sample.go ;;
    dotnet) echo CmSample.cs ;;
    other) echo cm-notes.md ;;
    *) ;;
  esac
}

check_collector() {
  local name="$1" adapter="$2" version="$3" language measure files="" first_language="" first_measure=""
  while IFS=$'\t' read -r language measure; do
    [[ -n "$first_language" ]] || {
      first_language="$language"
      first_measure="$measure"
    }
    files="$(fixture_files "$language" "$measure")"
    [[ -n "$files" ]] && break
  done < <(awk -F'\t' -v t="$name" '!/^#/ && $3 == t { print $1 "\t" $2 }' "$SCRIPTS/collector-ladder.tsv")
  if [[ -z "$first_language" ]]; then
    row PASS "collector $name" "$version"
    return
  fi
  if [[ "$PROJECT_BOUND" == *" $name "* ]]; then
    row WARN "collector $name" "$version; probe only: needs the project's configuration, which a bundled fixture cannot supply"
    return
  fi
  if [[ -z "$files" ]]; then
    row WARN "collector $name" "$version; probe only: no bundled fixture for $first_language/$first_measure"
    return
  fi
  local -a fx
  read -ra fx <<<"$files"
  local work="$LIVE/$name" search="$PATH" f rc rows err on="${fx[0]}"
  [[ "${CODE_METRICS_REPOSITORY_TOOLS:-}" == 1 ]] && search+=":$PWD/node_modules/.bin"
  [[ ${#fx[@]} -gt 1 ]] && on+=" +$((${#fx[@]} - 1))"
  mkdir -p "$work"
  for f in "${fx[@]}"; do
    mkdir -p "$work/$(dirname "$f")"
    cp "$FIXTURES/$f" "$work/$f"
  done
  (cd "$work" && PATH="$search" "${PY[@]}" "$adapter" collect "$language" "$measure" "${fx[@]}" >"$LIVE/$name.out" 2>"$LIVE/$name.err")
  rc=$?
  rows="$(grep -c '^{' "$LIVE/$name.out" || true)"
  err="$(head -n 1 "$LIVE/$name.err" | tr -d '\r')"
  if [[ $rc -eq 4 ]]; then
    row WARN "collector $name" "$version; probe only: ${err:-the tool cannot run on a lone fixture}"
  elif [[ $rc -eq 0 && "$rows" -gt 0 ]]; then
    row PASS "collector $name" "$version; measured $measure on $on"
  elif [[ $rc -eq 0 ]]; then
    row FAIL "collector $name" "$version; probe passed but collect $language $measure on $on returned no rows${err:+: $err}"
  else
    row FAIL "collector $name" "$version; probe passed but collect $language $measure on $on failed (exit $rc)${err:+: $err}"
  fi
}

for adapter in "$SCRIPTS"/collectors/*.py; do
  name="${adapter##*/}"
  name="${name%.py}"
  [[ "$name" == test_* || "$name" == adapter_paths ]] && continue
  if version="$("${PY[@]}" "$adapter" probe 2>/dev/null)"; then
    check_collector "$name" "$adapter" "$version"
  else
    hint="$("${PY[@]}" "$adapter" install_hint 2>/dev/null || true)"
    row INFO "collector $name" "missing; ${hint:-no install hint} (optional: the language reports unavailable without it)"
  fi
done

printf '\n%d FAIL\n' "$FAILS"
[[ $FAILS -eq 0 ]]
