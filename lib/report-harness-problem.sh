#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit 2>/dev/null || true

readonly PROBLEM_SCHEMA="harness-problem.v1"
readonly LANE_FILE_SCHEMA="loop-lane/harness-problems@1"
readonly BUFFER_KIND="harness-problem"
readonly ACCEPTED_KINDS="missing_file, broken_credential, silent_tool_failure, hook_misbehavior, env_mismatch, timeout, other"
readonly LANE_MAX_CHARS=64
readonly SUMMARY_MAX_CHARS=300
readonly FIELD_MAX_CHARS=120
readonly STAGE_MAX_CHARS=80
readonly SUMMARY_READ_MAX_BYTES=65536
readonly BUFFER_ROW_MAX_BYTES=2048
readonly LOCK_MAX_TRIES=600
readonly LOCK_RETRY_SECONDS=0.05
readonly DEFAULT_KEEP_FILES=20

usage() {
  cat >&2 <<USAGE
usage:
  report-harness-problem.sh [append] --lane <lane> --kind <kind>
      (--summary-stdin | --summary-file <path> | --summary <detail>)
      [--tool <path-or-tool>] [--repo <owner/repo>] [--run-id <id>] [--stage <stage>]
      [--silent-failure] [--root <dir>] [--keep <N>] [--bridge-findings-buffer]
      [--jsonl-out <path> [--jsonl-max-lines <N>] [--no-lane-file]]
  report-harness-problem.sh read [--root <dir>] [--lane <lane>] [--diagnostics-dir <dir>]
  report-harness-problem.sh redact-json   redact every string of the JSON on stdin, without a cap

  <kind>   one of: $ACCEPTED_KINDS
  <lane>   letters, digits, dot, underscore or hyphen, at most $LANE_MAX_CHARS characters
  Pass free text through --summary-stdin with a quoted heredoc (<<'EOF'), or --summary-file,
  so the shell never expands it. --summary - also reads stdin.
USAGE
  exit 2
}

die_usage() {
  echo "report-harness-problem: $1" >&2
  exit 2
}

command -v jq >/dev/null 2>&1 || {
  echo "report-harness-problem: jq is required" >&2
  exit 2
}

kind_to_category() {
  case "$1" in
    missing_file | tool-missing) echo "tool-missing" ;;
    broken_credential | auth-credential) echo "auth-credential" ;;
    silent_tool_failure | silent-failure) echo "silent-failure" ;;
    env_mismatch | checkout-drift) echo "checkout-drift" ;;
    network-sandbox) echo "network-sandbox" ;;
    timeout) echo "timeout" ;;
    hook_misbehavior | other) echo "other" ;;
    *) ;;
  esac
}

category_to_loop_kind() {
  case "$1" in
    missing_file | broken_credential | silent_tool_failure | hook_misbehavior | env_mismatch)
      echo "$1"
      ;;
    tool-missing) echo "missing_file" ;;
    auth-credential) echo "broken_credential" ;;
    silent-failure) echo "silent_tool_failure" ;;
    checkout-drift) echo "env_mismatch" ;;
    network-sandbox | timeout | other) echo "$1" ;;
    *) return 1 ;;
  esac
}

