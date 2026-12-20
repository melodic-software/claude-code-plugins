#!/usr/bin/env bash
set -uo pipefail

PROG="lane-runs.sh"
EXIT_LIVE_LEASE=4
REQUIRED_PARAMS="catalog_version conflict_criteria_version prompt_digest harness_version target_model scope opinion no_stopping_condition"
MARKER_PREFIX="<!-- audit-instructions lane-complete"
VERIFY_MARKER_PREFIX="<!-- audit-instructions verify-complete"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RUN_STATE="$SCRIPT_DIR/../../audit-pass/scripts/run-state.sh"

die() {
  printf '%s: %s\n' "$PROG" "$1" >&2
  exit 2
}

usage() {
  cat <<'EOF'
lane-runs.sh: size, digest and resume audit-instructions' Phase B lanes.

  lane-runs.sh partition --window-tokens <n> --fraction <f> --bytes-per-token <b>
      stdin `<group>\t<unit>\t<path>` rows; prints the budget header, split lines,
      `lane\t<id>\t<bytes>\t<members>` and `file\t<id>\t<path>` rows
  lane-runs.sh digest --partition-digest <d> --param <key>=<value>... -- <file>...
      prints `sha256:<hex>`; every key in REQUIRED_PARAMS must be given
  lane-runs.sh inputs --run-dir <dir> --bytes-per-token <b> --catalog <file>...
      stdin partition output; writes <dir>/lane-inputs.tsv with each lane's
      catalog-versus-surface (memory-layer, other) bytes, estimated tokens and
      catalog share, and prints its path
  lane-runs.sh marker --lane <id> --digest <d>
      prints the completion marker a lane report must end with
  lane-runs.sh verify-marker --lane <id> --report <file>...
      prints the verify completion marker stamped with the lane report(s)' sha256 digest
  lane-runs.sh verify-check --run-dir <dir> [--lane <id>]... [--lanes-from <file>] [--class-batch <name>:<lane1>[,<lane2>...]]...
      checks required lanes/<id>.verify.md (and class-batched lanes/<name>.verify.md)
      against their lane report(s) for missing, stale-mtime, incomplete, or digest-mismatch;
      when no --lane/--lanes-from/--class-batch is given, checks every lanes/<id>.md;
      exits 0 when all current, 1 when any needs re-verification
  lane-runs.sh plan --run-dir <dir>
      stdin `<lane-id>\t<digest>` rows; prints `<lane-id>\t<reuse|rerun>\t<reason>`
  lane-runs.sh latest --runs-dir <dir>
      prints the newest run id under the runs directory
  lane-runs.sh attach --run-dir <dir>
      prints `verdict=<stale|released|missing>` and `next_epoch=<n>`; refuses a live lease

Exit: 0 success; 1 `latest` found no run; 2 usage error, or no sha256sum or
shasum for `partition` and `digest`; 4 `attach` refused a live lease.
EOF
}

HASHER=()
require_hasher() {
  if command -v sha256sum >/dev/null 2>&1; then
    HASHER=(sha256sum)
  elif command -v shasum >/dev/null 2>&1; then
    HASHER=(shasum -a 256)
  else
    die "neither sha256sum nor shasum is on PATH"
  fi
}

sha256_stdin() {
  "${HASHER[@]}" | awk '{print $1}'
}

require_positive_number() {
  local name="$1" value="$2"
  if [[ ! "$value" =~ ^[0-9]+([.][0-9]+)?$ ]] || awk -v v="$value" 'BEGIN{exit !(v <= 0)}'; then
    die "$name must be a positive number: $value"
  fi
}

lane_id_for() {
  local first="$1" members="$2" slug
  slug=$(printf '%s' "$first" | tr '/' '.' | tr -c 'A-Za-z0-9_.-' '-')
  slug="${slug#[.-]}"
  printf '%s-%s' "${slug:-lane}" "$(printf '%s' "$members" | sha256_stdin | cut -c1-8)"
}

