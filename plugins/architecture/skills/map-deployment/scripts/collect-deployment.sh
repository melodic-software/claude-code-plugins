#!/usr/bin/env bash
# Exit: 0 = a record was written (including a refusal); 1 = bad path; 2 = usage.
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REDACT_AWK="${SCRIPT_DIR%/*/*/*}/lib/redact-connection.awk"
# shellcheck source=plugins/architecture/lib/github-remote.sh
source "${SCRIPT_DIR%/*/*/*}/lib/github-remote.sh"
# shellcheck source=plugins/architecture/lib/json-escape.sh
source "${SCRIPT_DIR%/*/*/*}/lib/json-escape.sh"
# shellcheck source=plugins/architecture/lib/record-layout.sh
source "${SCRIPT_DIR%/*/*/*}/lib/record-layout.sh"

usage() {
  cat <<'EOF'
Collect a per-environment deployment record from committed IaC.
Usage: collect-deployment.sh [--repo <path>] [--out <file>] [--generated-on <date>] [--live] [--containers <file>]
  --repo <path>          repository to read (tracked files only)
  --out <file>           where deployment.json is written (default stdout)
  --generated-on <date>  date recorded in the record
  --live                 accepted; no cloud API is called
  --containers <file>    containers.json to match placements against
Writes deployment.json, schema_version 1, one object per line.
Exit: 0 a record was written (including a refusal); 1 bad path; 2 usage.
EOF
}

die() {
  printf 'collect-deployment.sh: %s\n' "$1" >&2
  exit "$2"
}

