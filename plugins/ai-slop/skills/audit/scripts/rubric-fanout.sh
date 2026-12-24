#!/usr/bin/env bash
# Exit: 0 ok; 1 when status or merge finds a batch that is not complete;
# 2 on usage errors and refusals.
set -u
export LC_ALL=C

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
for program in rubric-cues.awk rubric-cue-counts.awk rubric-merge.awk; do
  [[ -r "$SCRIPT_DIR/$program" ]] && continue
  echo "rubric-fanout.sh: cannot read $SCRIPT_DIR/$program; reinstall the ai-slop plugin" >&2
  exit 2
done
# shellcheck source=lib/opt-value.sh
source "$SCRIPT_DIR/lib/opt-value.sh"
# shellcheck source=lib/git-safe.sh
source "$SCRIPT_DIR/lib/git-safe.sh"
CATALOG="$SCRIPT_DIR/../reference/catalog.md"
ME="rubric-fanout.sh"

usage() {
  cat <<'EOF'
rubric-fanout.sh: deterministic steps of the /ai-slop:audit rubric fan-out.

Usage:
  rubric-fanout.sh plan --out <dir> [--budget N] [--order auto|repo|mtime] <targets-file>
  rubric-fanout.sh extract [--out <file>]
  rubric-fanout.sh status --batches <dir> --results <dir>
  rubric-fanout.sh merge --batches <dir> --results <dir> --out <file>

<targets-file> is `detect.sh --list-targets` output: <key><TAB><path> per line.
Order repo: impact class (CLAUDE.md, AGENTS.md, SKILL.md, README.md, .claude/rules/),
then 90-day change count, then key. Order mtime: newest first, then key.

plan also writes <dir>/cues.txt:
  scope_digest=<sha>                                sha256 over the printed batch
                                                    digests, one per line
  scope_files=<S>                                   readable regular listed files
  cue=<c> occurrences=<O> files=<F> saturated=yes|no  whole scope; yes when
                                                    F >= 10 and F*10 >= S
  batch=<NN> cue=<c> occurrences=<O> files=<F>      per batch, when O > 0
Cues: load-bearing (load-bearing, load bearing) and seam (seam, seams), any
case, bounded by [^a-z0-9_] or the line edge, so non-load-bearing counts and
seamless does not; every match on a line counts, and a cue split across a line
break is not counted. Skipped, as the rubric skips them: a UTF-8 BOM; YAML
frontmatter (a --- first line through the next --- or ... line, when one
exists; with none, the first --- is a thematic break and the file is counted);
fenced code (any indent, the opener possibly after list-item or blockquote
markers, a backtick opener's info string holding no backtick, closed by a run
of the opener's character at least as long or by the end of its list item or
blockquote); indented code (4 columns, after a blank line or an ATX heading,
outside a list); blockquote lines; link reference definitions ([label]: dest
and an optional title, alone on a line after a blank line or as a list item's
first content); code spans (a run of N backticks through the next run of
exactly N, on one line); the (dest) part of an inline link or image, when dest
is <bracketed> or holds no space and at most one level of balanced parens,
with an optional title; autolinks (<scheme:...>, <user@host>); raw HTML tags
on one line (<tag attr="...">, </tag>), their text between them counted;
double-quoted spans, straight or curly, which may wrap onto later lines of the
same paragraph; HTML comment interiors; and generated regions (a standalone
<!-- BEGIN GENERATED: ... --> line through its <!-- END GENERATED: ... --> line). A < after an odd run of
backslashes is literal, so an escaped comment opener opens nothing. Quotes and comments are read
left to right, so a quoted <!-- opens nothing. A comment closes at the first --> after its <!-- (<!--> is whole) and may span
lines; one at a line start (up to 3 spaces) that never closes runs to the end
of the file, and one opened mid-line whose --> is not in its paragraph is
literal text. Text beside a comment on its lines counts, as a browser shows it.
Known gaps, counted as prose: indented code right after a fence close or any
other non-blank line but an ATX heading; a comment block opened inside a list
item that never closes; a reference definition whose destination or title is
on the next line; a destination with parens nested past one level; and a raw
HTML tag split across lines. An inline comment's --> is sought up to the next
blank line, even past a block start that ends the paragraph sooner.

A result may carry `declined: <rule-id> <cue> reason=saturated|boundary|cap`
lines (cap: dropped by the per-file or per-batch finding cap). The cue token
(load bearing, with its space, is accepted too) is keyed to its cue name:
lowercased, load bearing and load_bearing read as load-bearing, and a
trailing s dropped when that leaves a cue name (seams is seam). merge strips
those lines from the bodies, totals them on `declined_total:` lines, and leaves
any other `declined:` line in the body. A finding's quote may wrap onto
indented continuation lines, up to a blank line, heading or the next line at
the left margin. When cues.txt exists it prints
`consistency:` lines for a saturated cue quoted in a
rule-abstract-metaphor-jargon finding, a reason=saturated decline of a cue that
is not saturated (or not a cue at all), and a batch holding a cue it neither
reported nor declined; each rule named there gets ` consistency=flagged` on its
rule_total. When the batch digests no longer match cues.txt's scope_digest (a
listed file changed after plan), or cues.txt has no scope_digest line, merge
prints `consistency: cues.txt stale reason=digest` instead of those checks;
plan again to restore them.
Exit: 0 ok, 1 a batch is not complete, 2 usage error or refusal.
EOF
}