cmd_partition() {
  local window="" fraction="" bpt=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --window-tokens)
        [[ $# -ge 2 ]] || die "--window-tokens needs a value"
        window="$2"
        shift 2
        ;;
      --fraction)
        [[ $# -ge 2 ]] || die "--fraction needs a value"
        fraction="$2"
        shift 2
        ;;
      --bytes-per-token)
        [[ $# -ge 2 ]] || die "--bytes-per-token needs a value"
        bpt="$2"
        shift 2
        ;;
      *) die "unknown argument to partition: $1" ;;
    esac
  done
  [[ -n "$window" && -n "$fraction" && -n "$bpt" ]] ||
    die "partition needs --window-tokens, --fraction, and --bytes-per-token"
  [[ "$window" =~ ^[0-9]+$ && "$window" -gt 0 ]] || die "--window-tokens must be a positive integer: $window"
  require_positive_number "--fraction" "$fraction"
  awk -v f="$fraction" 'BEGIN{exit !(f > 1)}' && die "--fraction must be at most 1: $fraction"
  require_positive_number "--bytes-per-token" "$bpt"

  local rows="" group unit path bytes lines total_bytes=0 total_lines=0
  while IFS=$'\t' read -r group unit path || [[ -n "${group:-}" ]]; do
    [[ -z "${group:-}" ]] && continue
    [[ -n "${unit:-}" && -n "${path:-}" ]] || die "input row needs <group>\\t<unit>\\t<path>: $group"
    [[ -f "$path" ]] || die "no such file: $path"
    bytes=$(wc -c <"$path" | tr -d ' ')
    lines=$(wc -l <"$path" | tr -d ' ')
    total_bytes=$((total_bytes + bytes))
    total_lines=$((total_lines + lines))
    rows+="$group"$'\t'"$unit"$'\t'"$path"$'\t'"$bytes"$'\n'
  done
  [[ -n "$rows" ]] || die "partition read no input rows"

  local budget_tokens budget_bytes bytes_per_line budget_lines
  budget_tokens=$(awk -v w="$window" -v f="$fraction" 'BEGIN{printf "%d", w * f}')
  budget_bytes=$(awk -v t="$budget_tokens" -v b="$bpt" 'BEGIN{printf "%d", t * b}')
  [[ "$budget_bytes" -gt 0 ]] || die "the budget rounds to zero bytes"
  bytes_per_line=$(awk -v b="$total_bytes" -v l="$total_lines" 'BEGIN{if (l < 1) l = 1; printf "%.1f", b / l}')
  budget_lines=$(awk -v b="$budget_bytes" -v p="$bytes_per_line" 'BEGIN{if (p <= 0) p = 1; printf "%d", b / p}')

  rows=$(printf '%s' "$rows" | LC_ALL=C sort -t $'\t' -k1,1 -k2,2 -k3,3)

  local plan
  plan=$(printf '%s\n' "$rows" | awk -F '\t' -v budget="$budget_bytes" '
    {
      g = $1; u = $2
      if (!(g in gbytes)) { gorder[++ng] = g }
      gbytes[g] += $4
      key = g SUBSEP u
      if (!(key in ubytes)) { uorder[g, ++nu[g]] = u }
      ubytes[key] += $4
    }
    function close_lane() {
      if (cur_members != "") { print "L\t" cur_bytes "\t" cur_members; nl++ }
      cur_members = ""; cur_bytes = 0
    }
    END {
      cur_members = ""; cur_bytes = 0
      for (i = 1; i <= ng; i++) {
        g = gorder[i]
        if (gbytes[g] <= budget) {
          if (cur_members != "" && cur_bytes + gbytes[g] > budget) close_lane()
          cur_members = (cur_members == "" ? g : cur_members "," g)
          cur_bytes += gbytes[g]
          continue
        }
        close_lane()
        before = nl
        for (j = 1; j <= nu[g]; j++) {
          u = uorder[g, j]; b = ubytes[g SUBSEP u]
          if (b > budget) print "O\t" g "/" u
          if (cur_members != "" && cur_bytes + b > budget) close_lane()
          cur_members = (cur_members == "" ? g "/" u : cur_members "," g "/" u)
          cur_bytes += b
        }
        close_lane()
        print "S\t" g "\t" (nl - before)
      }
      close_lane()
    }')

  local lane_rows="" split_rows="" over_rows="" file_rows="" kind a b members id first n=0
  while IFS=$'\t' read -r kind a b; do
    case "$kind" in
      L)
        members="$b"
        first="${members%%,*}"
        id=$(lane_id_for "$first" "$members")
        lane_rows+="lane"$'\t'"$id"$'\t'"$a"$'\t'"$members"$'\n'
        n=$((n + 1))
        local m
        IFS=',' read -r -a member_list <<<"$members"
        for m in "${member_list[@]}"; do
          while IFS=$'\t' read -r group unit path bytes; do
            if [[ "$m" == "$group" || "$m" == "$group/$unit" ]]; then
              file_rows+="file"$'\t'"$id"$'\t'"$path"$'\n'
            fi
          done <<<"$rows"
        done
        ;;
      S) split_rows+="split=$a:$b"$'\n' ;;
      O) over_rows+="over_budget=$a"$'\n' ;;
      "") ;;
      *)
        printf 'lane-runs: unknown plan row kind %s\n' "$kind" >&2
        return 1
        ;;
    esac
  done <<<"$plan"

  local partition_digest
  partition_digest="sha256:$(printf '%s' "$lane_rows$file_rows" | sha256_stdin)"

  printf 'budget_tokens=%s\n' "$budget_tokens"
  printf 'budget_bytes=%s\n' "$budget_bytes"
  printf 'bytes_per_line=%s\n' "$bytes_per_line"
  printf 'budget_lines=%s\n' "$budget_lines"
  printf 'lanes=%s\n' "$n"
  printf 'partition_digest=%s\n' "$partition_digest"
  printf '%s' "$split_rows$over_rows$lane_rows$file_rows"
}

