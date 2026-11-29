#!/usr/bin/env bash
# Every single-quoted backtick below is literal markdown, never a shell expansion.
# shellcheck disable=SC2016
set -uo pipefail

die() {
  printf 'emit-findings: %s\n' "$1" >&2
  exit "${2:-2}"
}

usage() {
  cat <<'EOF'
Compose the rename plan the realign skill consumes from an inventory and a sweep.
Usage: emit-findings.sh --inventory <tsv> --sweep <tsv> [options]
  --inventory <tsv>     inventory.sh output
  --sweep <tsv>         sweep.sh output
  --memory-root <dir>   the memory root, relative to --root or absolute (default .work)
  --out <path>          the findings artifact; default <memory-root>/docs-hygiene/<branch-slug>/file-names.md;
                        an existing one on the same branch is merged
  --root <dir>          repository root
  --config-path <text>  configuration path recorded in the artifact
  --replace             start a fresh artifact instead of merging
Exit: 0 written; 1 a case collision (nothing written); 2 usage or an unreadable input;
3 the inputs carry no records, or zero files scanned while the plan holds findings and --replace is absent.
EOF
}

INVENTORY=""
SWEEP=""
OUT=""
ROOT=""
CONFIG_PATH="resolved"
MEMORY_ROOT=".work"
REPLACE=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --inventory)
      shift
      [[ $# -gt 0 ]] || die "--inventory needs a file"
      INVENTORY="$1"
      ;;
    --sweep)
      shift
      [[ $# -gt 0 ]] || die "--sweep needs a file"
      SWEEP="$1"
      ;;
    --out)
      shift
      [[ $# -gt 0 ]] || die "--out needs a path"
      OUT="$1"
      ;;
    --memory-root)
      shift
      [[ $# -gt 0 && -n "$1" ]] || die "--memory-root needs a directory"
      MEMORY_ROOT="$1"
      ;;
    --root)
      shift
      [[ $# -gt 0 ]] || die "--root needs a directory"
      ROOT="$1"
      ;;
    --config-path)
      shift
      [[ $# -gt 0 ]] || die "--config-path needs a value"
      CONFIG_PATH="$1"
      ;;
    --replace)
      REPLACE=1
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      die "unknown argument '$1'"
      ;;
  esac
  shift
done

[[ -n "$INVENTORY" ]] || die "--inventory is required"
[[ -n "$SWEEP" ]] || die "--sweep is required"
[[ -r "$INVENTORY" ]] || die "cannot read the inventory at $INVENTORY"
[[ -r "$SWEEP" ]] || die "cannot read the sweep at $SWEEP"
command -v git >/dev/null 2>&1 || die "git is required and is not on PATH"

if [[ -z "$ROOT" ]]; then
  ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || ROOT=""
  [[ -n "$ROOT" ]] || die "not inside a git repository and no --root given"
fi
[[ -d "$ROOT" ]] || die "--root '$ROOT' is not a directory"

records="$(grep -cE '^(OFFENDER|COLLISION|EXEMPT|SCANNED)	' "$INVENTORY" 2>/dev/null || true)"
[[ "${records:-0}" -gt 0 ]] || die "the inventory carries no records; this is not inventory.sh output" 3

collisions="$(grep -E '^COLLISION	' "$INVENTORY" 2>/dev/null || true)"
if [[ -n "$collisions" ]]; then
  printf 'emit-findings: the plan would create a case-only path collision; nothing written.\n' >&2
  printf '%s\n' "$collisions" | sed 's/^COLLISION\t/  /' >&2
  printf 'emit-findings: a case-insensitive checkout writes the second file over the first. Resolve the pair, then re-audit.\n' >&2
  exit 1
fi

BRANCH="$(git -C "$ROOT" branch --show-current 2>/dev/null)"
if [[ -z "$BRANCH" ]]; then
  short="$(git -C "$ROOT" rev-parse --short HEAD 2>/dev/null || printf 'unknown')"
  BRANCH="detached-$short"
fi
HEAD_SHA="$(git -C "$ROOT" rev-parse HEAD 2>/dev/null || printf 'unknown')"
if [[ -z "$OUT" ]]; then
  case "$MEMORY_ROOT" in
    /*) mem="$MEMORY_ROOT" ;;
    *) mem="$ROOT/$MEMORY_ROOT" ;;
  esac
  OUT="${mem%/}/docs-hygiene/${BRANCH//[^A-Za-z0-9._-]/-}/file-names.md"
  printf 'home: %s (memory root %s, branch %s)\n' "$OUT" "$MEMORY_ROOT" "$BRANCH"
fi
NOW="$(date -u +%Y%m%dT%H%M%SZ)"
SCANNED="$(awk -F'\t' '$1=="SCANNED" {print $2; exit}' "$INVENTORY")"
ROOTS="$(awk -F'\t' '$1=="SCANNED" {print $3; exit}' "$INVENTORY")"

CARRIED=""
if [[ -f "$OUT" && "$REPLACE" -eq 0 ]]; then
  prior_branch="$(awk -F': ' '/^branch: /{print $2; exit}' "$OUT")"
  if [[ -n "$prior_branch" && "$prior_branch" != "$BRANCH" ]]; then
    die "the artifact at $OUT was written on branch '$prior_branch', this checkout is on '$BRANCH'; re-audit or pass --replace"
  fi
  prior_findings="$(awk -F': ' '/^findings: /{print $2; exit}' "$OUT")"
  if [[ "${SCANNED:-0}" -eq 0 && "${prior_findings:-0}" -gt 0 ]]; then
    die "the inventory scanned 0 files but the existing plan at $OUT holds $prior_findings finding(s); an empty root would drop every recorded decision. Fix the root, or pass --replace" 3
  fi
  CARRIED="$(awk '
    /^### FN-/ { id = $2 }
    /^- \*\*Status:\*\* / { if (id != "") { print id "\t" $3; id = "" } }
  ' "$OUT")"
fi

status_of() {
  s="$(printf '%s' "$CARRIED" | awk -F'\t' -v i="$1" '$1 == i {print $2; exit}')"
  [[ -n "$s" ]] || s="pending"
  printf '%s' "$s"
}

finding_id() {
  printf 'FN-%s' "$(printf '%s' "$1" | git hash-object --stdin | cut -c1-8)"
}

offenders="$(awk -F'\t' '$1=="OFFENDER" {print $2 "\t" $3}' "$INVENTORY")"
finding_count="$(printf '%s' "$offenders" | grep -c . || true)"

body=""
summary=""
ranked="$(
  while IFS="$(printf '\t')" read -r old new; do
    [[ -n "$old" ]] || continue
    n="$(awk -F'\t' -v o="$old" '$1=="REF" && $2==o' "$SWEEP" | grep -c . || true)"
    printf '%s\t%s\t%s\n' "$n" "$old" "$new"
  done <<EOF
$offenders
EOF
)"
ranked="$(printf '%s' "$ranked" | sort -rn -k1,1)"

while IFS="$(printf '\t')" read -r nsites old new; do
  [[ -n "$old" ]] || continue
  id="$(finding_id "$old")"
  status="$(status_of "$id")"
  refs="$(awk -F'\t' -v o="$old" '$1=="REF" && $2==o' "$SWEEP")"
  files="$(printf '%s' "$refs" | awk -F'\t' '{print $3}' | sort -u | grep -c . || true)"
  by_tier="$(printf '%s' "$refs" | awk -F'\t' '{print $6 " " $7}' |
    sort | uniq -c | awk '{printf "%s %s (%s), ", $1, $2, $3}' | sed 's/, $//')"
  [[ -n "$by_tier" ]] || by_tier="no site found"
  gen="$(printf '%s' "$refs" | awk -F'\t' '$7=="regenerate" {print $3}' | sort -u | tr '\n' ' ')"
  [[ -n "${gen// /}" ]] || gen="none"
  review="$(printf '%s' "$refs" | awk -F'\t' '$7=="review"' | grep -c . || true)"
  summary="${summary}finding $id \`$old\` to \`$new\`: $nsites site(s) in $files file(s); by tier: $by_tier; review: $review; generated: ${gen% }
"

  body="$body### $id \`$old\` to \`$new\`

- **Status:** $status
- **Collision:** none
- **References:** $nsites site(s) in $files file(s)
- **By tier:** $by_tier
- **Needs a human:** $review site(s) marked review
- **Generated touched:** $gen
- **Sites:**

| file | line | form | tier | action | excerpt |
|---|---|---|---|---|---|
$(printf '%s' "$refs" | awk -F'\t' '{
    gsub(/\|/, "\\|", $8)
    print "| `" $3 "` | " $4 " | " $5 " | " $6 " | " $7 " | " $8 " |"
  }')

"
done <<EOF
$ranked
EOF

mkdir -p "$(dirname "$OUT")" || die "cannot create $(dirname "$OUT")"
tmp="$OUT.tmp.$$"
{
  printf -- '---\ntype: docs-naming-file-name-findings\nschema: 1\n'
  printf 'date: %s\nbranch: %s\nhead: %s\nconfig: %s\nroots: %s\nfiles_scanned: %s\nfindings: %s\n' \
    "$NOW" "$BRANCH" "$HEAD_SHA" "$CONFIG_PATH" "${ROOTS:-unknown}" "${SCANNED:-0}" "${finding_count:-0}"
  printf -- 'collisions: 0\n---\n\n'
  cat <<'EOF'
# File-name rename plan

One record per file this tree would rename. `head` is recorded for the
evidence trail and is never checked: a consumer commits between accepted
renames. What a realign checks per record is that the old path is still in
the index and that each site still carries the old name.

Statuses move `pending` to `accepted`, `applying`, `applied`, `declined`, or
`blocked`. Only the realign writes a forward move. A re-audit merges into
this file by id and never resurrects a decision.

EOF
  printf '%s' "$body"
} >"$tmp" || {
  rm -f "$tmp"
  die "cannot compose the artifact"
}

if ! cat "$tmp" >"$OUT"; then
  rm -f "$tmp"
  die "cannot write $OUT"
fi
rm -f "$tmp"

printf 'wrote %s (%s finding(s), %s file(s) scanned)\n' "$OUT" "${finding_count:-0}" "${SCANNED:-0}"
printf '%s' "$summary"
sweep_sites="$(awk -F'\t' '$1=="SITES" {print $2; exit}' "$SWEEP")"
[[ -n "$sweep_sites" ]] || sweep_sites="$(awk -F'\t' '$1=="REF"' "$SWEEP" | grep -c . || true)"
by_action="$(awk -F'\t' '$1=="REF" {print $7}' "$SWEEP" |
  sort | uniq -c | awk '{printf "%s %s, ", $1, $2}' | sed 's/, $//')"
[[ -n "$by_action" ]] || by_action="no site found"
report_rows="$(awk -F'\t' '$1=="REF" && $7=="report"' "$SWEEP")"
report_sites="$(printf '%s' "$report_rows" | grep -c . || true)"
printf 'total: %s site(s); by action: %s; report sites: %s\n' "$sweep_sites" "$by_action" "${report_sites:-0}"
while IFS="$(printf '\t')" read -r _ old file line _; do
  [[ -n "$old" ]] || continue
  printf 'report %s:%s %s `%s`\n' "$file" "$line" "$(finding_id "$old")" "$old"
done <<EOF
$report_rows
EOF
exit 0
