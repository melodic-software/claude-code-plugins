# shellcheck shell=bash

: "${validator:?}" "${SCHEMA:?}"

accepts() {
  local out
  if out="$("$validator" --schemafile "$SCHEMA" "$2" 2>&1)"; then
    ok "$1 validates"
  else
    bad "$1 does not validate: $out"
  fi
}

rejects() {
  if "$validator" --schemafile "$SCHEMA" "$2" >/dev/null 2>&1; then
    bad "$1 validates"
  else
    ok "$1 is rejected"
  fi
}

accept_all() {
  local prefix="$1" suffix="$2" name files=()
  shift 2
  for name in "$@"; do files+=("$prefix$name$suffix"); done
  if "$validator" --schemafile "$SCHEMA" "${files[@]}" >/dev/null 2>&1; then
    for name in "$@"; do ok "$name validates"; done
  else
    for name in "$@"; do accepts "$name" "$prefix$name$suffix"; done
  fi
}

reject_all() {
  local prefix="$1" suffix="$2" name rejected files=()
  shift 2
  for name in "$@"; do files+=("$prefix$name$suffix"); done
  rejected="$("$validator" -o json --schemafile "$SCHEMA" "${files[@]}" 2>/dev/null |
    jq -r '(.errors[], .parse_errors[]).filename | split("[/\\\\]"; "") | last' | tr -d '\r')"
  for name in "$@"; do
    if grep -qxF -- "$name$suffix" <<<"$rejected"; then
      ok "$name is rejected"
    else
      rejects "$name" "$prefix$name$suffix"
    fi
  done
}
