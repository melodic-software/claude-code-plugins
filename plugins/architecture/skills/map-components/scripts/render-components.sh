#!/usr/bin/env bash
# Artifact text keeps markdown backticks. They are literal, not substitutions.
# shellcheck disable=SC2016
set -uo pipefail

usage() {
  cat <<'EOF'
Render a C4 component view of one deployable from dependency-graph.json.
Usage: render-components.sh --graph <dependency-graph.json> --out <dir> [options]
  --graph <file>         dependency-graph.sh record (schema_version 1). Required.
  --out <dir>            directory the artifacts are written into. Required.
  --container <name>     deployable to chart: a node id, path, or unique name
  --group-by <strategy>  directory (default), namespace, or layer (needs --layers)
  --layers <a,b,c>       layering, outside to inside; a backward edge is marked a violation
  --dialect <name>       likec4, c4-plantuml, or none (default)
  --source <text>        provenance line (default dependency-graph.json)
  --node-threshold <N>   component count above which the view aggregates (default: record's, else 40)
  --root <dir>           charted repository; warns when the graph is older than HEAD
  --notes <file>         appended verbatim to components.md
The same graph and flags produce byte-identical files.
Exit: 0 written (including thin and unknown); 1 unreadable graph, wrong schema or layout, unknown
container, or missing output directory; 2 usage; 3 a container must be chosen (nothing written).
EOF
}

die() {
  printf 'render-components.sh: %s\n' "$1" >&2
  exit "$2"
}

graph=""
outdir=""
container=""
groupby="directory"
layers=""
dialect="none"
source_name="dependency-graph.json"
threshold=""
notes=""
root=""

value_noun() {
  case "$1" in
    --graph | --out | --notes) printf 'a path' ;;
    --container | --group-by | --layers | --dialect | --source) printf 'a value' ;;
    --node-threshold) printf 'a number' ;;
    --root) printf 'a directory' ;;
    *) ;;
  esac
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --*=*) flag="${1%%=*}" value="${1#*=}" used=1 ;;
    *) flag="$1" value="${2-}" used=2 ;;
  esac
  noun="$(value_noun "$flag")"
  [[ -n "$noun" ]] || die "unknown argument: $1" 2
  [[ "$used" -eq 1 || $# -ge 2 ]] || die "$flag needs $noun" 2
  case "$flag" in
    --graph) graph="$value" ;;
    --out) outdir="$value" ;;
    --container) container="$value" ;;
    --group-by) groupby="$value" ;;
    --layers) layers="$value" ;;
    --dialect) dialect="$value" ;;
    --source) source_name="$value" ;;
    --node-threshold) threshold="$value" ;;
    --root) root="$value" ;;
    --notes) notes="$value" ;;
    *) ;;
  esac
  shift "$used"
done

[[ -n "$graph" && -n "$outdir" ]] || {
  usage >&2
  exit 2
}
case "$dialect" in
  likec4 | c4-plantuml | none) ;;
  *) die "--dialect must be likec4, c4-plantuml, or none (diagram_dialect.system), got: $dialect" 2 ;;
esac
case "$groupby" in
  directory | namespace | layer) ;;
  *) die "unknown --group-by: $groupby (directory, namespace, or layer)" 2 ;;
esac
if [[ "$groupby" == "layer" && -z "$layers" ]]; then
  die "--group-by layer needs --layers (a declared layering convention)" 2
fi
case "$threshold" in
  *[!0-9]*) die "--node-threshold needs a whole number, got: $threshold" 2 ;;
  *) ;;
esac
[[ -r "$graph" ]] || die "cannot read graph: $graph" 1
[[ -d "$outdir" ]] || die "not a directory: $outdir" 1
[[ -z "$notes" || -r "$notes" ]] || die "cannot read notes: $notes" 1
grep -q '"schema_version"[[:space:]]*:[[:space:]]*1' "$graph" ||
  die "not a schema_version 1 record: $graph" 1
grep -q '^[[:space:]]*"result"[[:space:]]*:' "$graph" ||
  die "not a dependency-graph.sh record (no result key); regenerate it with /architecture:map-dependencies: $graph" 1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugins/architecture/lib/record-layout.sh
source "${SCRIPT_DIR%/*/*/*}/lib/record-layout.sh"
layout_problem="$(
  awk -f "$RECORD_OPEN_ARRAY_AWK" -f - "$graph" <<'AWK'
BEGIN {
  shape["nodes"] = "^[[:space:]]*[{]\"id\":"
  shape["edges"] = "^[[:space:]]*[{]\"from\":"
}
open != "" {
  if ($0 ~ /^[[:space:]]*\][[:space:]]*,?[[:space:]]*$/) { seen[open] = 1; open = ""; next }
  if ($0 !~ shape[open]) { problem = "line " NR " is not one " open " object"; exit }
  next
}
{
  open_array("nodes")
  if (problem == "" && open == "") open_array("edges")
  if (problem != "") exit
}
END {
  if (problem == "" && open != "") problem = "the " open " array never closes"
  if (problem == "" && !("nodes" in seen)) problem = "no nodes array was found"
  if (problem == "" && !("edges" in seen)) problem = "no edges array was found"
  print problem
}
AWK
)"
[[ -z "$layout_problem" ]] ||
  die "record is not in the one-object-per-line layout ($layout_problem); regenerate it: $graph" 1

