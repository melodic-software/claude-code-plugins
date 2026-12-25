# shellcheck shell=bash
# shellcheck disable=SC2034 # outside-limit: only the scripts that source this file read BASE_FILE_*

BASE_FILE_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/source-control/lib/gh.sh
[[ ! -f "$BASE_FILE_LIB_DIR/../lib/gh.sh" ]] || source "$BASE_FILE_LIB_DIR/../lib/gh.sh"
# shellcheck source=convention-key.sh
source "$BASE_FILE_LIB_DIR/convention-key.sh"
BASE_FILE_PATH="$CONVENTION_KEY_YAML_REL"

base_file_load() {
  local mode="$1" input response status
  BASE_FILE_STATE=failed BASE_FILE_DOC="" BASE_FILE_REASON=""
  input="$(mktemp)" || {
    BASE_FILE_REASON="no temporary file for the input"
    return 0
  }
  cat >"$input"
  if (($(tr -d '\000' <"$input" | wc -c) != $(wc -c <"$input"))); then
    rm -f "$input"
    BASE_FILE_REASON="the input holds a NUL byte"
    return 0
  fi
  response="$(cat "$input")"
  rm -f "$input"
  if [[ "$mode" == - ]]; then
    BASE_FILE_STATE=ok BASE_FILE_DOC="$response"
    return 0
  fi
  if [[ -z "$response" ]]; then
    BASE_FILE_REASON="the base read returned no response"
    return 0
  fi
  status="${response%%$'\n'*}"
  status="${status%$'\r'}"
  if [[ ! "$status" =~ ^HTTP/[0-9.]+\ ([0-9]{3}) ]]; then
    BASE_FILE_REASON="the base read returned no status line"
    return 0
  fi
  case "${BASH_REMATCH[1]}" in
    200)
      BASE_FILE_STATE=ok
      BASE_FILE_DOC="$(awk 'body { print; next } { sub(/\r$/, "") } $0 == "" { body = 1 }' <<<"$response")"
      ;;
    404) BASE_FILE_STATE=absent ;;
    *) BASE_FILE_REASON="the base read returned $status" ;;
  esac
}

base_file_load_remote_yaml() {
  local repo="$1" ref="${2:-}" path
  for path in "$CONVENTION_KEY_YAML_REL" "$CONVENTION_KEY_YAML_LEGACY_REL"; do
    BASE_FILE_PATH="$path"
    if [[ -n "$ref" ]]; then
      base_file_load --http-response < <(gh api -i -X GET "repos/$repo/contents/$path" -f ref="$ref" -H "Accept: application/vnd.github.raw" 2>/dev/null)
    else
      base_file_load --http-response < <(gh api -i -H "Accept: application/vnd.github.raw" "repos/$repo/contents/$path" 2>/dev/null)
    fi
    [[ "$BASE_FILE_STATE" == absent ]] || return 0
  done
  BASE_FILE_PATH="$CONVENTION_KEY_YAML_REL"
}

base_file_read_remote_yaml_key() {
  local repo="$1" key="$2" ref="${3:-}"
  BASE_FILE_VALUE="" BASE_FILE_HAS=0
  base_file_load_remote_yaml "$repo" "$ref"
  [[ "$BASE_FILE_STATE" == ok ]] || return 0
  local saved_path="$BASE_FILE_PATH"
  base_file_read_key - "$key" <<<"$BASE_FILE_DOC"
  BASE_FILE_PATH="$saved_path"
}

base_file_records() {
  BASE_FILE_RECORDS=""
  if ! BASE_FILE_RECORDS="$(LC_ALL=C awk -f "$BASE_FILE_LIB_DIR/yaml-subset.awk" <<<"$BASE_FILE_DOC")"; then
    BASE_FILE_STATE=failed
    BASE_FILE_REASON="${BASE_FILE_PATH:-$CONVENTION_KEY_YAML_REL} does not parse: $(awk -F '\t' '$1 == "error" { print "line " $2 ": " $3 }' <<<"$BASE_FILE_RECORDS")"
    return 1
  fi
}

