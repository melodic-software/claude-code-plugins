#!/usr/bin/env bash
set -euo pipefail
shopt -s inherit_errexit

usage() {
  cat >&2 <<'EOF'
usage:
  report-harness-problem.sh [append] --lane <lane> --kind <kind> --summary <detail>
      [--tool <path-or-tool>] [--repo <owner/repo>] [--run-id <id>] [--stage <stage>]
      [--silent-failure] [--root <dir>] [--jsonl-out <path>] [--bridge-findings-buffer]
      [--keep <N>]
  report-harness-problem.sh read [--root <dir>] [--lane <lane>]
EOF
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
    *) return 1 ;;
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

redact_and_cap() {
  local raw="$1" max_len="${2:-300}"
  jq -rn --arg s "$raw" --argjson cap "$max_len" '
    $s
    | gsub("[\u0000-\u001f\u007f]"; " ")
    | gsub("[[:space:]]+"; " ")
    | sub("^ "; "") | sub(" $"; "")
    | gsub("-----BEGIN [A-Z0-9 ]+PRIVATE KEY-----.*"; "[REDACTED]")
    | gsub("github_pat_[A-Za-z0-9_]{16,}"; "[REDACTED]")
    | gsub("gh[pousr]_[A-Za-z0-9_]{16,}"; "[REDACTED]")
    | gsub("sk-(ant-)?[A-Za-z0-9_-]{16,}"; "[REDACTED]")
    | gsub("AIza[A-Za-z0-9_-]{20,}"; "[REDACTED]")
    | gsub("AKIA[0-9A-Z]{16}"; "[REDACTED]")
    | gsub("(?i)(Bearer|Basic)[[:space:]]+[A-Za-z0-9._~+/=-]{8,}"; "[REDACTED]")
    | gsub("(?i)(token|secret|password|passwd|api[_-]?key|access[_-]?token|auth[_-]?token|client[_-]?secret)[[:space:]]*[:=][[:space:]]*[^[:space:],;]+"; "[REDACTED]")
    | if length > $cap then .[:($cap - 3)] + "..." else . end
  '
}

resolve_root() {
  local given="$1"
  if [[ -n "$given" ]]; then
    [[ -d "$given" ]] || {
      echo "report-harness-problem: root directory does not exist: $given" >&2
      exit 2
    }
    (cd "$given" && pwd -P)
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

append_line_atomic() {
  local target="$1" line="$2" parent lockfile
  parent="$(dirname "$target")"
  ensure_not_symlink "$parent"
  mkdir -p "$parent"
  ensure_not_symlink "$target"
  lockfile="$parent/.lock"
  ensure_not_symlink "$lockfile"
  if command -v flock >/dev/null 2>&1; then
    (
      flock -x 9
      printf '%s\n' "$line" >>"$target"
    ) 9>"$lockfile"
  else
    printf '%s\n' "$line" >>"$target"
  fi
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
      if [[ "$stem" =~ ^([0-9]{8}T[0-9]{6}Z)-([0-9]+)$ ]]; then
        printf '%s-%010d\t%s\n' "${BASH_REMATCH[1]}" "$((10#${BASH_REMATCH[2]}))" "$base"
      else
        printf '%s-0000000000\t%s\n' "$stem" "$base"
      fi
    done | LC_ALL=C sort -r | cut -f2-
  )
  local count="${#files[@]}" i
  if ((count <= keep)); then
    return 0
  fi
  for ((i = keep; i < count; i++)); do
    rm -f -- "$dir/${files[i]}"
  done
}

claim_and_prune_lane_file() {
  local dir="$1" stamp="$2" lane="$3" keep="$4" payload="$5" tmp="$6"
  local seq target
  seq="$(next_seq_for_stamp "$dir" "$stamp" "$lane")"
  while :; do
    target="$dir/${stamp}-$(printf '%04d' "$seq")-${lane}.json"
    if ln "$tmp" "$target" 2>/dev/null; then
      rm -f -- "$tmp"
      break
    fi
    if [[ ! -e "$target" ]]; then
      if (
        set -o noclobber
        printf '%s\n' "$payload" >"$target"
      ) 2>/dev/null; then
        rm -f -- "$tmp"
        break
      fi
    fi
    seq=$((seq + 1))
  done
  prune_lane_files "$dir" "$lane" "$keep"
  printf '%s\n' "$target"
}

