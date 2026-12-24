#!/usr/bin/env bash
set -uo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

usage() {
  cat <<'EOF'
Usage: audit.sh [--repo <dir>] [--json] [--unattended] [--scopes] [--entry-diff] [--lint] [--managed] [--block] [--oracle] [--critique]

  (no flags)    every read-only stage: inventory, merge, entry diff, plane lint,
                managed conformance, autoMode block lint
  --repo <dir>  anchor project and local settings discovery at <dir> (read-only;
                user and managed surfaces stay read-only as usual)
  --json        emit a candidate-handoff/v1 JSON envelope on stdout
  --unattended  strictly read-only unattended run (rejects --oracle; fails open
                into gaps[] under --json when a stage cannot run)
  --scopes      surface records only, no rule inventory and no downstream stage
  --entry-diff  inventory, merge, and the auto-mode entry diff
  --lint        inventory and the permission-plane lint
  --managed     inventory and the managed-conformance report
  --block       the autoMode block lint only (reads the CLI, not the inventory)
  --oracle      with --entry-diff, cross-check against the harness's own drop
                narration. SPAWNS A REAL `claude -p` SESSION. Never fires unless
                passed explicitly.
  --critique    with --block, add `claude auto-mode critique`. Slow, and known to
                truncate or return nothing while exiting 0.
  -h, --help    this message
EOF
}

want_scopes=0 want_entry=0 want_lint=0 want_managed=0 want_block=0
oracle=0 critique=0 narrowed=0 json_out=0 unattended=0
repo_dir=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --repo)
      if [[ $# -lt 2 || -z "$2" ]]; then
        echo "ERROR: --repo requires a directory path" >&2
        usage >&2
        exit 2
      fi
      repo_dir="$2"
      shift
      ;;
    --repo=*)
      repo_dir="${1#--repo=}"
      if [[ -z "$repo_dir" ]]; then
        echo "ERROR: --repo requires a directory path" >&2
        usage >&2
        exit 2
      fi
      ;;
    --json) json_out=1 ;;
    --unattended) unattended=1 ;;
    --scopes) want_scopes=1 narrowed=1 ;;
    --entry-diff) want_entry=1 narrowed=1 ;;
    --lint) want_lint=1 narrowed=1 ;;
    --managed) want_managed=1 narrowed=1 ;;
    --block) want_block=1 narrowed=1 ;;
    --oracle) oracle=1 ;;
    --critique) critique=1 ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "ERROR: unknown argument '$1'" >&2
      usage >&2
      exit 2
      ;;
  esac
  shift
done

if [[ -n "$repo_dir" && ! -d "$repo_dir" ]]; then
  echo "ERROR: --repo directory does not exist: $repo_dir" >&2
  exit 2
fi

if [[ "$unattended" -eq 1 && "$oracle" -eq 1 ]]; then
  echo "ERROR: --oracle spawns a live session and cannot be combined with --unattended" >&2
  exit 2
fi

if [[ "$narrowed" -eq 0 ]]; then
  want_entry=1 want_lint=1 want_managed=1 want_block=1
fi
[[ "$oracle" -eq 1 ]] && want_entry=1
[[ "$critique" -eq 1 ]] && want_block=1

target_dir="${repo_dir:-$PWD}"
target_dir="$(cd "$target_dir" && pwd -P)" || exit 2

section() {
  printf '\n===== %s =====\n' "$1"
}

run_block_lint_raw() {
  if [[ "$critique" -eq 1 ]]; then
    bash "$HERE/automode-block-lint.sh" --critique
  else
    bash "$HERE/automode-block-lint.sh"
  fi
}

run_block_lint() {
  section "autoMode block lint"
  run_block_lint_raw
}

