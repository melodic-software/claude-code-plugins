#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ARCH_LIB="${SCRIPT_DIR%/*/*/*}/lib"
# shellcheck source=plugins/architecture/lib/record-layout.sh
source "$ARCH_LIB/record-layout.sh"

usage() {
  cat <<'EOF'
Render the landscape artifacts from the committed record.
Usage: render-landscape.sh --record <landscape.json> --out <dir> [options]
  --record <file>     the landscape record. Required.
  --out <dir>         directory the artifacts are written into. Required.
  --dialect <name>    mermaid (default) or structurizr
  --notes <file>      annotations appended verbatim to the landscape artifact
  --top-external <N>  external systems the diagram draws, most referenced first (default 5)
Prints: landscape: internal=<i> external=<e> drawn_systems=<s> edges=<n> drawn_edges=<d> unresolved_edges=<u> thin=<yes|no>
The same record and flags produce byte-identical files.
Exit: 0 written; 1 the record is unreadable, not schema_version 1, or not one object per line,
or the output directory does not exist; 2 usage.
EOF
}

die() {
  printf 'render-landscape.sh: %s\n' "$1" >&2
  exit "$2"
}

record=""
outdir=""
dialect="mermaid"
notes=""
top_external=5

while [[ $# -gt 0 ]]; do
  case "$1" in
    --help | -h)
      usage
      exit 0
      ;;
    --record)
      [[ $# -ge 2 ]] || die "--record needs a path" 2
      record="$2"
      shift 2
      ;;
    --record=*)
      record="${1#--record=}"
      shift
      ;;
    --out)
      [[ $# -ge 2 ]] || die "--out needs a path" 2
      outdir="$2"
      shift 2
      ;;
    --out=*)
      outdir="${1#--out=}"
      shift
      ;;
    --dialect)
      [[ $# -ge 2 ]] || die "--dialect needs a value" 2
      dialect="$2"
      shift 2
      ;;
    --dialect=*)
      dialect="${1#--dialect=}"
      shift
      ;;
    --notes)
      [[ $# -ge 2 ]] || die "--notes needs a path" 2
      notes="$2"
      shift 2
      ;;
    --notes=*)
      notes="${1#--notes=}"
      shift
      ;;
    --top-external)
      [[ $# -ge 2 ]] || die "--top-external needs a number" 2
      top_external="$2"
      shift 2
      ;;
    --top-external=*)
      top_external="${1#--top-external=}"
      shift
      ;;
    *)
      die "unknown argument: $1" 2
      ;;
  esac
done

[[ -n "$record" && -n "$outdir" ]] || {
  usage >&2
  exit 2
}
case "$dialect" in
  mermaid | structurizr) ;;
  *) die "unknown dialect: $dialect (mermaid or structurizr)" 2 ;;
esac
case "$top_external" in
  '' | *[!0-9]*) die "--top-external needs a whole number, got: $top_external" 2 ;;
  *) ;;
esac
[[ -r "$record" ]] || die "cannot read record: $record" 1
[[ -d "$outdir" ]] || die "not a directory: $outdir" 1
[[ -z "$notes" || -r "$notes" ]] || die "cannot read notes: $notes" 1
grep -q '"schema_version"[[:space:]]*:[[:space:]]*1' "$record" ||
  die "not a schema_version 1 record: $record" 1

layout_problem="$(record_layout_problem "$record")"
[[ -z "$layout_problem" ]] ||
  die "record is not in the one-object-per-line layout landscape-record.sh writes ($layout_problem); regenerate it: $record" 1

record_string() {
  local value
  value="$(sed -n "s/^[[:space:]]*\"$1\"[[:space:]]*:[[:space:]]*\"\\(.*\\)\".*\$/\\1/p" "$record" | head -1)"
  printf '%s' "${value:-$2}"
}

subject_owner="$(record_string subject_owner unknown)"

read_values() {
  awk -f "$ARCH_LIB/split-object.awk" -f "$ARCH_LIB/record-values.awk" -f "$SCRIPT_DIR/record-lists.awk" "$@"
}

model="$(read_values -v top="$top_external" -v subject_owner="$subject_owner" -f "$SCRIPT_DIR/landscape-model.awk" "$record")"

gen_on="$(record_string generated_on unknown)"
disco="$(record_string discovery_source unknown)"
remote_state="$(record_string remote 'not used')"

