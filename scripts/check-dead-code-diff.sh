#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
# shellcheck source=lib/gate-entry.sh
. "$SCRIPT_DIR/lib/gate-entry.sh" || exit 2

usage() {
  cat >&2 <<'EOF'
usage: check-dead-code-diff.sh [--base <ref>] [--root <dir>] [--require-tools] [-h | --help]
EOF
}
usage_error() {
  usage
  exit 2
}

root="$(cd "$SCRIPT_DIR/.." && pwd)" || exit 2
base="${DIFF_BASE:-}"
require_tools=0
[[ "${CI:-}" == "true" ]] && require_tools=1

while (($#)); do
  case "$1" in
    --base)
      (($# >= 2 && ${#2} > 0)) || usage_error
      base="$2"
      shift 2
      ;;
    --base=*)
      base="${1#--base=}"
      [[ -n "$base" ]] || usage_error
      shift
      ;;
    --root)
      (($# >= 2 && ${#2} > 0)) || usage_error
      root="$2"
      shift 2
      ;;
    --root=*)
      root="${1#--root=}"
      [[ -n "$root" ]] || usage_error
      shift
      ;;
    --require-tools)
      require_tools=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "check-dead-code-diff: unknown argument: $1" >&2
      usage_error
      ;;
  esac
done

if [[ -z "$base" ]]; then
  echo "::notice::No diff base, so dead-code-diff has no range to check."
  exit 0
fi

cd "$root" || exit 2
gate_entry::require_base "$base" "check-dead-code-diff: base ref '$base' does not resolve to a commit."

declare -a py_files=()
declare -a js_files=()

is_excluded_path() {
  case "$1" in
    */tests/* | tests/* | */test/* | test/* | */evals/* | evals/* | */fixtures/* | fixtures/* | node_modules/* | */node_modules/*)
      return 0
      ;;
    *.test.* | *_test.py | *_test.js | *_test.mjs | *_test.cjs | *_test.ts | *.fixtures.* | *.min.js | *.iife.js)
      return 0
      ;;
    *) ;;
  esac
  local base_name="${1##*/}"
  case "$base_name" in
    test_*.py) return 0 ;;
    *) return 1 ;;
  esac
}

while IFS= read -r -d '' rel; do
  [[ -n "$rel" && -f "$root/$rel" && ! -L "$root/$rel" ]] || continue
  is_excluded_path "$rel" && continue
  case "$rel" in
    *.py) py_files+=("$rel") ;;
    *.js | *.mjs | *.cjs | *.ts | *.tsx | *.jsx) js_files+=("$rel") ;;
    *) ;;
  esac
done < <(git -C "$root" diff --name-only --diff-filter=ACMRT -z "$base...HEAD" 2>/dev/null)