if [[ "$json_out" -eq 1 ]]; then
  start_ms="$(python3 -c 'import time; print(int(time.time() * 1000))' 2>/dev/null || echo 0)"
  tmp_dir="$(mktemp -d)" || exit 2
  trap 'rm -rf "$tmp_dir"' EXIT

  inv_rc=0
  merge_rc=0
  entry_rc=0
  lint_rc=0
  managed_rc=0
  block_rc=0
  ran_any=0
  ran_managed=0

  if [[ "$want_scopes" -eq 1 || "$want_entry" -eq 1 || "$want_lint" -eq 1 || "$want_managed" -eq 1 ]]; then
    (cd "$target_dir" && bash "$HERE/permission-state.sh") >"$tmp_dir/records.txt" 2>"$tmp_dir/inv.err" || inv_rc=$?
    if [[ "$inv_rc" -eq 0 ]]; then
      if [[ "$want_scopes" -eq 1 ]]; then
        ran_any=1
      else
        if [[ "$want_entry" -eq 1 ]]; then
          if bash "$HERE/permission-merge.sh" <"$tmp_dir/records.txt" >"$tmp_dir/merged.txt" 2>"$tmp_dir/merge.err"; then
            entry_args=(--diff-only)
            [[ "$oracle" -eq 1 ]] && entry_args+=(--oracle)
            if bash "$HERE/automode-entry-diff.sh" "${entry_args[@]}" <"$tmp_dir/merged.txt" >"$tmp_dir/entry.txt" 2>"$tmp_dir/entry.err"; then
              ran_any=1
            else
              entry_rc=$?
            fi
          else
            merge_rc=$?
          fi
        fi
        if [[ "$want_lint" -eq 1 ]]; then
          if bash "$HERE/permission-plane-lint.sh" <"$tmp_dir/records.txt" >"$tmp_dir/lint.txt" 2>"$tmp_dir/lint.err"; then
            ran_any=1
          else
            lint_rc=$?
          fi
        fi
        if [[ "$want_managed" -eq 1 ]]; then
          ran_managed=1
          bash "$HERE/managed-conformance.sh" <"$tmp_dir/records.txt" >"$tmp_dir/managed.txt" 2>"$tmp_dir/managed.err" || managed_rc=$?
        fi
      fi
    elif [[ "$unattended" -eq 0 && "$want_block" -eq 0 ]]; then
      echo "ERROR: the inventory stage failed (exit $inv_rc); no downstream stage can run without it." >&2
      exit "$inv_rc"
    fi
  fi

  if [[ "$want_block" -eq 1 ]]; then
    (cd "$target_dir" && run_block_lint_raw) >"$tmp_dir/block.txt" 2>"$tmp_dir/block.err" || block_rc=$?
  fi

  origin_url="$(git -C "$target_dir" remote get-url origin 2>/dev/null)" || origin_url=""
  python3 "$HERE/audit_json.py" "$tmp_dir" "$target_dir" "$start_ms" "$inv_rc" "$merge_rc" "$entry_rc" "$lint_rc" "$managed_rc" "$block_rc" "$ran_any" "$ran_managed" "$want_block" "$origin_url" || exit 2
  exit 0
fi

rc=0

if [[ "$want_scopes" -eq 0 && "$want_entry" -eq 0 && "$want_lint" -eq 0 && "$want_managed" -eq 0 && "$want_block" -eq 1 ]]; then
  (cd "$target_dir" && run_block_lint) || rc=$?
  exit "$rc"
fi

inv_rc=0
records="$(cd "$target_dir" && bash "$HERE/permission-state.sh")" || inv_rc=$?
if [[ "$inv_rc" -ne 0 ]]; then
  echo "ERROR: the inventory stage failed (exit $inv_rc); no downstream stage can run without it." >&2
  exit "$inv_rc"
fi

section "Scopes and surfaces"
printf '%s\n' "$records"

if [[ "$want_scopes" -eq 1 ]]; then
  want_entry=0 want_lint=0 want_managed=0
fi

if [[ "$want_entry" -eq 1 ]]; then
  if merged="$(printf '%s\n' "$records" | bash "$HERE/permission-merge.sh")"; then
    section "Effective set"
    printf '%s\n' "$merged" | grep -E '^(CAVEAT:|effective |inert |carveout |merge summary)' || true
  else
    rc=$?
    echo "ERROR: the merge stage failed (exit $rc)." >&2
  fi

  if [[ -n "$merged" ]]; then
    section "Auto-mode entry diff"
    entry_args=(--diff-only)
    [[ "$oracle" -eq 1 ]] && entry_args+=(--oracle)
    printf '%s\n' "$merged" | bash "$HERE/automode-entry-diff.sh" "${entry_args[@]}" |
      { grep -vE '^(NOTE:|MANAGED-NOTE:|LINT-NOTE:|CAVEAT:)' || true; } || rc=$?
  fi
fi

if [[ "$want_lint" -eq 1 ]]; then
  section "Permission-plane lint"
  printf '%s\n' "$records" | bash "$HERE/permission-plane-lint.sh" || rc=$?
fi

if [[ "$want_managed" -eq 1 ]]; then
  section "Managed conformance"
  printf '%s\n' "$records" | bash "$HERE/managed-conformance.sh" || rc=$?
fi

if [[ "$want_block" -eq 1 ]]; then
  (cd "$target_dir" && run_block_lint) || rc=$?
fi

exit "$rc"