cmd_append() {
  local lane="" kind="" summary="" tool="unknown" repo="" run_id="" stage=""
  local silent_failure="false" root_arg="" jsonl_out="" bridge_buffer="false" keep="20"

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
        summary="$2"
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

  [[ -n "$lane" && -n "$kind" && -n "$summary" ]] || usage
  if [[ ! "$lane" =~ ^[A-Za-z0-9._-]+$ || "$lane" == "." || "$lane" == ".." ]]; then
    echo "report-harness-problem: invalid --lane: $lane" >&2
    exit 2
  fi
  if [[ ! "$keep" =~ ^[1-9][0-9]*$ ]]; then
    echo "report-harness-problem: --keep must be a positive integer: $keep" >&2
    exit 2
  fi

  local category="" loop_kind=""
  set +e
  category="$(kind_to_category "$kind")"
  local cat_rc=$?
  set -e
  if ((cat_rc != 0)); then
    echo "report-harness-problem: unsupported --kind: $kind" >&2
    exit 2
  fi
  loop_kind="$(category_to_loop_kind "$kind")"
  if [[ "$category" == "silent-failure" ]]; then
    silent_failure="true"
  fi

  local clean_summary clean_tool clean_repo clean_run_id clean_stage
  clean_summary="$(redact_and_cap "$summary" 300)"
  [[ -n "$clean_summary" ]] || {
    echo "report-harness-problem: --summary is empty after sanitization" >&2
    exit 2
  }
  clean_tool="$(redact_and_cap "$tool" 120)"
  clean_repo="$(redact_and_cap "$repo" 120)"
  clean_run_id="$(redact_and_cap "$run_id" 120)"
  clean_stage="$(redact_and_cap "$stage" 80)"

  local flat_entry
  flat_entry="$(redact_and_cap "${loop_kind}: ${clean_summary}" 300)"

  local root common now_iso stamp
  root="$(resolve_root "$root_arg")"
  common="$(git_common_dir_for "$root")"
  now_iso="$(date -u +%Y-%m-%dT%H:%M:%SZ)"
  stamp="$(date -u +%Y%m%dT%H%M%SZ)"

  local problem_obj
  problem_obj="$(jq -cn \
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
      schema: "harness-problem.v1",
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
    --arg lane "$lane" \
    --arg repo "$clean_repo" \
    --arg written_at "$now_iso" \
    --arg flat "$flat_entry" \
    --argjson problem "$problem_obj" \
    '{
      schema: "loop-lane/harness-problems@1",
      lane: $lane,
      repo: $repo,
      written_at: $written_at,
      harnessProblems: [$flat],
      problems: [$problem]
    }')"

  local claude_dir="$root/.claude"
  local problems_dir="$claude_dir/lane-problems"
  ensure_not_symlink "$claude_dir"
  ensure_not_symlink "$problems_dir"
  mkdir -p "$problems_dir"
  ensure_exclude_entry "$common"

  local tmp lockfile target
  tmp="$(mktemp "$problems_dir/.tmp.${lane}.XXXXXX")"
  printf '%s\n' "$payload" >"$tmp"
  lockfile="$problems_dir/.lock"
  ensure_not_symlink "$lockfile"
  if command -v flock >/dev/null 2>&1; then
    target="$(
      {
        flock -x 9
        claim_and_prune_lane_file "$problems_dir" "$stamp" "$lane" "$keep" "$payload" "$tmp"
      } 9>"$lockfile"
    )"
  else
    target="$(claim_and_prune_lane_file "$problems_dir" "$stamp" "$lane" "$keep" "$payload" "$tmp")"
  fi

  if [[ -n "$jsonl_out" ]]; then
    append_line_atomic "$jsonl_out" "$problem_obj"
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
      --argjson problem "$problem_obj" \
      '{obs_id: $obs_id, ts: $ts, producer: $producer, kind: "harness-problem", problem: $problem}')"
    append_line_atomic "$fb_file" "$fb_row"
  fi

  printf '%s\n' "$target"
}

cmd_read() {
  local root_arg="" lane_filter=""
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

  local f
  for wt in "${worktrees[@]}"; do
    local dir="$wt/.claude/lane-problems"
    [[ -d "$dir" && ! -L "$dir" ]] || continue
    while IFS= read -r f; do
      [[ -n "$f" && -f "$f" && ! -L "$f" ]] || continue
      jq -c --arg source "lane-problems" --arg file "$f" --arg lf "$lane_filter" '
        select($lf == "" or .lane == $lf)
        | if (.problems | type == "array") and (.problems | length > 0) then
            .problems[] | . + {source: $source, file: $file}
          else
            . as $doc
            | (.harnessProblems // [])[]
            | {
                schema: "harness-problem.v1",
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
  done

  if [[ -n "$common" ]]; then
    local fb_file="$common/findings-buffer/findings.jsonl"
    if [[ -f "$fb_file" && ! -L "$fb_file" && ! -L "$common/findings-buffer" ]]; then
      jq -c --arg source "findings-buffer" --arg file "$fb_file" --arg lf "$lane_filter" '
        if (.kind? == "harness-problem") and (.problem | type == "object") then
          select($lf == "" or .problem.lane == $lf)
          | .problem + {source: $source, file: $file, obs_id: .obs_id}
        else
          select($lf == "")
          | {
              schema: "harness-problem.v1",
              category: "other",
              kind: (.kind // "finding"),
              tool: (.producer // "findings-buffer"),
              silentFailure: false,
              summary: (.summary // .note // .message // (. | tostring) | .[0:300]),
              runId: "",
              stage: "",
              lane: (.producer // "findings-buffer"),
              repo: (.repo // ""),
              recordedAt: (.ts // ""),
              source: $source,
              file: $file,
              obs_id: (.obs_id // "")
            }
        end
      ' "$fb_file" 2>/dev/null || true
    fi
  fi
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
