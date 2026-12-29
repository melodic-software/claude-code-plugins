# shellcheck shell=bash

PRE_PUSH_SYNC_MANIFEST_REPO="${PRE_PUSH_SYNC_MANIFEST_REPO:-melodic-software/claude-code-plugins}"
PRE_PUSH_SYNC_DEST_INDEX="${PRE_PUSH_SYNC_DEST_INDEX:-distribution/dest-paths.json}"
PRE_PUSH_SHELL_PORTABILITY_MAX_LINES="${PRE_PUSH_SHELL_PORTABILITY_MAX_LINES:-1500}"
PRE_PUSH_VOCABULARY_MAX_LINES="${PRE_PUSH_VOCABULARY_MAX_LINES:-10000}"

pre_push_extra::is_vocab_candidate() {
  local p="$1" base="${1##*/}"
  [[ -f "$p" && ! -L "$p" ]] || return 1
  case "$p" in
    docs/upstream/* | docs/standards/*) return 1 ;;
    scripts/check-vocabulary.py | scripts/vocabulary-senses.json | scripts/check-vocabulary.test.sh | scripts/test_check_vocabulary.py | scripts/vocabulary_allowlist_table.py)
      return 1
      ;;
    *) ;;
  esac
  [[ "$base" != CHANGELOG* ]]
}

pre_push_extra::is_skill_size_trigger() {
  case "$1" in
    plugins/*/skills/* | plugins/*/reference/* | scripts/check-skill-size-ratchets.sh | scripts/check-skill-size-ratchets.py | scripts/skill-size-ratchet-baselines/* | scripts/spoke-size-exemptions.txt)
      return 0
      ;;
    *) return 1 ;;
  esac
}

pre_push_extra::is_portability_candidate() {
  local p="$1"
  [[ -f "$p" && ! -L "$p" ]] || return 1
  case "$p" in
    *.sh | *.bash | *.awk | *.jq) shell_portability_scope::includes "$p" ;;
    *) return 1 ;;
  esac
}

pre_push_extra::within_line_cap() {
  local cap="$1" fallback="$2" total=0
  shift 2
  (($# > 0)) || return 1
  [[ "$cap" =~ ^[0-9]+$ ]] || cap="$fallback"
  cap=$((10#$cap))
  ((cap == 0)) && return 0
  total="$(wc -l -- "$@" 2>/dev/null | awk 'END { print $1 + 0 }')"
  ((total <= cap))
}

pre_push_extra::within_portability_line_cap() {
  pre_push_extra::within_line_cap "$PRE_PUSH_SHELL_PORTABILITY_MAX_LINES" 1500 "$@"
}

pre_push_extra::within_vocabulary_line_cap() {
  pre_push_extra::within_line_cap "$PRE_PUSH_VOCABULARY_MAX_LINES" 10000 "$@"
}

pre_push_extra::is_test_lane_trigger() {
  case "$1" in
    *.test.* | test_*.py | */test_*.py | *_test.py | *.Tests.ps1 | scripts/plan-test-lanes.sh | scripts/node-subprojects.txt | scripts/outside-node-packages.txt | scripts/outside-node-exclusions.txt)
      return 0
      ;;
    *) return 1 ;;
  esac
}

pre_push_extra::is_fixture_isolation_candidate() {
  local p="$1"
  [[ -f "$p" && ! -L "$p" ]] || return 1
  case "$p" in
    *.test.sh | test_*.py | */test_*.py | *_test.py | *.test.mjs | *.test.js | *.test.cjs | *.test.ts)
      return 0
      ;;
    *) return 1 ;;
  esac
}