omit_ext="$(printf '%s\n' "$model" | awk -F'\t' '$1 == "omit" { print $2 }')"

draw_nodes() {
  printf '%s\n' "$model" | awk -F'\t' -v dialect="$1" -f "$SCRIPT_DIR/draw-systems.awk"
}

if [[ "$dialect" == "mermaid" ]]; then
  target="$outdir/landscape.md"
  {
    printf '# System Landscape\n\n'
    printf 'Generated on %s from %s. Remote facts: %s.\n\n' \
      "$gen_on" "$disco" "$remote_state"
    printf 'Every fact traces to the file the probe named. Every edge is typed by the\n'
    printf 'syntax that carries it and labeled with how many references support it.\n'
    printf 'A system with no probed runtime is one this checkout names but does not\n'
    printf 'contain.\n\n'
    printf '```mermaid\nC4Context\n  title System Landscape\n'
    draw_nodes mermaid
    printf '\n'
    printf '%s\n' "$model" | awk -F'\t' '$1 == "edge" { printf "  Rel(%s, %s, \"%s\")\n", $2, $3, $4 }'
    printf '```\n'
    if [[ "$omit_ext" -gt 0 ]]; then
      printf '\n%s external repositories are referenced but not drawn; the record carries\nevery one of them.\n' "$omit_ext"
    fi
  } >"$target"
else
  target="$outdir/landscape.dsl"
  {
    printf 'workspace {\n  model {\n'
    draw_nodes structurizr
    printf '%s\n' "$model" | awk -F'\t' '$1 == "edge" { printf "    %s -> %s \"%s\"\n", $2, $3, $4 }'
    printf '  }\n  views {\n    systemLandscape "landscape" {\n'
    printf '      include *\n      autoLayout\n    }\n'
    printf '    styles {\n      element "External" {\n'
    printf '        background #999999\n        color #ffffff\n      }\n    }\n'
    printf '  }\n}\n'
  } >"$target"
fi

if [[ -n "$notes" ]]; then
  {
    printf '\n'
    cat "$notes"
  } >>"$target"
fi

{
  printf '# Application portfolio\n\n'
  printf 'Generated on %s from %s. Remote facts: %s.\n\n' \
    "$gen_on" "$disco" "$remote_state"
  printf 'Last touched is the local HEAD of each checkout unless a remote fact says\n'
  # shellcheck disable=SC2016 # backticks are markdown code spans, not substitution.
  printf 'otherwise, so a stale checkout reports a stale date. `unknown` means no probe\n'
  printf 'could derive the value.\n\n'
  # shellcheck disable=SC2016 # backticks are markdown code spans, not substitution.
  printf '`Runtime` and `Dependencies` are runtime scope, what the repository runs on.\n'
  # shellcheck disable=SC2016 # backticks are markdown code spans, not substitution.
  printf '`Tooling` and the development-scope dependencies below the table are what it\n'
  printf 'is built with.\n\n'
  printf '| Repository | Owner | Target framework | Runtime | Dependencies | Tooling | Last touched |\n'
  printf '|---|---|---|---|---|---|---|\n'
  read_values -f "$SCRIPT_DIR/portfolio-rows.awk" "$record"
  dev_lines="$(read_values -f "$SCRIPT_DIR/development-dependencies.awk" "$record")"
  if [[ -n "$dev_lines" ]]; then
    printf '\n## Development-scope dependencies\n\n'
    printf 'Truncated to ten per repository; the record carries the full list.\n\n'
    printf '%s\n' "$dev_lines"
  fi
  printf '\n## Evidence\n\n'
  printf '| Repository | Fact | Source |\n|---|---|---|\n'
  read_values -f - "$record" <<'AWK'
/^[[:space:]]*\{"name":/ {
  name = md(unquote(field($0, "name")))
  ev = field($0, "evidence")
  n = split_object(ev, k, v)
  for (i = 1; i <= n; i++) printf "| %s | %s | %s |\n", name, md(k[i]), md(unquote(v[i]))
}
AWK
} >"$outdir/portfolio.md"

printf '%s\n' "$model" | awk -F'\t' '$1 == "stat" {
  printf "landscape: internal=%d external=%d drawn_systems=%d edges=%d drawn_edges=%d unresolved_edges=%d thin=%s\n", \
    $2, $3, $4, $5, $6, $7, ($4 <= 2 || $6 == 0 ? "yes" : "no")
}'

exit 0