readonly REDACT_DEF='
  def redact:
    gsub("[\u0000-\u001f\u007f]"; " ")
    | gsub("[[:space:]]+"; " ")
    | sub("^ "; "") | sub(" $"; "")
    | gsub("-----BEGIN [A-Z0-9 ]*PRIVATE KEY-----.*"; "[REDACTED]")
    | gsub("github_pat_[A-Za-z0-9_]{16,}"; "[REDACTED]")
    | gsub("gh[pousr]_[A-Za-z0-9._-]{16,}"; "[REDACTED]")
    | gsub("sk-(ant-)?[A-Za-z0-9_-]{16,}"; "[REDACTED]")
    | gsub("xox[abeprs]-[A-Za-z0-9-]{10,}"; "[REDACTED]")
    | gsub("AIza[A-Za-z0-9_-]{20,}"; "[REDACTED]")
    | gsub("(AKIA|ASIA|ABIA|ACCA)[0-9A-Z]{16}"; "[REDACTED]")
    | gsub("glpat-[A-Za-z0-9_-]{16,}"; "[REDACTED]")
    | gsub("npm_[A-Za-z0-9]{20,}"; "[REDACTED]")
    | gsub("[sr]k_(test|live|prod)_[A-Za-z0-9]{10,}"; "[REDACTED]")
    | gsub("eyJ[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,}\\.[A-Za-z0-9_-]{8,}"; "[REDACTED]")
    | gsub("://[^[:space:]/:@]*:[^[:space:]@]+@"; "://[REDACTED]@")
    | gsub("://(?!\\[)[^[:space:]/:@]*:(?!/|[0-9]{1,5}([^A-Za-z0-9]|$))[^[:space:]@]+$"; "://[REDACTED]")
    | gsub("(?i)(?<![A-Za-z0-9_])authorization[\\\\\"\u0027]*[[:space:]]*[:=][[:space:]]*[\\\\\"\u0027]*(bearer|basic)[[:space:]]+[^[:space:]\"\u0027,;]+"; "[REDACTED]")
    | gsub("(?i)(?<![A-Za-z0-9_])(bearer|basic)[[:space:]]+(?=[A-Za-z0-9._~+/=-]{8})(?=[A-Za-z0-9._~+/=-]*([0-9=]|(?-i:[a-z][A-Z])|[A-Za-z]{20}))[A-Za-z0-9._~+/=-]+"; "[REDACTED]")
    | gsub("(?i)(?<![A-Za-z0-9_])bearer[[:space:]]+(?=[A-Za-z0-9._~+/=-]{8})[A-Za-z0-9]+[._~+/-]+[A-Za-z0-9][A-Za-z0-9._~+/=-]*"; "[REDACTED]")
    | gsub("(?i)(token|secret|password|passwd|(api|access|private)[_-]?key)([_-][A-Za-z0-9_-]+)?[\\\\\"\u0027]*[[:space:]]*[:=][[:space:]]*(\"(\\\\.|[^\"\\\\])*\"?|\u0027[^\u0027]*\u0027?|[^[:space:],;]+)"; "[REDACTED]");
'

redact_and_cap() {
  local raw="$1" max_len="$2"
  jq -rn --arg s "$raw" --argjson cap "$max_len" "$REDACT_DEF"'
    $s
    | redact
    | if length > $cap then .[:($cap - 3)] + "..." else . end
  '
}