cmd_digest() {
  local partition="" params=() files=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --partition-digest)
        [[ $# -ge 2 ]] || die "--partition-digest needs a value"
        partition="$2"
        shift 2
        ;;
      --param)
        [[ $# -ge 2 ]] || die "--param needs <key>=<value>"
        [[ "$2" == *=* && "${2%%=*}" =~ ^[a-z_]+$ ]] || die "--param must be <key>=<value> with a lowercase key: $2"
        params+=("$2")
        shift 2
        ;;
      --)
        shift
        files=("$@")
        break
        ;;
      *) die "unknown argument to digest: $1" ;;
    esac
  done
  [[ -n "$partition" ]] || die "digest needs --partition-digest"
  [[ ${#files[@]} -gt 0 ]] || die "digest needs at least one file after --"

  local key p keys=" " missing=""
  for p in "${params[@]}"; do
    keys+="${p%%=*} "
  done
  for key in $REQUIRED_PARAMS; do
    [[ "$keys" == *" $key "* ]] || missing+=" $key"
  done
  [[ -z "$missing" ]] || die "digest is missing required --param keys:$missing"

  local f body=""
  for f in "${files[@]}"; do
    [[ -f "$f" ]] || die "no such file: $f"
    body+="file"$'\t'"$f"$'\t'"$(sha256_stdin <"$f")"$'\n'
  done
  body+="partition"$'\t'"$partition"$'\n'
  body+=$(printf '%s\n' "${params[@]}" | LC_ALL=C sort | sed 's/^/param\t/')
  printf 'sha256:%s\n' "$(printf '%s\n' "$body" | sha256_stdin)"
}

is_memory_surface() {
  case "$1" in
    CLAUDE.md | CLAUDE.local.md | AGENTS.md | */CLAUDE.md | */CLAUDE.local.md | */AGENTS.md | .claude/rules/* | */.claude/rules/*) return 0 ;;
    *) return 1 ;;
  esac
}

cmd_inputs() {
  local run_dir="" bpt="" catalogs=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --run-dir)
        [[ $# -ge 2 ]] || die "--run-dir needs a path"
        run_dir="$2"
        shift 2
        ;;
      --bytes-per-token)
        [[ $# -ge 2 ]] || die "--bytes-per-token needs a value"
        bpt="$2"
        shift 2
        ;;
      --catalog)
        [[ $# -ge 2 ]] || die "--catalog needs a path"
        catalogs+=("$2")
        shift 2
        ;;
      *) die "unknown argument to inputs: $1" ;;
    esac
  done
  [[ -n "$run_dir" && -n "$bpt" ]] || die "inputs needs --run-dir and --bytes-per-token"
  [[ ${#catalogs[@]} -gt 0 ]] || die "inputs needs at least one --catalog"
  [[ -d "$run_dir" ]] || die "no such run directory: $run_dir"
  require_positive_number "--bytes-per-token" "$bpt"

  local f catalog_bytes=0
  for f in "${catalogs[@]}"; do
    [[ -f "$f" ]] || die "no such catalog file: $f"
    catalog_bytes=$((catalog_bytes + $(wc -c <"$f" | tr -d ' ')))
  done

  local kind id path bytes class rows=""
  while IFS=$'\t' read -r kind id path _ || [[ -n "${kind:-}" ]]; do
    [[ "${kind:-}" == "file" ]] || continue
    [[ -n "${id:-}" && -n "${path:-}" ]] || die "file row needs file\\t<lane-id>\\t<path>: $id"
    [[ -f "$path" ]] || die "no such file: $path"
    bytes=$(wc -c <"$path" | tr -d ' ')
    class=other
    is_memory_surface "$path" && class=memory
    rows+="$id"$'\t'"$class"$'\t'"$bytes"$'\n'
  done
  [[ -n "$rows" ]] || die "inputs read no file rows"

  local out="$run_dir/lane-inputs.tsv" tmp
  tmp=$(mktemp "$run_dir/.lane-inputs.XXXXXX") || die "cannot write under the run directory: $run_dir"
  {
    printf 'lane\tcatalog_bytes\tmemory_surface_bytes\tother_surface_bytes\tcatalog_tokens\tsurface_tokens\tcatalog_share\n'
    printf '%s' "$rows" | awk -F '\t' -v cat="$catalog_bytes" -v bpt="$bpt" '
      {
        if (!($1 in seen)) { seen[$1] = 1; ids[++n] = $1 }
        if ($2 == "memory") mem[$1] += $3; else other[$1] += $3
      }
      END {
        for (i = 1; i <= n; i++) {
          id = ids[i]; surface = mem[id] + other[id]
          printf "%s\t%d\t%d\t%d\t%.0f\t%.0f\t%.4f\n", id, cat, mem[id], other[id],
            cat / bpt, surface / bpt, (cat + surface > 0 ? cat / (cat + surface) : 0)
        }
      }' | LC_ALL=C sort -t $'\t' -k1,1
  } >"$tmp"
  if ! mv "$tmp" "$out"; then
    rm -f "$tmp"
    die "cannot write $out"
  fi
  printf '%s\n' "$out"
}

marker_line() {
  printf '%s lane=%s digest=%s -->' "$MARKER_PREFIX" "$1" "$2"
}

verify_marker_line() {
  printf '%s lane=%s report_digest=%s -->' "$VERIFY_MARKER_PREFIX" "$1" "$2"
}

verify_reports_digest() {
  local -a reports=("$@")
  if [[ ${#reports[@]} -eq 1 ]]; then
    printf 'sha256:%s' "$(sha256_stdin <"${reports[0]}")"
    return 0
  fi
  local r base body=""
  for r in "${reports[@]}"; do
    base="${r##*/}"
    body+="$base"$'\t'"$(sha256_stdin <"$r")"$'\n'
  done
  printf 'sha256:%s' "$(printf '%s' "$body" | LC_ALL=C sort | sha256_stdin)"
}

cmd_verify_marker() {
  local lane=""
  local -a reports=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --lane)
        [[ $# -ge 2 ]] || die "--lane needs a value"
        lane="$2"
        shift 2
        ;;
      --report)
        [[ $# -ge 2 ]] || die "--report needs a file path"
        reports+=("$2")
        shift 2
        ;;
      *) die "unknown argument to verify-marker: $1" ;;
    esac
  done
  [[ -n "$lane" && ${#reports[@]} -gt 0 ]] || die "verify-marker needs --lane and at least one --report"
  local r
  for r in "${reports[@]}"; do
    [[ -f "$r" ]] || die "no such lane report: $r"
  done
  local digest
  digest="$(verify_reports_digest "${reports[@]}")"
  verify_marker_line "$lane" "$digest"
  printf '\n'
}

check_verify_target() {
  local run_dir="$1" target="$2"
  shift 2
  local -a reports=("$@")
  local verify="$run_dir/lanes/$target.verify.md"
  if [[ ! -f "$verify" ]]; then
    printf '%s\treverify\tmissing\n' "$target"
    return 1
  fi
  local digest expected last r
  digest="$(verify_reports_digest "${reports[@]}")"
  expected="$(verify_marker_line "$target" "$digest")"
  last="$(awk 'NF {l = $0} END {print l}' "$verify")"
  if [[ "$last" != "$expected" ]]; then
    if [[ "$last" == "$VERIFY_MARKER_PREFIX lane=$target report_digest="*" -->" ]]; then
      printf '%s\treverify\tdigest-mismatch\n' "$target"
    else
      printf '%s\treverify\tincomplete\n' "$target"
    fi
    return 1
  fi
  for r in "${reports[@]}"; do
    if [[ "$verify" -ot "$r" ]]; then
      printf '%s\treverify\tstale-mtime\n' "$target"
      return 1
    fi
  done
  printf '%s\tcurrent\tverified\n' "$target"
  return 0
}

cmd_verify_check() {
  local run_dir="" lanes_from="" explicit=0
  local -a required_lanes=() class_batches=()
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --run-dir)
        [[ $# -ge 2 ]] || die "--run-dir needs a path"
        run_dir="$2"
        shift 2
        ;;
      --lane)
        [[ $# -ge 2 ]] || die "--lane needs a lane id"
        [[ "$2" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]] || die "lane id must be a plain path segment: $2"
        required_lanes+=("$2")
        explicit=1
        shift 2
        ;;
      --lanes-from)
        [[ $# -ge 2 ]] || die "--lanes-from needs a file path"
        lanes_from="$2"
        explicit=1
        shift 2
        ;;
      --class-batch)
        [[ $# -ge 2 ]] || die "--class-batch needs <name>:<lane1>[,<lane2>...]"
        class_batches+=("$2")
        explicit=1
        shift 2
        ;;
      *) die "unknown argument to verify-check: $1" ;;
    esac
  done
  [[ -n "$run_dir" ]] || die "verify-check needs --run-dir"
  [[ -d "$run_dir/lanes" ]] || die "no lanes directory under: $run_dir"

  if [[ -n "$lanes_from" ]]; then
    [[ -f "$lanes_from" ]] || die "no such lanes file: $lanes_from"
    local line
    while IFS= read -r line || [[ -n "$line" ]]; do
      line="${line%$'\r'}"
      [[ -z "$line" || "$line" == \#* ]] && continue
      [[ "$line" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]] || die "lane id must be a plain path segment: $line"
      required_lanes+=("$line")
    done <"$lanes_from"
  fi

  local report lane stale=0
  if [[ "$explicit" -eq 0 ]]; then
    for report in "$run_dir/lanes"/*.md; do
      [[ -f "$report" ]] || continue
      case "$report" in
        *.verify.md) continue ;;
        *) ;;
      esac
      lane="${report##*/}"
      lane="${lane%.md}"
      check_verify_target "$run_dir" "$lane" "$report" || stale=1
    done
    return "$stale"
  fi

  for lane in ${required_lanes[@]+"${required_lanes[@]}"}; do
    report="$run_dir/lanes/$lane.md"
    [[ -f "$report" ]] || die "no such lane report: $report"
    check_verify_target "$run_dir" "$lane" "$report" || stale=1
  done

  local spec batch_name batch_lanes_str member
  for spec in ${class_batches[@]+"${class_batches[@]}"}; do
    [[ "$spec" == *:* ]] || die "--class-batch must be <name>:<lane1>[,<lane2>...]: $spec"
    batch_name="${spec%%:*}"
    batch_lanes_str="${spec#*:}"
    [[ "$batch_name" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]] || die "batch name must be a plain path segment: $batch_name"
    [[ -n "$batch_lanes_str" ]] || die "--class-batch needs at least one lane id: $spec"
    local -a batch_lanes=() batch_reports=()
    IFS=',' read -r -a batch_lanes <<<"$batch_lanes_str"
    for member in "${batch_lanes[@]}"; do
      [[ "$member" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]] || die "lane id must be a plain path segment: $member"
      report="$run_dir/lanes/$member.md"
      [[ -f "$report" ]] || die "no such lane report: $report"
      batch_reports+=("$report")
    done
    check_verify_target "$run_dir" "$batch_name" "${batch_reports[@]}" || stale=1
  done
  return "$stale"
}

cmd_marker() {
  local lane="" digest=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --lane)
        [[ $# -ge 2 ]] || die "--lane needs a value"
        lane="$2"
        shift 2
        ;;
      --digest)
        [[ $# -ge 2 ]] || die "--digest needs a value"
        digest="$2"
        shift 2
        ;;
      *) die "unknown argument to marker: $1" ;;
    esac
  done
  [[ -n "$lane" && -n "$digest" ]] || die "marker needs --lane and --digest"
  marker_line "$lane" "$digest"
  printf '\n'
}

cmd_plan() {
  local run_dir=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --run-dir)
        [[ $# -ge 2 ]] || die "--run-dir needs a path"
        run_dir="$2"
        shift 2
        ;;
      *) die "unknown argument to plan: $1" ;;
    esac
  done
  [[ -n "$run_dir" ]] || die "plan needs --run-dir"

  local lane digest report last
  while IFS=$'\t' read -r lane digest || [[ -n "${lane:-}" ]]; do
    [[ -z "${lane:-}" ]] && continue
    [[ "$lane" =~ ^[A-Za-z0-9][A-Za-z0-9_.-]*$ ]] || die "lane id must be a plain path segment: $lane"
    [[ -n "${digest:-}" ]] || die "plan row needs <lane-id>\\t<digest>: $lane"
    report="$run_dir/lanes/$lane.md"
    if [[ ! -f "$report" ]]; then
      printf '%s\trerun\tmissing\n' "$lane"
      continue
    fi
    last=$(awk 'NF {l = $0} END {print l}' "$report")
    if [[ "$last" == "$(marker_line "$lane" "$digest")" ]]; then
      printf '%s\treuse\tcomplete\n' "$lane"
    elif [[ "$last" == "$MARKER_PREFIX lane=$lane digest="*" -->" ]]; then
      printf '%s\trerun\tdigest-changed\n' "$lane"
    else
      printf '%s\trerun\tincomplete\n' "$lane"
    fi
  done
}

cmd_latest() {
  local runs_dir=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --runs-dir)
        [[ $# -ge 2 ]] || die "--runs-dir needs a path"
        runs_dir="$2"
        shift 2
        ;;
      *) die "unknown argument to latest: $1" ;;
    esac
  done
  [[ -n "$runs_dir" ]] || die "latest needs --runs-dir"
  local d name newest=""
  if [[ -d "$runs_dir" ]]; then
    for d in "$runs_dir"/*/; do
      [[ -d "$d" ]] || continue
      name="${d%/}"
      name="${name##*/}"
      [[ "$name" =~ ^[0-9]{8}T[0-9]{6}Z$ ]] || continue
      [[ "$name" > "$newest" ]] && newest="$name"
    done
  fi
  if [[ -z "$newest" ]]; then
    printf '%s: no run under %s\n' "$PROG" "$runs_dir" >&2
    return 1
  fi
  printf '%s\n' "$newest"
}

lease_field() {
  awk -v k="$2" 'index($0, k "=") == 1 {print substr($0, length(k) + 2)}' "$1"
}

cmd_attach() {
  local run_dir=""
  while [[ $# -gt 0 ]]; do
    case "$1" in
      --run-dir)
        [[ $# -ge 2 ]] || die "--run-dir needs a path"
        run_dir="$2"
        shift 2
        ;;
      *) die "unknown argument to attach: $1" ;;
    esac
  done
  [[ -n "$run_dir" ]] || die "attach needs --run-dir"
  [[ -f "$RUN_STATE" ]] || die "cannot find audit-pass run-state.sh at: $RUN_STATE"

  local verdict epoch
  verdict=$(bash "$RUN_STATE" lease classify --run-dir "$run_dir") || die "run-state.sh lease classify failed for: $run_dir"
  if [[ "$verdict" == "live" ]]; then
    printf '%s: refusing to attach: the run at %s holds a live lease (heartbeat_at=%s, stale_after_s=%s); resume once it is released or older than stale_after_s\n' \
      "$PROG" "$run_dir" \
      "$(lease_field "$run_dir/lease" heartbeat_at_iso)" \
      "$(lease_field "$run_dir/lease" stale_after_s)" >&2
    return "$EXIT_LIVE_LEASE"
  fi
  epoch=0
  if [[ -f "$run_dir/lease" ]]; then
    epoch=$(lease_field "$run_dir/lease" owner_epoch)
    [[ "$epoch" =~ ^[0-9]+$ ]] || epoch=0
  fi
  printf 'verdict=%s\n' "$verdict"
  printf 'next_epoch=%s\n' "$((epoch + 1))"
}

main() {
  [[ $# -ge 1 ]] || {
    usage >&2
    exit 2
  }
  local command="$1"
  shift
  case "$command" in
    -h | --help) usage ;;
    partition) require_hasher && cmd_partition "$@" ;;
    digest) require_hasher && cmd_digest "$@" ;;
    inputs) cmd_inputs "$@" ;;
    marker) cmd_marker "$@" ;;
    verify-marker) require_hasher && cmd_verify_marker "$@" ;;
    verify-check) require_hasher && cmd_verify_check "$@" ;;
    plan) cmd_plan "$@" ;;
    latest) cmd_latest "$@" ;;
    attach) cmd_attach "$@" ;;
    *) die "unknown command: $command" ;;
  esac
}

main "$@"