if [[ -z "$threshold" ]]; then
  threshold="$(sed -n 's/^[[:space:]]*"node_threshold"[[:space:]]*:[[:space:]]*\([0-9][0-9]*\).*/\1/p' "$graph" | head -n 1)"
  [[ -n "$threshold" ]] || threshold=40
fi

record_string() {
  sed -n 's/^[[:space:]]*"'"$1"'"[[:space:]]*:[[:space:]]*"\([^"]*\)".*/\1/p' "$graph" | head -n 1
}
ecosystem="$(record_string ecosystem)"
message="$(record_string message)"
generated_on="$(record_string generated_on)"
[[ -n "$generated_on" ]] || generated_on="unknown"
[[ -n "$ecosystem" ]] || ecosystem="unknown"
# shellcheck disable=SC1003 # the backslash is a tr operand, not an escape
prose() { printf '%s' "$1" | tr -d '\000-\037`"\\'; }
generated_on="$(prose "$generated_on")"
message="$(prose "$message")"
source_name="$(prose "$source_name")"

stale_md=""
if [[ -n "$root" ]]; then
  head_date="$(git -C "$root" log -1 --format=%cs 2>/dev/null || true)"
  if [[ -n "$head_date" && "$head_date" != "$generated_on" ]]; then
    stale_line="dependency-graph.json was generated on $generated_on; HEAD commit date is $head_date"
    stale_md="Warning: $stale_line.

"
    printf 'render-components.sh: warning: %s\n' "$stale_line" >&2
  fi
fi

md_out="$outdir/components.md"

write_summary() {
  printf 'components: container="%s" components=%s edges=%s drawn_edges=%s violations=%s aggregated=%s thin=%s external_collapsed=%s unresolved=%s dialect=%s\n' \
    "$1" "$2" "$3" "$4" "$5" "$6" "$7" "$8" "$9" "$dialect"
}

md_header() {
  printf '# Component view\n\n'
  printf 'Generated on %s from %s.\n\n%s' "$generated_on" "$source_name" "$stale_md"
}

md_notes() {
  if [[ -n "$notes" ]]; then
    printf '\n'
    cat "$notes"
  fi
}

md_rungs() {
  printf 'Neighboring rungs:\n\n'
  printf '%s\n' '- `/architecture:map-landscape` charts the repositories this one sits among.'
  printf '%s\n' '- `/architecture:map-containers` charts the deployables. This view is one of them.'
  printf '%s\n' "- \`/architecture:improve\` looks for module-design friction inside $1."
}

if [[ "$ecosystem" == "unknown" ]]; then
  [[ -n "$message" ]] || message="The dependency graph reports ecosystem unknown."
  {
    md_header
    printf 'Unknown: the dependency graph reports ecosystem `unknown`. %s\n\n' "$message"
    printf 'No diagram is drawn. An unrecognized ecosystem is not an empty architecture.\n'
    md_notes
  } >"$md_out"
  write_summary "none" 0 0 0 0 no yes 0 0
  exit 0
fi

tmp="$(mktemp)"
trap 'rm -f "$tmp"' EXIT

awk -v container="$container" -v groupby="$groupby" -v layers="$layers" \
  -v threshold="$threshold" -f "${SCRIPT_DIR%/*/*/*}/lib/split-object.awk" \
  -f "${SCRIPT_DIR%/*/*/*}/lib/record-values.awk" -f "$SCRIPT_DIR/component-record.awk" \
  -f "$SCRIPT_DIR/component-scope.awk" -f "$SCRIPT_DIR/component-diagram.awk" \
  -f "$SCRIPT_DIR/render-components.awk" "$graph" >"$tmp"

awk_rc=$?
[[ "$awk_rc" -eq 0 ]] || die "could not read the graph" 1

puml="$tmp.puml"
lc4="$tmp.lc4"
rows="$tmp.rows"
vios="$tmp.vios"
unrs="$tmp.unrs"
trap 'rm -f "$tmp" "$puml" "$lc4" "$rows" "$vios" "$unrs"' EXIT
: >"$puml"
: >"$lc4"
: >"$rows"
: >"$vios"
: >"$unrs"

status=""
status_msg=""
declare -A META=()
choices=()
while IFS=$'\t' read -r kind payload || [[ -n "${kind:-}" ]]; do
  [[ -n "${kind:-}" ]] || continue
  case "$kind" in
    status)
      status="${payload%%$'\t'*}"
      if [[ "$payload" == *$'\t'* ]]; then
        status_msg="${payload#*$'\t'}"
      else
        status_msg=""
      fi
      ;;
    choice) choices+=("$payload") ;;
    meta)
      META["${payload%%$'\t'*}"]="${payload#*$'\t'}"
      ;;
    puml) printf '%s\n' "$payload" >>"$puml" ;;
    lc4) printf '%s\n' "$payload" >>"$lc4" ;;
    row) printf '%s\n' "$payload" >>"$rows" ;;
    vio) printf '%s\n' "$payload" >>"$vios" ;;
    unr) printf '%s\n' "$payload" >>"$unrs" ;;
    *) ;;
  esac