cmd_redact_json() {
  (($# == 0)) || usage
  jq -c "$REDACT_DEF"' walk(if type == "string" then redact else . end)'
}

resolve_root() {
  local given="$1"
  if [[ -n "$given" ]]; then
    [[ -d "$given" ]] || {
      echo "report-harness-problem: root directory does not exist: $given" >&2
      exit 2
    }
    (cd "$given" && pwd -P) || return 1
    return 0
  fi
  local top=""
  top="$(env -u GIT_DIR -u GIT_WORK_TREE git rev-parse --show-toplevel 2>/dev/null || true)"
  top="${top%$'\r'}"
  if [[ -n "$top" && -d "$top" ]]; then
    (cd "$top" && pwd -P)
  else
    pwd -P
  fi
}

git_common_dir_for() {
  local root="$1" common=""
  common="$(env -u GIT_DIR -u GIT_WORK_TREE git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null || true)"
  common="${common%$'\r'}"
  if [[ -n "$common" && -d "$common" ]]; then
    printf '%s\n' "$common"
  fi
}

read_summary() {
  {
    head -c "$SUMMARY_READ_MAX_BYTES"
    cat >/dev/null
  } | tr -d '\000'
}

ensure_not_symlink() {
  local path="$1"
  if [[ -L "$path" ]]; then
    echo "report-harness-problem: refusing symlink path: $path" >&2
    exit 1
  fi
}

ensure_exclude_entry() {
  local common="$1" entry="/.claude/lane-problems/" exclude_file
  [[ -n "$common" ]] || return 0
  exclude_file="$common/info/exclude"
  mkdir -p "$common/info" 2>/dev/null || return 0
  [[ -L "$exclude_file" ]] && return 0
  if [[ ! -f "$exclude_file" ]]; then
    printf '%s\n' "$entry" >"$exclude_file" 2>/dev/null || true
    return 0
  fi
  if ! grep -Fx "$entry" "$exclude_file" >/dev/null 2>&1; then
    printf '%s\n' "$entry" >>"$exclude_file" 2>/dev/null || true
  fi
}

sha16() {
  if command -v sha256sum >/dev/null 2>&1; then
    printf '%s' "$1" | sha256sum | cut -c1-16
  elif command -v shasum >/dev/null 2>&1; then
    printf '%s' "$1" | shasum -a 256 | cut -c1-16
  else
    jq -rn --arg s "$1" '$s | @base64 | gsub("[^A-Za-z0-9]"; "") | .[0:16]'
  fi
}

take_lock_dir() {
  local lockdir="$1" tries=0 holder=""
  until mkdir "$lockdir" 2>/dev/null; do
    holder="$(cat "$lockdir/pid" 2>/dev/null || true)"
    if [[ -n "$holder" ]] && ! kill -0 "$holder" 2>/dev/null &&
      [[ "$(cat "$lockdir/pid" 2>/dev/null || true)" == "$holder" ]]; then
      echo "report-harness-problem: lock $lockdir is stale (holder pid $holder is not running); remove it and retry" >&2
      return 1
    fi
    tries=$((tries + 1))
    if ((tries > LOCK_MAX_TRIES)); then
      echo "report-harness-problem: could not take the lock $lockdir (holder pid ${holder:-unknown})" >&2
      return 1
    fi
    sleep "$LOCK_RETRY_SECONDS"
  done
}

with_dir_lock() {
  local dir="$1"
  shift
  local lockfile="$dir/.lock" lockdir="$dir/.lockdir"
  ensure_not_symlink "$lockfile"
  ensure_not_symlink "$lockdir"
  if command -v flock >/dev/null 2>&1; then
    (
      flock -x 9 || exit 1
      "$@"
    ) 9>>"$lockfile"
  elif perl -MConfig -MFcntl=:flock -e 'exit !$Config{d_flock}' >/dev/null 2>&1; then
    (
      perl -MFcntl=:flock -e 'open(my $fh, ">>&=", 9) or exit 1; flock($fh, LOCK_EX) or exit 1' || exit 1
      "$@"
    ) 9>>"$lockfile"
  else
    (
      take_lock_dir "$lockdir"
      trap 'rm -rf "$lockdir"' EXIT
      trap 'exit 1' HUP INT TERM
      printf '%s\n' "$$" >"$lockdir/pid" || exit 1
      "$@"
    )
  fi
}

write_line() {
  local target="$1" line="$2" max_lines="$3" tmp
  ensure_not_symlink "$target"
  printf '%s\n' "$line" >>"$target" || return 1
  [[ -n "$max_lines" ]] || return 0
  (($(wc -l <"$target") > max_lines)) || return 0
  tmp="$(mktemp "$(dirname "$target")/.tmp.trim.XXXXXX")" || return 1
  if tail -n "$max_lines" "$target" >"$tmp" && mv -f "$tmp" "$target"; then
    return 0
  fi
  rm -f -- "$tmp"
  return 1
}

append_line_atomic() {
  local target="$1" line="$2" max_lines="${3:-}" parent
  parent="$(dirname "$target")"
  ensure_not_symlink "$parent"
  mkdir -p "$parent"
  with_dir_lock "$parent" write_line "$target" "$line" "$max_lines"
}

cap_buffer_row() {
  jq -cn --argjson row "$1" --argjson cap "$BUFFER_ROW_MAX_BYTES" '
    def fits: (tojson | utf8bytelength) <= $cap;
    def shrink_longest:
      (.problem | to_entries | map(select(.value | type == "string"))
        | max_by(.value | utf8bytelength).key) as $key
      | .problem[$key] |= .[:(length * 3 / 4 | floor)];
    $row
    | if fits then . else .truncated = true | until(fits; shrink_longest) end
  '
}

next_seq_for_stamp() {
  local dir="$1" stamp="$2" lane="$3" max=0 f base rest n
  shopt -s nullglob
  for f in "$dir/${stamp}-"*"-${lane}.json"; do
    base="${f##*/}"
    rest="${base#"${stamp}-"}"
    rest="${rest%"-${lane}.json"}"
    if [[ "$rest" =~ ^[0-9]+$ ]]; then
      n=$((10#$rest))
      ((n > max)) && max=$n
    fi
  done
  shopt -u nullglob
  printf '%d\n' $((max + 1))
}

prune_lane_files() {
  local dir="$1" lane="$2" keep="$3"
  local files=() f base stem
  while IFS= read -r f; do
    [[ -n "$f" ]] && files+=("$f")
  done < <(
    shopt -s nullglob
    for f in "$dir"/*-"${lane}.json"; do
      [[ -f "$f" && ! -L "$f" ]] || continue
      base="${f##*/}"
      stem="${base%"-${lane}.json"}"
      [[ "$stem" =~ ^([0-9]{8}T[0-9]{6}Z)(-([0-9]+))?$ ]] || continue
      printf '%s-%010d\t%s\n' "${BASH_REMATCH[1]}" "$((10#${BASH_REMATCH[3]:-0}))" "$base"
    done | LC_ALL=C sort -r | cut -f2-
  )
  local count="${#files[@]}" i
  if ((count <= keep)); then
    return 0
  fi
  for ((i = keep; i < count; i++)); do
    rm -f -- "$dir/${files[i]}" || return 1
  done
}

claim_and_prune_lane_file() {
  local dir="$1" stamp="$2" lane="$3" keep="$4" payload="$5" tmp="$6"
  local seq target
  seq="$(next_seq_for_stamp "$dir" "$stamp" "$lane")"
  while :; do
    target="$dir/${stamp}-$(printf '%04d' "$seq")-${lane}.json"
    if ln "$tmp" "$target" 2>/dev/null; then
      break
    fi
    if (
      set -o noclobber
      : >"$target"
    ) 2>/dev/null; then
      printf '%s\n' "$payload" >"$target" && break
      rm -f -- "$target"
    fi
    if [[ ! -e "$target" ]]; then
      rm -f -- "$tmp"
      echo "report-harness-problem: could not write $target" >&2
      return 1
    fi
    seq=$((seq + 1))
  done
  rm -f -- "$tmp"
  prune_lane_files "$dir" "$lane" "$keep"
  printf '%s\n' "$target"
}

write_lane_file() {
  # Bash before 4.4 clears errexit in "$(...)": https://tiswww.case.edu/php/chet/bash/CHANGES
  set -e
  local root="$1" common="$2" lane="$3" stamp="$4" keep="$5" payload="$6" tmp
  local claude_dir="$root/.claude"
  local problems_dir="$claude_dir/lane-problems"
  ensure_not_symlink "$claude_dir"
  ensure_not_symlink "$problems_dir"
  mkdir -p "$problems_dir" || return 1
  ensure_exclude_entry "$common"
  tmp="$(mktemp "$problems_dir/.tmp.${lane}.XXXXXX")" || return 1
  printf '%s\n' "$payload" >"$tmp" || return 1
  with_dir_lock "$problems_dir" claim_and_prune_lane_file "$problems_dir" "$stamp" "$lane" "$keep" "$payload" "$tmp"
}

cmd_append() {
  local lane="" kind="" summary="" summary_file="" summary_sources=0
  local tool="unknown" repo="" run_id="" stage="" silent_failure="false" root_arg=""
  local jsonl_out="" jsonl_max_lines="" lane_file="true" bridge_buffer="false" keep="$DEFAULT_KEEP_FILES"

  while (($# > 0)); do
    case "$1" in
      --lane)
        (($# >= 2)) || usage
        lane="$2"
        shift 2
        ;;
      --kind)
        (($# >= 2)) || usage
        kind="$2"
        shift 2
        ;;
      --summary)
        (($# >= 2)) || usage
        if [[ "$2" == "-" ]]; then
          summary="$(read_summary)"
        else
          summary="$2"
        fi
        summary_sources=$((summary_sources + 1))
        shift 2
        ;;
      --summary-stdin)
        summary="$(read_summary)"
        summary_sources=$((summary_sources + 1))
        shift
        ;;
      --summary-file)
        (($# >= 2)) || usage
        summary_file="$2"
        summary_sources=$((summary_sources + 1))
        shift 2
        ;;
      --tool)
        (($# >= 2)) || usage
        tool="$2"
        shift 2
        ;;
      --repo)
        (($# >= 2)) || usage
        repo="$2"
        shift 2
        ;;
      --run-id)
        (($# >= 2)) || usage
        run_id="$2"
        shift 2
        ;;
      --stage)
        (($# >= 2)) || usage
        stage="$2"
        shift 2
        ;;
      --silent-failure)
        silent_failure="true"
        shift
        ;;
      --root)
        (($# >= 2)) || usage
        root_arg="$2"
        shift 2
        ;;
      --jsonl-out)
        (($# >= 2)) || usage
        jsonl_out="$2"
        shift 2
        ;;
      --jsonl-max-lines)
        (($# >= 2)) || usage
        jsonl_max_lines="$2"
        shift 2
        ;;
      --no-lane-file)
        lane_file="false"
        shift
        ;;
      --bridge-findings-buffer)
        bridge_buffer="true"
        shift
        ;;
      --keep)
        (($# >= 2)) || usage
        keep="$2"
        shift 2
        ;;
      -h | --help) usage ;;
      *)
        echo "report-harness-problem: unknown argument: $1" >&2
        usage
        ;;
    esac
  done

  ((summary_sources <= 1)) || die_usage "pass one of --summary, --summary-stdin or --summary-file"
  if [[ -n "$summary_file" ]]; then
    ensure_not_symlink "$summary_file"
    [[ -f "$summary_file" ]] || die_usage "--summary-file does not exist: $summary_file"
    summary="$(read_summary <"$summary_file")"
  fi
  [[ -n "$lane" && -n "$kind" && -n "$summary" ]] || usage
  if [[ ! "$lane" =~ ^[A-Za-z0-9._-]+$ || "$lane" == "." || "$lane" == ".." ]]; then
    die_usage "invalid --lane: $lane"
  fi
  ((${#lane} <= LANE_MAX_CHARS)) || die_usage "--lane is longer than $LANE_MAX_CHARS characters"
  [[ "$keep" =~ ^[1-9][0-9]*$ ]] || die_usage "--keep must be a positive integer: $keep"
  [[ -z "$jsonl_max_lines" || "$jsonl_max_lines" =~ ^[1-9][0-9]*$ ]] ||
    die_usage "--jsonl-max-lines must be a positive integer: $jsonl_max_lines"
  if [[ -z "$jsonl_out" && ("$lane_file" == "false" || -n "$jsonl_max_lines") ]]; then
    die_usage "--no-lane-file and --jsonl-max-lines need --jsonl-out"
  fi

  local category="" loop_kind=""
  category="$(kind_to_category "$kind")"
  [[ -n "$category" ]] || die_usage "unsupported --kind: $kind (accepted: $ACCEPTED_KINDS)"
  loop_kind="$(category_to_loop_kind "$kind")"
  if [[ "$category" == "silent-failure" ]]; then
    silent_failure="true"
  fi

  local clean_summary clean_tool clean_repo clean_run_id clean_stage
  clean_summary="$(redact_and_cap "$summary" "$SUMMARY_MAX_CHARS")"
  [[ -n "$clean_summary" ]] || die_usage "the summary is empty after sanitization"
  clean_tool="$(redact_and_cap "$tool" "$FIELD_MAX_CHARS")"
  clean_repo="$(redact_and_cap "$repo" "$FIELD_MAX_CHARS")"
  clean_run_id="$(redact_and_cap "$run_id" "$FIELD_MAX_CHARS")"
  clean_stage="$(redact_and_cap "$stage" "$STAGE_MAX_CHARS")"

  local flat_entry
  flat_entry="$(redact_and_cap "${loop_kind}: ${clean_summary}" "$SUMMARY_MAX_CHARS")"

  local root common now_iso stamp
  root="$(resolve_root "$root_arg")"
  common="$(git_common_dir_for "$root")"
  now_iso="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"

  local problem_obj
  problem_obj="$(jq -cn \
    --arg schema "$PROBLEM_SCHEMA" \
    --arg category "$category" \
    --arg kind "$loop_kind" \
    --arg tool "$clean_tool" \
    --argjson silentFailure "$silent_failure" \
    --arg summary "$clean_summary" \
    --arg runId "$clean_run_id" \
    --arg stage "$clean_stage" \
    --arg recordedAt "$now_iso" \
    --arg lane "$lane" \
    --arg repo "$clean_repo" \
    '{
      schema: $schema,
      category: $category,
      kind: $kind,
      tool: $tool,
      silentFailure: $silentFailure,
      summary: $summary,
      runId: $runId,
      stage: $stage,
      lane: $lane,
      repo: $repo,
      recordedAt: $recordedAt
    }')"

  local payload
  payload="$(jq -cn \
    --arg schema "$LANE_FILE_SCHEMA" \
    --arg lane "$lane" \
    --arg repo "$clean_repo" \
    --arg written_at "$now_iso" \
    --arg flat "$flat_entry" \
    --argjson problem "$problem_obj" \
    '{
      schema: $schema,
      lane: $lane,
      repo: $repo,
      written_at: $written_at,
      harnessProblems: [$flat],
      problems: [$problem]
    }')"

  local target="$jsonl_out"
  if [[ "$lane_file" == "true" ]]; then
    target="$(write_lane_file "$root" "$common" "$lane" "$stamp" "$keep" "$payload")"
  fi

  if [[ -n "$jsonl_out" ]]; then
    append_line_atomic "$jsonl_out" "$problem_obj" "$jsonl_max_lines"
  fi

  if [[ "$bridge_buffer" == "true" && -n "$common" ]]; then
    local fb_dir="$common/findings-buffer"
    local fb_file="$fb_dir/findings.jsonl"
    local obs_id fb_row
    obs_id="$(sha16 "${lane}|${category}|${clean_tool}|${clean_summary}")"
    fb_row="$(jq -cn \
      --arg obs_id "$obs_id" \
      --arg ts "$now_iso" \
      --arg producer "report-harness-problem/${lane}" \
      --arg kind "$BUFFER_KIND" \
      --argjson problem "$problem_obj" \
      '{obs_id: $obs_id, ts: $ts, producer: $producer, kind: $kind, problem: $problem}')"
    fb_row="$(cap_buffer_row "$fb_row")"
    append_line_atomic "$fb_file" "$fb_row"
  fi

  printf '%s\n' "$target"
}

read_lane_rows() {
  local dir="$1" lane_filter="$2" f
  [[ -d "$dir" && ! -L "$dir" ]] || return 0
  while IFS= read -r f; do
    [[ -n "$f" && -f "$f" && ! -L "$f" ]] || continue
    jq -c --arg schema "$PROBLEM_SCHEMA" --arg source "lane-problems" --arg file "$f" --arg lf "$lane_filter" '
      select($lf == "" or .lane == $lf)
      | if (.problems | type == "array") and (.problems | length > 0) then
          .problems[] | . + {source: $source, file: $file}
        else
          . as $doc
          | (.harnessProblems // [])[]
          | {
              schema: $schema,
              category: "other",
              kind: "other",
              tool: "unknown",
              silentFailure: false,
              summary: .,
              runId: "",
              stage: "",
              lane: ($doc.lane // "unknown"),
              repo: ($doc.repo // ""),
              recordedAt: ($doc.written_at // ""),
              source: $source,
              file: $file
            }
        end
    ' "$f" 2>/dev/null || true
  done < <(find "$dir" -maxdepth 1 -type f -name '*.json' 2>/dev/null | sort)
}

read_buffer_rows() {
  local dir="$1" lane_filter="$2" lane_rows="$3" file="$1/findings.jsonl"
  [[ -f "$file" && ! -L "$file" && ! -L "$dir" ]] || return 0
  {
    printf '%s\n' "$lane_rows"
    cat "$file"
  } | jq -cRn --arg kind "$BUFFER_KIND" --arg source "findings-buffer" --arg file "$file" --arg lf "$lane_filter" '
    def slot: [.lane, .recordedAt, .category] | tojson;
    def carries($bridged; $cut):
      tostring | if $cut then startswith($bridged | tostring) else . == ($bridged | tostring) end;
    foreach (inputs | fromjson? | objects) as $row ({seen: {}};
      .out = null
      | if $row.kind == $kind and ($row.problem | type) == "object" then
          $row.problem as $p
          | ($row.truncated == true) as $cut
          | if any(.seen[$p | slot][]?;
              (.tool | carries($p.tool; $cut)) and (.summary | carries($p.summary; $cut)))
            then . else .out = $p + {source: $source, file: $file, obs_id: $row.obs_id} end
        elif $row.source == "lane-problems" then
          .seen[$row | slot] += [$row | {tool, summary}]
        else . end;
      .out | select(. != null and ($lf == "" or .lane == $lf)))
  ' 2>/dev/null || true
}

read_diagnostics_rows() {
  local dir="$1" lane_filter="$2" f
  [[ -d "$dir" && ! -L "$dir" ]] || return 0
  while IFS= read -r f; do
    [[ -n "$f" && ! -L "$f" ]] || continue
    jq -cR --arg schema "$PROBLEM_SCHEMA" --arg source "plugin-diagnostics" --arg file "$f" --arg lf "$lane_filter" '
      fromjson? | objects
      | select(.schema == $schema and ($lf == "" or .lane == $lf))
      | . + {source: $source, file: $file}
    ' "$f" 2>/dev/null || true
  done < <(find "$dir" -maxdepth 1 -type f -name 'failures-*.jsonl' 2>/dev/null | sort)
}

cmd_read() {
  local root_arg="" lane_filter="" diagnostics_dir=""
  while (($# > 0)); do
    case "$1" in
      --root)
        (($# >= 2)) || usage
        root_arg="$2"
        shift 2
        ;;
      --lane)
        (($# >= 2)) || usage
        lane_filter="$2"
        shift 2
        ;;
      --diagnostics-dir)
        (($# >= 2)) || usage
        diagnostics_dir="$2"
        shift 2
        ;;
      -h | --help) usage ;;
      *)
        echo "report-harness-problem: unknown argument: $1" >&2
        usage
        ;;
    esac
  done

  local root common
  root="$(resolve_root "$root_arg")"
  common="$(git_common_dir_for "$root")"

  local worktrees=() wt
  if [[ -n "$common" ]]; then
    while IFS= read -r line; do
      [[ "$line" == "worktree "* ]] && worktrees+=("${line#worktree }")
    done < <(env -u GIT_DIR -u GIT_WORK_TREE git -C "$root" worktree list --porcelain 2>/dev/null || true)
  fi
  if ((${#worktrees[@]} == 0)); then
    worktrees=("$root")
  fi

  local lane_rows=""
  lane_rows="$(for wt in "${worktrees[@]}"; do read_lane_rows "$wt/.claude/lane-problems" "$lane_filter"; done)"
  [[ -z "$lane_rows" ]] || printf '%s\n' "$lane_rows"
  [[ -z "$common" ]] || read_buffer_rows "$common/findings-buffer" "$lane_filter" "$lane_rows"
  [[ -z "$diagnostics_dir" ]] || read_diagnostics_rows "$diagnostics_dir" "$lane_filter"
}

main() {
  (($# > 0)) || usage
  case "$1" in
    append)
      shift
      cmd_append "$@"
      ;;
    read)
      shift
      cmd_read "$@"
      ;;
    redact-json)
      shift
      cmd_redact_json "$@"
      ;;
    -h | --help)
      usage
      ;;
    --*)
      cmd_append "$@"
      ;;
    *)
      echo "report-harness-problem: unknown subcommand: $1" >&2
      usage
      ;;
  esac
}

main "$@"
