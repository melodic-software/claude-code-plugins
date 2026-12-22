#!/usr/bin/env bash

pre_pr_parity::run_selection_audit() {
  local root="$1" mb="$2" jobs="$3" work_dir="$4"
  local -a suites=()
  local changed_out="" changed_rc=0
  changed_out="$(bash "$root/scripts/selection-audit.sh" changed --base "$mb" 2>&1)" || changed_rc=$?
  if ((changed_rc != 0)); then
    printf '%s\n' "$changed_out"
    return "$changed_rc"
  fi
  while IFS= read -r line; do
    [[ -n "$line" && "$line" != selection-audit:* ]] && suites+=("$line")
  done <<<"$changed_out"
  if ((${#suites[@]} == 0)); then
    printf 'selection-audit: 0 traceable changed suite(s).\n'
    return 0
  fi
  if ! command -v strace >/dev/null 2>&1; then
    printf 'SKIP tool missing: strace (Linux only; CI Verify Test Scope covers selection-audit)\n'
    return 3
  fi
  bash "$root/scripts/selection-audit.sh" trace --strict --jobs "$jobs" --out "$work_dir/selection-audit" "${suites[@]}"
}

pre_pr_parity::run_policy_ratchets() {
  local root="$1" mb="$2"
  shift 2
  if ! command -v node >/dev/null 2>&1; then
    printf 'SKIP tool missing: node\n'
    return 3
  fi
  local std_dir cli
  std_dir="$(standards_cache::dir "$root" "components/policy-ratchets/check-policy-ratchets.mjs" 2>/dev/null || true)"
  if [[ -z "$std_dir" ]]; then
    printf 'SKIP standards policy-ratchets CLI not cached locally\n'
    return 3
  fi
  cli="$std_dir/components/policy-ratchets/check-policy-ratchets.mjs"
  if [[ -n "$mb" ]]; then
    node "$cli" --root "$root" --base-ref "$mb" --files "$@"
  else
    node "$cli" --root "$root" --files "$@"
  fi
}

pre_pr_parity::run_max_file_lines() {
  local root="$1" mb="$2"
  if ! command -v node >/dev/null 2>&1; then
    printf 'SKIP tool missing: node\n'
    return 3
  fi
  local std_dir cli
  std_dir="$(standards_cache::dir "$root" "components/max-file-lines/check-max-file-lines.mjs" 2>/dev/null || true)"
  if [[ -z "$std_dir" ]]; then
    printf 'SKIP standards max-file-lines CLI not cached locally\n'
    return 3
  fi
  cli="$std_dir/components/max-file-lines/check-max-file-lines.mjs"
  local cfg="$root/.github/max-file-lines.json" mode="advisory"
  if [[ -f "$cfg" ]] || { [[ -n "$mb" ]] && git -C "$root" cat-file -e "$mb:.github/max-file-lines.json" 2>/dev/null; }; then
    mode="enforcing"
  fi
  local -a args=(--root "$root" --mode "$mode")
  if [[ -f "$cfg" ]]; then
    args+=(--config "$cfg")
  fi
  if [[ -n "$mb" ]]; then
    args+=(--base-ref "$mb")
  fi
  node "$cli" "${args[@]}"
}

pre_pr_parity::run_standards_node() {
  local root="$1" rel_cli="$2"
  shift 2
  if ! command -v node >/dev/null 2>&1; then
    printf 'SKIP tool missing: node\n'
    return 3
  fi
  local std_dir
  std_dir="$(standards_cache::dir "$root" "$rel_cli" 2>/dev/null || true)"
  if [[ -z "$std_dir" ]]; then
    printf 'SKIP standards %s not cached locally\n' "${rel_cli##*/}"
    return 3
  fi
  node "$std_dir/$rel_cli" --root "$root" "$@"
}

pre_pr_parity::run_bidi_unicode() {
  local root="$1"
  local -a bidi_files=()
  mapfile -d '' -t bidi_files < <(git -C "$root" ls-files -z -- .github/workflows .github/actions .claude scripts/skills AGENTS.md CLAUDE.md docs 2>/dev/null)
  if ((${#bidi_files[@]} == 0)); then
    printf 'bidi-unicode: 0 guarded files.\n'
    return 0
  fi
  pre_pr_parity::run_standards_node "$root" "components/bidi-unicode/check-bidi-unicode.mjs" "${bidi_files[@]}"
}

pre_pr_parity::any_file_at_least_lines() {
  local threshold="$1"
  shift
  (($# > 0)) || return 1
  awk -v limit="$threshold" 'FNR >= limit { found = 1; exit 0 } END { exit(found ? 0 : 1) }' "$@" 2>/dev/null
}

pre_pr_parity::dispatch() {
  local name="$1" root="$2" mb="$3" jobs="$4" work_dir="$5"
  shift 5
  case "$name" in
    selection-audit) pre_pr_parity::run_selection_audit "$root" "$mb" "$jobs" "$work_dir" ;;
    policy-ratchets) pre_pr_parity::run_policy_ratchets "$root" "$mb" "$@" ;;
    max-file-lines) pre_pr_parity::run_max_file_lines "$root" "$mb" ;;
    pipefail-grep-q) bash "$root/scripts/check-pipefail-grep-q.sh" "$@" ;;
    dead-code-diff) bash "$root/scripts/check-dead-code-diff.sh" --base "$mb" ;;
    purged-em-dashes) bash "$root/scripts/check-purged-em-dashes.sh" ;;
    fixture-git-isolation) bash "$root/scripts/check-fixture-git-isolation.sh" --check ;;
    silent-skips) bash "$root/scripts/check-silent-skips.sh" ;;
    discriminating-test-skips) bash "$root/scripts/check-discriminating-test-skips.sh" ;;
    portability-lint) bash "$root/scripts/check-skill-portability.sh" "$mb" ;;
    skill-leaf-names) bash "$root/scripts/check-skill-leaf-names.sh" --check ;;
    hook-exec-form) bash "$root/scripts/check-hook-exec-form.sh" ;;
    hooks-description) bash "$root/scripts/check-hooks-description.sh" ;;
    bidi-unicode) pre_pr_parity::run_bidi_unicode "$root" ;;
    context-budget) pre_pr_parity::run_standards_node "$root" "components/context-budget/check-context-budget.mjs" ;;
    *) return 2 ;;
  esac
}