done <"$tmp"

if [[ "$status" == "choice" || "$status" == "error" ]]; then
  printf 'render-components.sh: %s\n' "$status_msg" >&2
  for c in "${choices[@]+"${choices[@]}"}"; do
    printf '  %s\n' "$c" >&2
  done
  [[ "$status" == "error" ]] && exit 1
  exit 3
fi
if [[ "$status" == "empty" ]]; then
  {
    md_header
    printf 'Thin result: yes. The graph has no internal modules. A one-box diagram is not the answer.\n\n'
    md_rungs "a module"
    md_notes
  } >"$md_out"
  write_summary "none" 0 0 0 0 no yes 0 0
  exit 0
fi
[[ "$status" == "ok" ]] || die "the graph produced no component view" 1

cname="${META[container_name]:-}"
cid="${META[container_id]:-}"
agg="${META[aggregated]:-}"
note="${META[aggregate_note]:-}"
thin="${META[thin]:-}"
ncomp="${META[components]:-}"
nedges="${META[edges]:-}"
ndrawn="${META[drawn_edges]:-}"
nviol="${META[violations]:-}"
next="${META[external]:-}"
nunr="${META[unresolved]:-}"
noutside="${META[outside]:-}"
nset="${META[set_aside]:-}"
layers_declared="${META[layers_declared]:-}"

{
  md_header
  printf 'Container: %s (`%s`).\n' "$cname" "$cid"
  printf 'Grouping: %s.\n' "$groupby"
  if [[ "$thin" == "yes" ]]; then
    printf 'Dialect: diagram_dialect.system=%s. No diagram is drawn for a thin result.\n\n' "$dialect"
    printf 'Thin result: yes. Container `%s` is a single module with no internal component edges. A one-box diagram is not the answer.\n\n' "$cname"
    md_rungs "the single module"
    printf '\n'
  else
    printf 'Dialect: diagram_dialect.system=%s. The view covers this one container.\n\n' "$dialect"
    case "$dialect" in
      none)
        printf 'No C4 view is drawn: diagram_dialect.system is unset (no C4 view emitted). The tables below come from the graph.\n\n'
        ;;
      c4-plantuml)
        printf '```plantuml\n@startuml\n!include <C4/C4_Component>\n'
        if [[ "$nviol" -gt 0 ]]; then
          printf 'AddRelTag("layer-violation", $textColor="#b00020", $lineColor="#b00020")\n'
        fi
        cat "$puml"
        printf '@enduml\n```\n\n'
        ;;
      *)
        printf '```likec4\n'
        cat "$lc4"
        printf '```\n\n'
        ;;
    esac
  fi
  printf '%s\n\n' "$note"
  printf 'External packages collapsed: %s. Their declarations are in the evidence table.\n' "$next"
  printf 'Unresolved references: %s.\n' "$nunr"
  if [[ "${noutside:-0}" -gt 0 ]]; then
    printf 'Modules outside this container: %s. They belong to other deployables and are not drawn here.\n' "$noutside"
  fi
  if [[ "${nset:-0}" -gt 0 ]]; then
    printf 'Set aside as not deployables: %s. Each is a manifest no reference touches, in an ecosystem no linked or .NET project shares. `--container` charts one anyway.\n' "$nset"
  fi
  printf '\n## Edges\n\n'
  printf 'Every edge below is directed. The evidence cell is the file and the matched declaration.\n\n'
  printf '| From | To | Kind | Evidence |\n|---|---|---|---|\n'
  cat "$rows"
  printf '\n## Layer violations\n\n'
  if [[ "$layers_declared" == "yes" ]]; then
    printf 'Layer violations are informational. This run does not fail because of them. Enforcement belongs to the consumer'\''s architecture tests.\n\n'
    if [[ -s "$vios" ]]; then
      printf '| From | To | Evidence |\n|---|---|---|\n'
      cat "$vios"
    else
      printf 'None.\n'
    fi
  else
    printf 'No layering convention was declared, so no edge is marked as a violation.\n'
  fi
  printf '\n## Unresolved\n\n'
  if [[ -s "$unrs" ]]; then
    printf '| From | Reference | Evidence |\n|---|---|---|\n'
    cat "$unrs"
  else
    printf 'None.\n'
  fi
  md_notes
} >"$md_out"

summary_name="$cname"
[[ -n "$summary_name" ]] || summary_name="none"
write_summary "$summary_name" "$ncomp" "$nedges" "$ndrawn" "$nviol" "$agg" "$thin" "$next" "$nunr"
exit 0