repo="."
out_file=""
generated_on=""
live=0
containers_file=""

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
    --out)
      [[ $# -ge 2 ]] || die "--out needs a path" 2
      out_file="$2"
      shift 2
      ;;
    --generated-on)
      [[ $# -ge 2 ]] || die "--generated-on needs a value" 2
      generated_on="$2"
      shift 2
      ;;
    --live)
      live=1
      shift
      ;;
    --containers)
      [[ $# -ge 2 ]] || die "--containers needs a path" 2
      containers_file="$2"
      shift 2
      ;;
    *)
      die "unknown argument: $1" 2
      ;;
  esac
done

[[ -d "$repo" ]] || die "not a directory: $repo" 1
repo="$(cd "$repo" && pwd)" || die "unreadable: $repo" 1

if [[ -z "$generated_on" ]]; then
  generated_on="$(git -C "$repo" log -1 --format=%cs 2>/dev/null || true)"
  [[ -n "$generated_on" ]] || generated_on="unknown"
fi

subject="$(basename "$repo")"
remote="$(git -C "$repo" remote get-url origin 2>/dev/null || true)"
if name="$(github_repo_name "$remote")"; then
  subject="$name"
fi

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
TOOLS="$TMP/tools.jsonl"
ENVS="$TMP/envs.jsonl"
NODES="$TMP/nodes.jsonl"
PLACES="$TMP/places.jsonl"
EDGES="$TMP/edges.jsonl"
PARAMS="$TMP/params.jsonl"
DIFFS="$TMP/diffs.jsonl"
UNMAPPED="$TMP/unmapped.jsonl"
CATALOG="$TMP/catalog.jsonl"
SECTIONS=(tools "$TOOLS" environments "$ENVS" nodes "$NODES" placements "$PLACES" relationships "$EDGES"
  parameters "$PARAMS" diffs "$DIFFS" unmapped "$UNMAPPED" catalog "$CATALOG")
for ((i = 1; i < ${#SECTIONS[@]}; i += 2)); do
  : >"${SECTIONS[i]}"
done
ROW_READER=(awk -v places="$PLACES" -v edges="$EDGES" -v params="$PARAMS" -v nodes="$NODES" -v envs="$ENVS" -v diffs="$DIFFS" -v unmapped="$UNMAPPED"
  -f "$REDACT_AWK" -f "$SCRIPT_DIR/deployment-rows.awk" -f "$SCRIPT_DIR/deployment-diff.awk")

write_record() {
  local status="$1" reason="$2" body i comma=","
  body="$(
    {
      printf '{\n'
      printf '  "schema_version": 1,\n'
      printf '  "generated_on": "%s",\n' "$(json_escaped "$generated_on")"
      printf '  "subject": "%s",\n' "$(json_escaped "$subject")"
      printf '  "status": "%s",\n' "$(json_escaped "$status")"
      printf '  "reason": "%s",\n' "$(json_escaped "$reason")"
      for ((i = 0; i < ${#SECTIONS[@]}; i += 2)); do
        ((i + 2 < ${#SECTIONS[@]})) || comma=""
        sort "${SECTIONS[i + 1]}" | emit_lines "${SECTIONS[i]}" "$comma"
      done
      printf '}\n'
    }
  )"
  if [[ -n "$out_file" ]]; then
    mkdir -p "$(dirname "$out_file")"
    printf '%s' "$body" >"$out_file"
  else
    printf '%s' "$body"
  fi
}

refuse() {
  local file
  for file in "$ENVS" "$NODES" "$PLACES" "$EDGES" "$PARAMS" "$DIFFS" "$CATALOG"; do
    : >"$file"
  done
  [[ "$1" == no-mapped-container ]] || : >"$UNMAPPED"
  write_record refused "$1"
  exit 0
}

shipped=0
unshipped=0
seen_tools="|"
add_tool() {
  if [[ "$2" == yes ]]; then shipped=1; else unshipped=1; fi
  [[ "$seen_tools" != *"|$1|"* ]] || return 0
  seen_tools+="$1|"
  json_escape "$3"
  printf '{"name":"%s","shipped":"%s","evidence":"%s"}\n' "$1" "$2" "$JSON_ESC" >>"$TOOLS"
}

if [[ "$live" -eq 1 ]]; then
  add_tool live no "--live"
  refuse "live-state-requested"
fi

if ! git -C "$repo" rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  refuse "not-a-git-repository"
fi

if [[ -n "$containers_file" ]]; then
  if [[ ! -f "$containers_file" ]] || ! grep -q '"schema_version": 1' "$containers_file"; then
    add_tool containers no "$containers_file"
    refuse "containers-unreadable"
  fi
fi

: >"$TMP/compose.txt"
: >"$TMP/k8s.txt"
: >"$TMP/tf.txt"
: >"$TMP/azure.txt"
: >"$TMP/cfn.txt"
: >"$TMP/pulumi.txt"

is_compose() {
  case "$1" in
    compose.yml | compose.yaml | docker-compose.yml | docker-compose.yaml) return 0 ;;
    compose.*.yml | compose.*.yaml | docker-compose.*.yml | docker-compose.*.yaml) return 0 ;;
    *) return 1 ;;
  esac
}

pulumi_runtime() {
  awk -f - "$1" <<'AWK'
function unq(s) { gsub(/^["']|["']$/, "", s); return s }
function val(s) { sub(/[ \t]+#.*$/, "", s); return unq(trim(s)) }
function trim(s) { gsub(/^[ \t\r]+|[ \t\r]+$/, "", s); return s }
/^main:/ { extra = 1 }
/^runtime:[ \t]*(#.*)?$/ { blk = 1; next }
/^runtime:/ {
  v = $0; sub(/^runtime:[ \t]*/, "", v); blk = 0
  if (v ~ /^\{/) {
    if (v ~ /options/) extra = 1
    if (match(v, /name:[ \t]*["']?[A-Za-z0-9._+-]+/)) { rt = substr(v, RSTART, RLENGTH); sub(/name:[ \t]*["']?/, "", rt) }
  } else rt = val(v)
  next
}
blk && /^[ \t]+name:/ { v = $0; sub(/^[ \t]+name:[ \t]*/, "", v); rt = val(v); next }
blk && /^[ \t]+options:/ { extra = 1; next }
blk && /^[^ \t#]/ { blk = 0 }
END { rt = tolower(rt); if (rt !~ /^[a-z0-9._+-]+$/) rt = "unknown"; print (extra && rt == "yaml") ? "yaml-options" : rt }
AWK
}

is_cfn_template() {
  local file="$1"
  if grep -E -q '^[[:space:]]*"?AWSTemplateFormatVersion"?[[:space:]]*:' "$file"; then
    return 0
  fi
  case "$file" in
    *.json) grep -E -q '"Resources"[[:space:]]*:' "$file" ;;
    *) grep -E -q '^Resources[[:space:]]*:' "$file" ;;
  esac && grep -E -q '"?Type"?[[:space:]]*:[[:space:]]*"?AWS::[A-Za-z0-9]+::[A-Za-z0-9]+' "$file"
}

is_cfn_parameter_file() {
  grep -q '"ParameterKey"' "$1" && grep -q '"ParameterValue"' "$1" && return 0
  [[ "$(tr -d '[:space:]' <"$1" | head -c 15)" == '{"Parameters":{' ]] && ! grep -q '"Resources"' "$1"
}

git -C "$repo" ls-files >"$TMP/tracked.txt"
while IFS= read -r rel; do
  [[ "$rel" != *.json || ! -f "$repo/$rel" || -L "$repo/$rel" ]] || printf '%s\0' "$rel"
done <"$TMP/tracked.txt" |
  (cd "$repo" && xargs -0 grep -l -i -E -e 'deployment(Template|Parameters)|"Parameter(s|Key)"|AWSTemplateFormatVersion|AWS::' --) >"$TMP/json-marked.txt"

while IFS= read -r rel || [[ -n "$rel" ]]; do
  [[ -n "$rel" ]] || continue
  [[ -f "$repo/$rel" && ! -L "$repo/$rel" ]] || continue
  base="${rel##*/}"
  [[ "$rel" != -* ]] || base=""
  case "$base" in
    deployment.json | deployment.md | deployment.dsl) continue ;;
    *) ;;
  esac
  case "$rel" in
    .github/* | */.github/* | .gitlab/* | */.gitlab/* | .circleci/* | */.circleci/* | .azuredevops/* | .buildkite/* | .forgejo/* | .gitea/*) continue ;;
    *) ;;
  esac
  if is_compose "$base"; then
    printf '%s\n' "$rel" >>"$TMP/compose.txt"
    add_tool compose yes "$rel"
    continue
  fi
  case "$base" in
    Chart.yaml | Chart.yml)
      add_tool helm no "$rel"
      continue
      ;;
    Pulumi.yaml | Pulumi.yml)
      runtime="$(pulumi_runtime "$repo/$rel")"
      if [[ "$runtime" == yaml ]]; then
        printf '%s\n' "$rel" >>"$TMP/pulumi.txt"
        add_tool pulumi-yaml yes "$rel"
        if grep -q 'kubernetes:helm\.sh/' "$repo/$rel"; then
          add_tool helm no "$rel (kubernetes:helm.sh)"
        fi
      else
        add_tool pulumi no "$rel (runtime $runtime)"
      fi
      continue
      ;;
    Pulumi.*.yaml | Pulumi.*.yml)
      printf '%s\n' "$rel" >>"$TMP/pulumi.txt"
      continue
      ;;
    kustomization.yaml | kustomization.yml)
      add_tool kustomize no "$rel"
      continue
      ;;
    *.bicep | *.bicepparam)
      printf '%s\n' "$rel" >>"$TMP/azure.txt"
      add_tool bicep yes "$rel"
      continue
      ;;
    *.tf | *.tfvars | *.tf.json | *.tfvars.json)
      printf '%s\n' "$rel" >>"$TMP/tf.txt"
      add_tool terraform yes "$rel"
      if grep -E -q '^[[:space:]]*resource[[:space:]]+"?helm_release"?[[:space:]]|"helm_release"[[:space:]]*:' \
        < <(awk 'BEGIN { RS = "\001" } { gsub(/\/\*([^*]|\*+[^*\/])*\*+\//, ""); print }' "$repo/$rel"); then
        add_tool helm no "$rel (helm_release)"
      fi
      continue
      ;;
    *.json)
      if grep -E -i -q '"[$]schema"[[:space:]]*:[[:space:]]*"[^"]*deployment(Template|Parameters)' "$repo/$rel"; then
        printf '%s\n' "$rel" >>"$TMP/azure.txt"
        if grep -E -i -q '"[$]schema"[[:space:]]*:[[:space:]]*"[^"]*deploymentTemplate' "$repo/$rel"; then
          add_tool arm yes "$rel"
        fi
        continue
      fi
      if is_cfn_parameter_file "$repo/$rel"; then
        printf '%s\n' "$rel" >>"$TMP/cfn.txt"
        continue
      fi
      ;;
    *) ;;
  esac
  if [[ "$base" == *.yml || "$base" == *.yaml || "$base" == *.json || "$base" == *.template ]] &&
    is_cfn_template "$repo/$rel"; then
    printf '%s\n' "$rel" >>"$TMP/cfn.txt"
    add_tool cloudformation yes "$rel"
    continue
  fi
  case "$rel" in
    *.yml | *.yaml)
      dir="${rel%/*}"
      chart="${dir%templates}"
      if [[ -n "$base" && "/$dir" == */templates && (-f "$repo/${chart}Chart.yaml" || -f "$repo/${chart}Chart.yml") ]]; then
        continue
      fi
      if grep -E -q '^kind:[[:space:]]*(Deployment|StatefulSet|DaemonSet|Service|Ingress|CronJob|Job)[[:space:]]*$' "$repo/$rel" &&
        grep -q '^apiVersion:' "$repo/$rel"; then
        printf '%s\n' "$rel" >>"$TMP/k8s.txt"
        add_tool kubernetes yes "$rel"
      fi
      ;;
    *) ;;
  esac
done < <(awk 'FILENAME == ARGV[1] { marked[$0] = 1; next } !/[.]json$/ || /[.]tf(vars)?[.]json$/ || ($0 in marked)' "$TMP/json-marked.txt" "$TMP/tracked.txt")

if [[ "$unshipped" -eq 1 ]]; then
  if [[ "$shipped" -eq 1 ]]; then
    refuse "partial-read"
  fi
  refuse "adapter-not-shipped"
fi

if [[ "$shipped" -eq 0 ]]; then
  refuse "no-declared-iac"
fi

env_of_compose() {
  local rel="$1" base dir
  base="$(basename "$rel")"
  base="${base%.yml}"
  base="${base%.yaml}"
  case "$base" in
    docker-compose.* | compose.*)
      printf '%s' "${base#*.}"
      ;;
    *)
      dir="$(dirname "$rel")"
      if [[ "$dir" == "." ]]; then
        printf 'default'
      else
        basename "$dir"
      fi
      ;;
  esac
}

in_dir() {
  local name="$2"
  while [[ "$name" == ./* ]]; do name="${name#./}"; done
  name="${name//\/.\//\/}"
  if [[ "$1" == "." ]]; then printf '%s' "$name"; else printf '%s/%s' "$1" "$name"; fi
}
: >"$TMP/compose-layers.txt"
while IFS= read -r dir || [[ -n "$dir" ]]; do
  files=()
  while IFS= read -r rel || [[ -n "$rel" ]]; do
    if [[ "$rel" == */* ]]; then parent="${rel%/*}"; else parent="."; fi
    [[ "$parent" == "$dir" ]] && files+=("$rel")
  done <"$TMP/compose.txt"
  layers=()
  envfile="$(in_dir "$dir" .env)"
  if [[ -f "$repo/$envfile" && ! -L "$repo/$envfile" ]] && git -C "$repo" ls-files --error-unmatch -- "$envfile" >/dev/null 2>&1; then
    listed="$(sed -n 's/^COMPOSE_FILE=//p' "$repo/$envfile" | tail -n 1 | tr -d "\"'\r")"
    sep="$(sed -n 's/^COMPOSE_PATH_SEPARATOR=//p' "$repo/$envfile" | tail -n 1 | tr -d "\"'\r")"
    if [[ -n "$listed" ]]; then
      IFS="${sep:-:}" read -r -a entries <<<"$listed"
      for entry in "${entries[@]}"; do
        layer="$(in_dir "$dir" "$entry")"
        grep -q -x -F -- "$layer" "$TMP/compose.txt" || refuse "compose-not-mergeable:$layer"
        layers+=("$layer")
      done
    fi
  fi
  if [[ ${#layers[@]} -eq 0 ]]; then
    for name in compose.yaml compose.yml docker-compose.yaml docker-compose.yml; do
      layer="$(in_dir "$dir" "$name")"
      grep -q -x -F -- "$layer" "$TMP/compose.txt" || continue
      layers+=("$layer")
      for ext in yaml yml; do
        layer="$(in_dir "$dir" "${name%%.y*}.override.$ext")"
        if grep -q -x -F -- "$layer" "$TMP/compose.txt"; then
          layers+=("$layer")
          break
        fi
      done
      break
    done
  fi
  if [[ ${#layers[@]} -gt 0 ]]; then
    for rel in "${files[@]}"; do
      grep -q -x -F -- "$rel" < <(printf '%s\n' "${layers[@]}") || refuse "compose-not-mergeable:$rel"
    done
    if [[ "$dir" == "." ]]; then layer_env=default; else layer_env="$(basename "$dir")"; fi
    for rel in "${layers[@]}"; do
      printf '%s\t%s\n' "$rel" "$layer_env" >>"$TMP/compose-layers.txt"
    done
  else
    for rel in "${files[@]}"; do
      [[ "$(basename "$rel")" == *override* ]] && refuse "compose-not-mergeable:$rel"
      printf '%s\t%s\n' "$rel" "$(env_of_compose "$rel")" >>"$TMP/compose-layers.txt"
    done
  fi
done < <(awk '{ if (sub(/\/[^\/]*$/, "")) print; else print "." }' "$TMP/compose.txt" | sort -u)

if [[ -s "$TMP/compose-layers.txt" ]]; then
  : >"$TMP/compose-replay.txt"
  while IFS=$'\t' read -r rel env_name || [[ -n "$rel" ]]; do
    [[ -n "$rel" ]] || continue
    {
      printf '%s\n' "-- MAPDEP FILE $rel $env_name"
      cat "$repo/$rel"
      printf '\n'
    } >>"$TMP/compose-replay.txt"
  done <"$TMP/compose-layers.txt"
  if ! "${ROW_READER[@]}" -v tool=compose -v flag="$TMP/compose-flag" -f "$SCRIPT_DIR/compose-reader.awk" "$TMP/compose-replay.txt"; then
    refuse "compose-unreadable"
  fi
  if [[ -s "$TMP/compose-flag" ]]; then
    refuse "$(head -n 1 "$TMP/compose-flag")"
  fi
fi

if [[ -s "$TMP/k8s.txt" ]]; then
  : >"$TMP/k8s-replay.txt"
  while IFS= read -r rel || [[ -n "$rel" ]]; do
    [[ -n "$rel" ]] || continue
    {
      printf '%s\n' "-- MAPDEP FILE $rel"
      cat "$repo/$rel"
      printf '\n'
    } >>"$TMP/k8s-replay.txt"
  done <"$TMP/k8s.txt"
  "${ROW_READER[@]}" -v tool=kubernetes -v flag="$TMP/k8s-flag" -f "$SCRIPT_DIR/kubernetes-reader.awk" "$TMP/k8s-replay.txt"
  if [[ -s "$TMP/k8s-flag" ]]; then
    refuse "$(head -n 1 "$TMP/k8s-flag")"
  fi
fi

run_reader() {
  local list="$1" unreadable="$2" flag="$TMP/$2.flag" rel files=()
  shift 2
  while IFS= read -r rel || [[ -n "$rel" ]]; do
    files+=("./$rel")
  done <"$list"
  if ! (cd "$repo" && "${ROW_READER[@]}" -v flag="$flag" -f "$SCRIPT_DIR/reader-common.awk" "$@" "${files[@]}"); then
    refuse "$unreadable"
  fi
  if [[ -s "$flag" ]]; then
    refuse "$(head -n 1 "$flag")"
  fi
}

if [[ -s "$TMP/tf.txt" ]]; then
  run_reader "$TMP/tf.txt" terraform-unreadable -v tool=terraform -f "$SCRIPT_DIR/terraform-reader.awk"
fi

for az_tool in bicep arm; do
  grep -q "\"name\":\"$az_tool\"" "$TOOLS" || continue
  run_reader "$TMP/azure.txt" "$az_tool-unreadable" -v tool="$az_tool" -f "$SCRIPT_DIR/azure-reader.awk"
done
if grep -q '"name":"cloudformation"' "$TOOLS"; then
  run_reader "$TMP/cfn.txt" cloudformation-unreadable -v tool=cloudformation \
    -f "$SCRIPT_DIR/yaml-rows.awk" -f "$SCRIPT_DIR/cloudformation-reader.awk"
fi
if grep -q '"name":"pulumi-yaml"' "$TOOLS"; then
  run_reader "$TMP/pulumi.txt" pulumi-unreadable -v tool=pulumi-yaml \
    -f "$SCRIPT_DIR/yaml-rows.awk" -f "$SCRIPT_DIR/pulumi-reader.awk"
fi

if [[ ! -s "$PLACES" && -s "$UNMAPPED" ]]; then
  refuse "no-mapped-container"
fi

if [[ -n "$containers_file" ]]; then
  names="$(grep -E -o '"name"[[:space:]]*:[[:space:]]*"[^"]+"' "$containers_file" | sed -E 's/.*"name"[[:space:]]*:[[:space:]]*"([^"]+)"/\1/' | sort -u)"
  if [[ -z "$names" ]]; then
    add_tool containers no "$containers_file"
    refuse "containers-unreadable"
  fi
  while IFS= read -r cname || [[ -n "$cname" ]]; do
    [[ -n "$cname" ]] || continue
    placed="no"
    json_escape "$cname"
    if grep -F -q -e "\"container\":\"$JSON_ESC\"" -e "\"container\":\"$JSON_ESC@" "$PLACES"; then
      placed="yes"
    fi
    printf '{"catalog":"%s","placed":"%s"}\n' "$JSON_ESC" "$placed" >>"$CATALOG"
  done <<<"$names"
fi

for ((i = 1; i < ${#SECTIONS[@]}; i += 2)); do
  sort -u -o "${SECTIONS[i]}" "${SECTIONS[i]}"
done

write_record drawn ""
exit 0