DECLINED_RE='^declined: rule-[a-z0-9-]+ [^ ]+( [Bb][Ee][Aa][Rr][Ii][Nn][Gg])? reason=(saturated|boundary|cap) *$'

die() {
  echo "$ME: $*" >&2
  exit 2
}

sha256() {
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$@"
  else
    shasum -a 256 "$@"
  fi
}

read_sidecar() {
  local p
  SIDECAR=()
  while IFS= read -r p || [[ -n "$p" ]]; do
    p="${p%$'\r'}"
    [[ -n "$p" ]] && SIDECAR+=("$p")
  done <"$1"
}

batch_digest() {
  local sidecar="${1%.txt}.paths" p
  local -a files=()
  {
    cat -- "$1"
    if [[ -f "$sidecar" && -r "$sidecar" ]]; then
      printf '%s\n' "--- rubric-fanout batch contents ---"
      read_sidecar "$sidecar"
      for p in ${SIDECAR[@]+"${SIDECAR[@]}"}; do
        [[ -f "$p" && -r "$p" ]] && files+=("$p")
      done
      [[ "${#files[@]}" -gt 0 ]] && sha256 -- "${files[@]}" 2>/dev/null
    fi
  } | sha256 | cut -d' ' -f1
}

sidecar_bad() {
  local sidecar="${1%.txt}.paths" p
  [[ -e "$sidecar" || -L "$sidecar" ]] || return 1
  [[ -f "$sidecar" && -r "$sidecar" ]] || return 0
  read_sidecar "$sidecar"
  [[ "${#SIDECAR[@]}" == "$2" ]] || return 0
  for p in ${SIDECAR[@]+"${SIDECAR[@]}"}; do
    [[ -f "$p" && -r "$p" ]] || return 0
  done
  return 1
}

mtime() {
  stat -c %Y "$1" 2>/dev/null || stat -f %m "$1" 2>/dev/null || echo 0
}