pre_push_extra::is_sync_branch() {
  [[ "${STANDARDS_SYNC_GUARD_EXEMPT:-0}" == "1" ]] && return 0
  local branch
  branch="$(git symbolic-ref --quiet --short HEAD 2>/dev/null || true)"
  case "$branch" in
    chore/standards-sync | chore/standards-sync/* | chore/standards-sync-*) return 0 ;;
    *) return 1 ;;
  esac
}

# Why: a process costs about 50 ms on Windows, so this lookup starts none and returns through <variable>.
pre_push_extra::hook_checkout_file() {
  local variable="$1" common_dir="$2" file="$3" candidate
  local -a candidates=("$common_dir/info/lefthook-remotes/standards-main/$file" "$common_dir"/info/lefthook-remotes/standards-*/"$file")
  [[ -z "${STANDARDS_DIR+x}" ]] || candidates=("${STANDARDS_DIR:+$STANDARDS_DIR/$file}")
  for candidate in "${candidates[@]}"; do
    if [[ -f "$candidate" ]]; then
      printf -v "$variable" '%s' "$candidate"
      return 0
    fi
  done
  return 1
}

pre_push_extra::find_standards_file() {
  local root="$1" file="$2" common_dir="" cand="" found=""
  [[ -n "${STANDARDS_DIR+x}" ]] ||
    common_dir="$(git -C "$root" rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" || common_dir=""
  if pre_push_extra::hook_checkout_file found "$common_dir" "$file"; then
    printf '%s\n' "$found"
    return 0
  fi
  [[ -z "${STANDARDS_DIR+x}" ]] || return 1
  if declare -F standards_cache::dir >/dev/null 2>&1; then
    cand="$(standards_cache::dir "$root" "$file" 2>/dev/null || true)"
    if [[ -n "$cand" && -f "$cand/$file" ]]; then
      printf '%s\n' "$cand/$file"
      return 0
    fi
  fi
  return 1
}

pre_push_extra::read_hook_budget() {
  local file=components/check-defaults/git-hook-budget.sh reader=""
  pre_push_extra::hook_checkout_file reader "$2" "$file" || {
    echo "${0##*/}: the time of this push's checks was not judged, because no standards checkout has $file, which reads the hook budget. Fix: lefthook install --force. Not a fix: a budget written in this script." >&2
    return 1
  }
  # shellcheck source=/dev/null
  . "$reader" && read_git_hook_budget_ms "$1"
}

pre_push_extra::sync_manifest_guard() {
  local root="$1"
  shift
  (($# > 0)) || return 0
  pre_push_extra::is_sync_branch && return 0
  command -v jq >/dev/null 2>&1 || return 0

  local index_file managed_raw line p bad=0
  index_file="$(pre_push_extra::find_standards_file "$root" "$PRE_PUSH_SYNC_DEST_INDEX")" || return 0
  if ! jq -e 'type == "object"' "$index_file" >/dev/null 2>&1; then
    printf 'sync-manifest-guard: malformed JSON in %s\n' "$index_file" >&2
    return 2
  fi
  managed_raw="$(jq -er --arg repo "$PRE_PUSH_SYNC_MANIFEST_REPO" '(.targets[$repo] // [])[]' "$index_file" 2>/dev/null)" || return 0

  local -A managed=()
  while IFS= read -r line; do
    line="${line%$'\r'}"
    [[ -n "$line" ]] && managed["$line"]=1
  done <<<"$managed_raw"

  for p in "$@"; do
    p="${p#./}"
    if [[ -n "${managed[$p]:-}" ]]; then
      printf 'SYNC-MANAGED FILE: %s is distributed from melodic-software/standards (distribution/sync-manifest.yml) — edit it upstream in standards instead of here.\n' "$p"
      bad=1
    fi
  done
  return "$bad"
}

pre_push_extra::plan_test_lanes() {
  local script_dir="$1" base_ref="$2" out rc=0
  out="$(bash "$script_dir/plan-test-lanes.sh" --base "$base_ref" 2>&1)" || rc=$?
  ((rc == 0)) && return 0
  printf '%s\n' "$out"
  if ((rc == 2)); then
    case "$out" in
      *"is a selected Node suite that no lane runs"* | *"which is no suite kind this planner knows"* | *"names a job and no step key"* | *"has no rows"* | *"has no owner directory"*)
        return 1
        ;;
      *) return 2 ;;
    esac
  fi
  return "$rc"
}