if ((${#py_files[@]} == 0 && ${#js_files[@]} == 0)); then
  echo "dead-code-diff: 0 changed JS/TS or Python production file(s) since $base."
  exit 0
fi

rc=0

if ((${#py_files[@]} > 0)); then
  if [[ "${CI:-}" == "true" ]]; then
    echo "dead-code-diff (vulture): skipped in CI (PR Run Checks enforces repo-wide vulture)."
  else
    vulture_bin="${VULTURE_BIN:-}"
    if [[ -n "$vulture_bin" ]]; then
      [[ -x "$vulture_bin" ]] || vulture_bin=""
    else
      vulture_bin="$(command -v vulture 2>/dev/null || true)"
    fi
    if [[ -z "$vulture_bin" ]]; then
      if ((require_tools)); then
        echo "check-dead-code-diff: vulture is required but not installed (changed Python files: ${#py_files[@]})." >&2
        exit 2
      fi
      echo "::notice::vulture not installed; skipping diff-scoped Python dead-code check for ${#py_files[@]} file(s)."
    else
      vulture_out=""
      vulture_rc=0
      vulture_out="$(cd "$root" && "$vulture_bin" --min-confidence 80 "${py_files[@]}" 2>&1)" || vulture_rc=$?
      if ((vulture_rc != 0)); then
        printf '%s\n' "$vulture_out" >&2
        rc=1
      else
        echo "dead-code-diff (vulture): ${#py_files[@]} Python file(s) checked, 0 findings."
      fi
    fi
  fi
fi

if ((${#js_files[@]} > 0)); then
  knip_bin="${KNIP_BIN:-}"
  if [[ -n "$knip_bin" ]]; then
    [[ -x "$knip_bin" ]] || knip_bin=""
  elif [[ -x "$root/scripts/ci-deps/node_modules/.bin/knip" ]]; then
    knip_bin="$root/scripts/ci-deps/node_modules/.bin/knip"
  elif [[ -x "$root/node_modules/.bin/knip" ]]; then
    knip_bin="$root/node_modules/.bin/knip"
  else
    knip_bin="$(command -v knip 2>/dev/null || true)"
  fi
  if [[ -z "$knip_bin" ]]; then
    if ((require_tools)); then
      echo "check-dead-code-diff: knip is required but not installed (changed JS/TS files: ${#js_files[@]})." >&2
      exit 2
    fi
    echo "::notice::knip not installed; skipping diff-scoped JS/TS dead-code check for ${#js_files[@]} file(s)."
  elif ! command -v jq >/dev/null 2>&1; then
    echo "check-dead-code-diff: jq is required to filter knip JSON output." >&2
    exit 2
  else
    knip_err="$(mktemp)" || exit 2
    trap 'rm -f "$knip_err"' EXIT
    knip_out=""
    knip_rc=0
    knip_out="$(cd "$root" && "$knip_bin" --no-progress --reporter json 2>"$knip_err")" || knip_rc=$?
    if [[ -z "$knip_out" ]]; then
      if ((knip_rc != 0)); then
        cat "$knip_err" >&2
        rc=1
      else
        echo "dead-code-diff (knip): ${#js_files[@]} JS/TS file(s) checked, 0 findings."
      fi
    elif ! jq -e 'type == "object"' >/dev/null 2>&1 <<<"$knip_out"; then
      printf '%s\n' "$knip_out" >&2
      cat "$knip_err" >&2
      rc=1
    else
      changed_json="$(printf '%s\n' "${js_files[@]}" | jq -R . | jq -s .)"
      declare -A added_js=()
      while IFS= read -r -d '' added_rel; do
        [[ -n "$added_rel" ]] && added_js["$added_rel"]=1
      done < <(git -C "$root" diff --name-only --diff-filter=A -z "$base...HEAD" 2>/dev/null)
      # shellcheck disable=SC2016 # jq program variables, not shell expansion
      raw_findings="$(jq -r --argjson changed "$changed_json" '
        ($changed | map({(.): true}) | add // {}) as $set |
        ((.files // [])[] | select($set[.]) | "file\t\(.)\t"),
        ((.issues // [])[] | select($set[.file]) | .file as $f |
          ((.exports // [])[] | "export\t\($f)\t\(.name // .)"),
          ((.types // [])[] | "type\t\($f)\t\(.name // .)"),
          ((.duplicates // [])[] | "duplicate\t\($f)\t\(. | tostring)"))
      ' <<<"$knip_out")"
      findings=""
      base_file=""
      while IFS=$'\t' read -r kind file sym; do
        [[ -n "$kind" ]] || continue
        if [[ "$kind" == "file" ]]; then
          [[ -n "${added_js[$file]:-}" ]] && findings+="${file}: unused file"$'\n'
          continue
        fi
        if [[ -n "${added_js[$file]:-}" || "$kind" == "duplicate" ]]; then
          findings+="${file}: unused ${kind} ${sym}"$'\n'
          continue
        fi
        if [[ "$file" != "$base_file" ]]; then
          base_file="$file"
          base_src="$(git -C "$root" show "$base:$file" 2>/dev/null | awk '
            /^[ \t]*export([ \t]+type)?[ \t]*[{]/ { in_list = 1 }
            /[}]/ { in_list = 0 }
            { printf "%s%s", $0, (in_list ? " " : "\n") }' || true)"
        fi
        if ! grep -qE "(^|[^A-Za-z0-9_\$])export([[:space:]].*)?[^A-Za-z0-9_\$]${sym//\$/\\\$}([^A-Za-z0-9_\$]|\$)" <<<"$base_src"; then
          findings+="${file}: unused ${kind} ${sym}"$'\n'
        fi
      done <<<"$raw_findings"
      if [[ -n "$findings" ]]; then
        printf '%s' "$findings" >&2
        rc=1
      else
        echo "dead-code-diff (knip): ${#js_files[@]} JS/TS file(s) checked, 0 findings."
      fi
    fi
  fi
fi

gate_entry::finish "$rc"