is_impact() {
  case "/$1" in
    */CLAUDE.md | */AGENTS.md | */SKILL.md | */README.md | */.claude/rules/*) return 0 ;;
    *) return 1 ;;
  esac
}

cmd_plan() {
  local out="" budget=50000 order=auto targets=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --out)
        require_opt_value "$ME" "$@"
        out="$2"
        shift 2
        ;;
      --budget)
        require_opt_value "$ME" "$@"
        budget="$2"
        shift 2
        ;;
      --order)
        require_opt_value "$ME" "$@"
        order="$2"
        shift 2
        ;;
      -*) die "plan: unknown option: $1" ;;
      *)
        targets="$1"
        shift
        ;;
    esac
  done
  [[ -n "$out" && -n "$targets" ]] || die "plan needs --out <dir> and a targets file"
  [[ "$budget" =~ ^[1-9][0-9]*$ ]] || die "plan: --budget must be a positive integer"
  [[ -f "$targets" && -r "$targets" ]] || die "plan: cannot read targets file: $targets"
  mkdir -p "$out" || die "plan: cannot create $out"
  if compgen -G "$out/batch-*.txt" >/dev/null; then
    die "plan: $out already holds batch lists; plan into a fresh directory, or run status to resume"
  fi

  local -a keys=() paths=()
  local key path
  while IFS=$'\t' read -r key path; do
    key="${key%$'\r'}"
    path="${path%$'\r'}"
    [[ -n "$key" ]] || continue
    path="${path:-$key}"
    [[ "$path" == -* ]] && path="./$path"
    keys+=("$key")
    paths+=("$path")
  done <"$targets"
  if [[ "${#keys[@]}" -eq 0 ]]; then
    echo "$ME: plan: targets file lists no files; no batches written" >&2
    return 0
  fi

  local top
  top="$(git_safe -C "$(dirname "${paths[0]}")" rev-parse --show-toplevel 2>/dev/null)"
  if [[ "$order" == auto ]]; then
    order=mtime
    [[ -n "$top" ]] && order=repo
  fi

  local i ordered
  case "$order" in
    repo)
      local -A changes=()
      if [[ -n "$top" ]]; then
        local n k
        while IFS=$'\t' read -r n k; do
          changes[$k]="$n"
        done < <(git_safe -C "$top" -c core.quotePath=false log --since=90.days --name-only --format= 2>/dev/null |
          awk 'NF { c[$0]++ } END { for (k in c) printf "%d\t%s\n", c[k], k }')
      fi
      local -A prefix=()
      local d rel
      ordered="$(for i in "${!keys[@]}"; do
        d="$(dirname "${paths[$i]}")"
        [[ -n "${prefix[$d]+set}" ]] || prefix[$d]="$(git_safe -C "$d" rev-parse --show-prefix 2>/dev/null)"
        rel="${prefix[$d]}${paths[$i]##*/}"
        c=1
        is_impact "${keys[$i]}" && c=0
        printf '%d\t%d\t%s\t%d\n' "$c" "${changes[$rel]:-0}" "${keys[$i]}" "$i"
      done | sort -t$'\t' -k1,1n -k2,2nr -k3,3 | cut -f4)"
      ;;
    mtime)
      ordered="$(for i in "${!keys[@]}"; do
        printf '%d\t%s\t%d\n' "$(mtime "${paths[$i]}")" "${keys[$i]}" "$i"
      done | sort -t$'\t' -k1,1nr -k2,2 | cut -f3)"
      ;;
    *) die "plan: --order must be auto, repo, or mtime" ;;
  esac

  local -a lists=() plists=() words=() counts=()
  local -A absdir=()
  local cur="" cur_p="" cur_w=0 cur_n=0 w dir ap
  for i in $ordered; do
    w=""
    [[ -f "${paths[$i]}" && -r "${paths[$i]}" ]] && w="$(wc -w <"${paths[$i]}" 2>/dev/null)"
    w="${w//[[:space:]]/}"
    [[ -n "$w" ]] || {
      echo "$ME: plan: cannot read ${paths[$i]}; counted as 0 words" >&2
      w=0
    }
    if [[ "$cur_n" -gt 0 && $((cur_w + w)) -gt "$budget" ]]; then
      lists+=("$cur")
      plists+=("$cur_p")
      words+=("$cur_w")
      counts+=("$cur_n")
      cur="" cur_p="" cur_w=0 cur_n=0
    fi
    ap="${paths[$i]}"
    case "$ap" in
      /* | [A-Za-z]:[/\\]*) ;;
      *)
        dir="$(dirname "$ap")"
        [[ -n "${absdir[$dir]+set}" ]] ||
          absdir[$dir]="$(CDPATH='' cd -P -- "$dir" >/dev/null 2>&1 && pwd)"
        [[ -n "${absdir[$dir]}" ]] && ap="${absdir[$dir]}/${ap##*/}"
        ;;
    esac
    [[ -f "$ap" && -r "$ap" ]] || echo "$ME: plan: sidecar path unreadable: $ap" >&2
    cur_p+="$ap"$'\n'
    cur+="${keys[$i]}"$'\n'
    cur_w=$((cur_w + w))
    cur_n=$((cur_n + 1))
  done
  lists+=("$cur")
  plists+=("$cur_p")
  words+=("$cur_w")
  counts+=("$cur_n")

  local width=${#lists[@]} b nn list scope="" digest digests=""
  width=${#width}
  [[ "$width" -lt 2 ]] && width=2
  for b in "${!lists[@]}"; do
    nn="$(printf '%0*d' "$width" $((b + 1)))"
    list="$out/batch-$nn.txt"
    printf '%s' "${lists[$b]}" >"$list" || die "plan: cannot write $list"
    printf '%s' "${plists[$b]}" >"$out/batch-$nn.paths" || die "plan: cannot write $out/batch-$nn.paths"
    digest="$(batch_digest "$list")"
    digests+="$digest"$'\n'
    printf 'batch=%s list=%s files=%d words=%d digest=%s\n' \
      "$nn" "$list" "${counts[$b]}" "${words[$b]}" "$digest"
    while IFS= read -r ap; do
      [[ -n "$ap" && -f "$ap" && -r "$ap" ]] && scope+="$nn"$'\t'"$ap"$'\n'
    done <<<"${plists[$b]}"
  done

  printf '%s' "$scope" | RF_SCOPE="$(printf '%s' "$digests" | sha256 | cut -d' ' -f1)" \
    awk -f "$SCRIPT_DIR/rubric-cues.awk" -f "$SCRIPT_DIR/rubric-cue-counts.awk" >"$out/cues.txt" || die "plan: cannot write $out/cues.txt"
}

cmd_extract() {
  local out=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --out)
        require_opt_value "$ME" "$@"
        out="$2"
        shift 2
        ;;
      *) die "extract: unknown argument: $1" ;;
    esac
  done
  [[ -r "$CATALOG" ]] || die "extract: cannot read catalog: $CATALOG"
  local prog='
    BEGIN { print "## Rubric entries\n" }
    function flush() { if (rubric) printf "%s", buf; buf = ""; rubric = 0; inrule = 0 }
    { sub(/\r$/, "") }
    /^## / { flush(); human = ($0 ~ /^## Signs of human writing[[:space:]]*$/) }
    /^### / { flush(); if (!human && $0 ~ /^### rule-/) inrule = 1 }
    human { signs = signs $0 "\n"; next }
    inrule { buf = buf $0 "\n"; if ($0 ~ /^- (v1|residual): rubric([[:space:]]|$)/) rubric = 1 }
    END { flush(); sub(/\n+$/, "\n", signs); printf "%s", signs }'
  if [[ -n "$out" ]]; then
    awk "$prog" "$CATALOG" >"$out" || die "extract: cannot write $out"
  else
    awk "$prog" "$CATALOG"
  fi
}

