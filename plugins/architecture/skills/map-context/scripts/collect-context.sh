#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REDACT_AWK="${SCRIPT_DIR%/*/*/*}/lib/redact-connection.awk"
ASSIGN_AWK="${SCRIPT_DIR%/*/*/*}/lib/config-assignments.awk"
# shellcheck source=plugins/architecture/lib/family-records.sh
source "${SCRIPT_DIR%/*/*/*}/lib/family-records.sh"
# shellcheck source=plugins/architecture/lib/github-remote.sh
source "${SCRIPT_DIR%/*/*/*}/lib/github-remote.sh"
# shellcheck source=plugins/architecture/lib/redact-connection.sh
source "${SCRIPT_DIR%/*/*/*}/lib/redact-connection.sh"
# shellcheck source=plugins/architecture/lib/json-escape.sh
source "${SCRIPT_DIR%/*/*/*}/lib/json-escape.sh"

usage() {
  cat <<'EOF'
Collect a C4 system-context record from one repository's committed config.
Usage: collect-context.sh [--repo <path>] [--out <file>] [--focal <name>] [--actors <file>] [--generated-on <date>]
  --repo <path>          repository to read (tracked files only)
  --out <file>           where context.json is written (default stdout)
  --focal <name>         the focal system's name
  --actors <file>        operator-stated actors, one "name<TAB>description" per line
  --generated-on <date>  date recorded (default: HEAD commit date)
Writes context.json, schema_version 1, one object per line.
Exit: 0 a record was written; 1 the path is not a readable directory or --out cannot be written; 2 usage.
EOF
}

die() {
  printf 'collect-context.sh: %s\n' "$1" >&2
  exit "$2"
}

json_field() {
  json_escape "$2"
  printf ',"%s":"%s"' "$1" "$JSON_ESC"
}

repo=""
out_file=""
focal=""
actors_file=""
generated_on=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --repo)
      [[ $# -ge 2 ]] || die "--repo needs a path" 2
      repo="$2"
      shift 2
      ;;
    --repo=*)
      repo="${1#--repo=}"
      shift
      ;;
    --out)
      [[ $# -ge 2 ]] || die "--out needs a path" 2
      out_file="$2"
      shift 2
      ;;
    --out=*)
      out_file="${1#--out=}"
      shift
      ;;
    --focal)
      [[ $# -ge 2 ]] || die "--focal needs a name" 2
      focal="$2"
      shift 2
      ;;
    --focal=*)
      focal="${1#--focal=}"
      shift
      ;;
    --actors)
      [[ $# -ge 2 ]] || die "--actors needs a file" 2
      actors_file="$2"
      shift 2
      ;;
    --actors=*)
      actors_file="${1#--actors=}"
      shift
      ;;
    --generated-on)
      [[ $# -ge 2 ]] || die "--generated-on needs a date" 2
      generated_on="$2"
      shift 2
      ;;
    --generated-on=*)
      generated_on="${1#--generated-on=}"
      shift
      ;;
    *)
      die "unknown argument: $1" 2
      ;;
  esac
done

if [[ -z "$repo" ]]; then
  repo="$(git rev-parse --show-toplevel 2>/dev/null || true)"
  [[ -n "$repo" ]] || repo="$(pwd)"
fi
if [[ ! -d "$repo" ]]; then
  die "not a directory: $repo" 1
fi
root="$(cd -P "$repo" 2>/dev/null && pwd)" || die "unreadable: $repo" 1
[[ -n "$generated_on" ]] || generated_on="$(git -C "$root" log -1 --format=%cs 2>/dev/null || true)"
[[ -n "$generated_on" ]] || generated_on="unknown"

subject="$(basename "$root")"
origin="$(git -C "$root" remote get-url origin 2>/dev/null || true)"
if [[ -n "$origin" ]] && resolved="$(github_repo_name "$origin")"; then
  subject="$resolved"
fi
[[ -n "$focal" ]] || focal="$subject"

actors_abs=""
if [[ -n "$actors_file" ]]; then
  [[ -r "$actors_file" ]] || die "cannot read actors file: $actors_file" 1
  actors_abs="$(cd -P "$(dirname "$actors_file")" 2>/dev/null && pwd)/$(basename "$actors_file")"
fi

hits="$(mktemp)"
actor_body="$(mktemp)"
ext_body="$(mktemp)"
trap 'rm -f "$hits" "$actor_body" "$ext_body"' EXIT

if ! git -C "$root" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  die "not a git repository: $root" 1
fi