base_file_list_check() {
  local key="$1" q="[\"']?" items=-1 keys records
  BASE_FILE_BLOCK=$(LC_ALL=C awk -v key="$key" -v q="$q" '
    { sub(/\r$/, "") }
    NR == 1 { sub(/^\357\273\277/, "") }
    /^[ \t]*(#.*)?$/ { if (inside) print; next }
    !based { match($0, /^[ \t]*/); base = substr($0, 1, RLENGTH); based = 1 }
    substr($0, 1, length(base)) == base { $0 = substr($0, length(base) + 1) }
    $0 ~ "^" q key q "[ \t]*:" { inside = 1; next }
    inside && /^[^ \t#-]/ { inside = 0 }
    inside' <<<"$BASE_FILE_DOC")
  records=$(awk -F '\t' -v key="$key" 'index($1, key ".") == 1 { n++ } END { print n + 0 }' <<<"$BASE_FILE_RECORDS")
  while IFS=$'\t' read -r k _; do
    [[ "$k" == "$key".* ]] || continue
    k="${k#"$key".}"
    k="${k%%.*}"
    [[ "$k" =~ ^[0-9]+$ ]] || continue
    ((k <= items)) || items=$k
  done <<<"$BASE_FILE_RECORDS"
  if (($(grep -cE '^[[:space:]]*-([[:space:]]|$)' <<<"$BASE_FILE_BLOCK") != items + 1)); then
    BASE_FILE_REASON="$key holds an empty item"
    return 1
  fi
  keys=$(grep -cE "^[[:space:]]*(-[[:space:]]+)?${q}[A-Za-z0-9_.-]+${q}[[:space:]]*:([[:space:]]|\$)" <<<"$BASE_FILE_BLOCK")
  if ((keys != records)); then
    BASE_FILE_REASON="$key item has a key with no value"
    return 1
  fi
}

base_file_items() {
  local key="$1" name="$2" extra="${3:-$2}" q="[\"']?" seen=$'\n' k v rest idx sub top
  BASE_FILE_REASON="" BASE_FILE_MAX=-1
  unset BASE_FILE_ITEM
  declare -gA BASE_FILE_ITEM=()
  if (($(grep -cE "^[[:space:]]*${q}${key}${q}[[:space:]]*:" <<<"$BASE_FILE_DOC") > 1)); then
    BASE_FILE_REASON="$key appears more than once"
    return 1
  fi
  base_file_records || return 1
  while IFS=$'\t' read -r k v; do
    case "$k" in "$key" | "$key".*) ;; *) continue ;; esac
    rest="${k#"$key".}"
    idx="${rest%%.*}"
    sub="${rest#"$idx".}"
    top="${sub%%.*}"
    if [[ "$k" == "$key" ]]; then
      BASE_FILE_REASON="$key is not a list"
    elif [[ ! "$idx" =~ ^[0-9]+$ ]]; then
      BASE_FILE_REASON="$key is a mapping, not a list"
    elif [[ "$rest" == "$idx" || "$top" =~ ^[0-9]+$ ]]; then
      BASE_FILE_REASON="$key item $idx is not a {$name, enabled} mapping"
    elif [[ "$top" != "$name" && "$top" != enabled && "$top" != "$extra" ]]; then
      BASE_FILE_REASON="$key item $idx has an unknown key '$top'"
    elif [[ "$sub" != "$top" ]]; then
      BASE_FILE_REASON="$key item $idx's $top is not a single value"
    elif [[ "$seen" == *$'\n'"$k"$'\n'* ]]; then
      BASE_FILE_REASON="$key item $idx repeats a key"
    fi
    [[ -z "$BASE_FILE_REASON" ]] || return 1
    seen+="$k"$'\n'
    BASE_FILE_ITEM["$idx.$sub"]="$v"
    ((idx <= BASE_FILE_MAX)) || BASE_FILE_MAX=$idx
  done <<<"$BASE_FILE_RECORDS"
  base_file_list_check "$key"
}

base_file_read_key() {
  local mode="$1" key="$2" k v
  BASE_FILE_VALUE="" BASE_FILE_HAS=0
  base_file_load "$mode"
  [[ "$BASE_FILE_STATE" == ok ]] || return 0
  base_file_records || return 0
  while IFS=$'\t' read -r k v; do
    case "$k" in
      "$key") BASE_FILE_VALUE="$v" BASE_FILE_HAS=1 ;;
      "$key".*)
        BASE_FILE_VALUE="(not a single value)" BASE_FILE_HAS=1
        return 0
        ;;
      *) ;;
    esac
  done <<<"$BASE_FILE_RECORDS"
}