header() {
  [[ "$(tr -d '\r' <"$1" | grep -c "^$2:")" == 1 ]] || return 1
  tr -d '\r' <"$1" | sed -n "s/^$2:[[:space:]]*//p" | tr -d '[:space:]'
}

status_rows() {
  local batches="$1" results="$2" list nn res d n got reason
  for list in "$batches"/batch-*.txt; do
    [[ -f "$list" ]] || continue
    nn="${list##*/batch-}"
    nn="${nn%.txt}"
    res="$results/rubric-batch-$nn.md"
    d="$(batch_digest "$list")"
    n="$(awk 'NF' "$list" | wc -l | tr -d ' ')"
    reason=""
    sidecar_bad "$list" "$n" && reason=" reason=paths"
    if [[ ! -f "$res" ]]; then
      echo "batch=$nn status=missing$reason digest=$d"
      continue
    fi
    if [[ -n "$reason" ]]; then
      echo "batch=$nn status=stale$reason digest=$d"
      continue
    fi
    if ! got="$(header "$res" batch)" || [[ "$got" != "$d" ]]; then
      echo "batch=$nn status=stale reason=digest digest=$d"
      continue
    fi
    if ! got="$(header "$res" files_reviewed)" || [[ "$got" != "$n" ]]; then
      echo "batch=$nn status=stale reason=files_reviewed digest=$d"
      continue
    fi
    if tr -d '\r' <"$res" | awk 'NR == FNR { if (NF) k[$0] = 1; next }
         /^## / && !(substr($0, 4) in k) { bad = 1 } END { exit !bad }' "$list" -; then
      echo "batch=$nn status=stale reason=foreign-heading digest=$d"
      continue
    fi
    if ! got="$(header "$res" files_with_findings)" ||
      [[ "$got" != "$(tr -d '\r' <"$res" | grep -c '^## ')" ]]; then
      echo "batch=$nn status=stale reason=files_with_findings digest=$d"
      continue
    fi
    echo "batch=$nn status=complete"
  done
}