while IFS= read -r -d '' rel; do
  abs="$root/$rel"
  [[ -f "$abs" && ! -L "$abs" ]] || continue
  [[ -n "$actors_abs" && "$abs" == "$actors_abs" ]] && continue
  base="$(basename "$rel")"
  is_family_record "$base" && continue
  case "$base" in
    package.json | package-lock.json | npm-shrinkwrap.json)
      continue
      ;;
    *) ;;
  esac
  bytes="$(wc -c <"$abs" | tr -d ' ')"
  [[ "$bytes" -le 524288 ]] || continue
  mode=""
  if [[ "$base" == *.json ]]; then
    mode=json
  elif [[ "$base" == *.yml || "$base" == *.yaml ]]; then
    mode=yaml
  elif [[ "$base" == *.env || "$base" == .env* ]]; then
    mode="env"
  elif [[ "$base" == *.xml || "$base" == *.config ]]; then
    mode=xml
  elif [[ "$base" == *.tf || "$base" == *.tfvars || "$base" == *.bicep || "$base" == *.toml ]]; then
    mode=hcl
  elif [[ "$base" == *.properties || "$base" == *.ini || "$base" == *.conf ]]; then
    mode=ini
  else
    continue
  fi
  ASSIGN_MODE="$mode" awk -f "$REDACT_AWK" -f "$ASSIGN_AWK" "$abs" |
    awk -F'\t' -v rel="$rel" '
      function norm(s) {
        gsub(/\[[0-9]+\]/, "", s)
        gsub(/[^a-z0-9]/, "", s)
        return s
      }
      # A URL under a key that names an integration (BaseUrl, Endpoint, Host)
      # is an external system. A homepage, license, contact, bugs, docs or
      # OpenAPI servers URL describes the system itself or its documentation.
      function http_signal(key,    n, seg, leaf, parent) {
        gsub(/__/, ".", key)
        n = split(tolower(key), seg, ".")
        leaf = norm(seg[n])
        parent = (n > 1 ? norm(seg[n - 1]) : "")
        if (parent ~ /^(license|contact|servers|externaldocs|bugs|repository|homepage)$/) return 0
        if (leaf ~ /^(homepage|repository|repo|bugs|license|site|docs|documentation)(url|uri)$/) return 0
        return leaf ~ /(url|uri|endpoint|host|hostname|address|authority|server)s?$/
      }
      $1 != "" && $2 != "" && $4 != "" {
        kind = $1
        host = $2
        port = $3
        key = $4
        if (kind !~ /^(http|sql|storage|broker|authority|cache|mail)$/) next
        if (kind == "http" && !http_signal(key)) next
        if (host ~ /[^a-z0-9.-]/ || index(host, ".") == 0 || index(host, "..") > 0) next
        if (port != "" && port !~ /^[0-9]+$/) next
        printf "%s\034%s\034%s\034%s\034%s\n", kind, host, port, rel, key
      }
    ' >>"$hits"
done < <(git -C "$root" ls-files -z --cached)

LC_ALL=C sort -u -o "$hits" "$hits"

if [[ -n "$actors_file" ]]; then
  while IFS= read -r line || [[ -n "$line" ]]; do
    line="${line%$'\r'}"
    [[ -n "$line" && "$line" != \#* ]] || continue
    if redact_is_secret "" "$line"; then
      printf 'collect-context.sh: skipped an actor line that contained connection material\n' >&2
      continue
    fi
    name="${line%%$'\t'*}"
    if [[ "$line" == *$'\t'* ]]; then
      desc="${line#*$'\t'}"
    else
      desc=""
    fi
    [[ -n "$name" ]] || continue
    json_escape "$name"
    printf '{"name":"%s"' "$JSON_ESC"
    json_field description "$desc"
    printf ',"origin":"operator"}\n'
  done <"$actors_file" >"$actor_body"
  LC_ALL=C sort -u -o "$actor_body" "$actor_body"
fi

emit_lines() {
  local key="$1" file="$2" comma="$3"
  if [[ ! -s "$file" ]]; then
    printf '  "%s": []%s\n' "$key" "$comma"
    return
  fi
  printf '  "%s": [\n' "$key"
  awk '
    NF { lines[++n] = $0 }
    END {
      for (i = 1; i <= n; i++) printf "    %s%s\n", lines[i], (i < n ? "," : "")
    }
  ' "$file"
  printf '  ]%s\n' "$comma"
}

while IFS=$'\034' read -r kind host port file cfgkey; do
  [[ -n "$host" ]] || continue
  json_escape "$host"
  printf '{"host":"%s"' "$JSON_ESC"
  json_field kind "$kind"
  json_field port "$port"
  json_field file "$file"
  json_field key "$cfgkey"
  printf ',"origin":"derived"}\n'
done <"$hits" >"$ext_body"

record_body="$(
  json_escape "$generated_on"
  printf '{\n  "schema_version": 1,\n  "generated_on": "%s",\n' "$JSON_ESC"
  json_escape "$subject"
  printf '  "subject": "%s",\n' "$JSON_ESC"
  json_escape "$focal"
  printf '  "focal": {"name":"%s","origin":"derived"},\n' "$JSON_ESC"
  emit_lines actors "$actor_body" ","
  emit_lines externals "$ext_body" ""
  printf '}\n'
)"

if [[ -n "$out_file" ]]; then
  mkdir -p "$(dirname "$out_file")" 2>/dev/null
  printf '%s\n' "$record_body" >"$out_file" || die "cannot write --out file: $out_file" 1
else
  printf '%s\n' "$record_body"
fi

exit 0