parse_dirs() {
  BATCHES="" RESULTS="" OUT=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --batches)
        require_opt_value "$ME" "$@"
        BATCHES="$2"
        shift 2
        ;;
      --results)
        require_opt_value "$ME" "$@"
        RESULTS="$2"
        shift 2
        ;;
      --out)
        require_opt_value "$ME" "$@"
        OUT="$2"
        shift 2
        ;;
      *) die "unknown argument: $1" ;;
    esac
  done
  [[ -n "$BATCHES" && -n "$RESULTS" ]] || die "--batches <dir> and --results <dir> are required"
  compgen -G "$BATCHES/batch-*.txt" >/dev/null || die "no batch-*.txt lists in $BATCHES"
}

cmd_status() {
  parse_dirs "$@"
  local rows
  rows="$(status_rows "$BATCHES" "$RESULTS")"
  printf '%s\n' "$rows"
  ! grep -qv 'status=complete$' <<<"$rows"
}

cmd_merge() {
  parse_dirs "$@"
  [[ -n "$OUT" ]] || die "merge needs --out <file>"
  local rows
  rows="$(status_rows "$BATCHES" "$RESULTS")"
  if grep -qv 'status=complete$' <<<"$rows"; then
    echo "$ME: merge refused: not every batch is complete" >&2
    printf '%s\n' "$rows"
    return 1
  fi
  local -a files=()
  local nn scope="" cues=""
  while IFS= read -r nn; do
    nn="${nn#batch=}"
    nn="${nn%% *}"
    files+=("$RESULTS/rubric-batch-$nn.md")
    scope+="$nn"$'\t'"$RESULTS/rubric-batch-$nn.md"$'\n'
  done <<<"$rows"
  local list stale=""
  if [[ -f "$BATCHES/cues.txt" && -r "$BATCHES/cues.txt" ]]; then
    cues="$BATCHES/cues.txt"
    if [[ "$(tr -d '\r' <"$cues" | sed -n 's/^scope_digest=//p')" != "$(
      for list in "$BATCHES"/batch-*.txt; do batch_digest "$list"; done | sha256 | cut -d' ' -f1
    )" ]]; then
      cues="" stale=1
    fi
  fi
  local f
  {
    awk '
      { sub(/\r$/, "") }
      /^files_reviewed:/ { fr += $2 }
      /^files_with_findings:/ { fw += $2 }
      END { printf "files_reviewed: %d\nfiles_with_findings: %d\nbatches: %d\n", fr, fw, ARGC - 1 }' "${files[@]}"
    printf '%s' "$scope" | RF_CUES="$cues" RF_STALE="$stale" RF_DECLINED="$DECLINED_RE" \
      awk -f "$SCRIPT_DIR/rubric-cues.awk" -f "$SCRIPT_DIR/rubric-merge.awk" | sort | cut -f2-
    for f in "${files[@]}"; do
      echo
      tr -d '\r' <"$f" | grep -Ev "^(batch|files_reviewed|files_with_findings):|$DECLINED_RE" || true
    done
  } >"$OUT" || die "merge: cannot write $OUT"
  echo "$ME: merged ${#files[@]} batch result(s) into $OUT"
}

case "${1:-}" in
  plan | extract | status | merge)
    cmd="$1"
    shift
    "cmd_$cmd" "$@"
    ;;
  --help | -h)
    usage
    ;;
  *)
    usage >&2
    exit 2
    ;;
esac
