#!/usr/bin/env bash

PRE_PR_SELECTION_AUDIT_TIMEOUT_SEC="${PRE_PR_SELECTION_AUDIT_TIMEOUT_SEC:-240}"
PRE_PR_SELECTION_AUDIT_BUDGET_SEC="${PRE_PR_SELECTION_AUDIT_BUDGET_SEC:-210}"
PRE_PR_SELECTION_AUDIT_JOBS="${PRE_PR_SELECTION_AUDIT_JOBS:-}"
PRE_PR_GRAPHQL_ALLOWLIST_REL=".github/scripts/graphql-operations/unextractable.txt"
PRE_PR_GRAPHQL_CHECK_REL=".github/actions/check-graphql-operations/check.cjs"
PRE_PR_GRAPHQL_SCHEMA_REL="schemas/github/schema.docs.graphql.gz"

pre_pr_parity::run_standards_node() {
  local root="$1" rel_cli="$2" label="$3"
  shift 3
  if ! command -v node >/dev/null 2>&1; then
    printf 'SKIP tool missing: node\n'
    return 3
  fi
  local std_dir
  std_dir="$(standards_cache::dir "$root" "$rel_cli" 2>/dev/null || true)"
  if [[ -z "$std_dir" ]]; then
    printf 'SKIP standards %s not cached locally\n' "$label"
    return 3
  fi
  node "$std_dir/$rel_cli" --root "$root" "$@" </dev/null
}

pre_pr_parity::run_policy_ratchets() {
  local root="$1" mb="$2"
  shift 2
  local -a args=()
  if [[ -n "$mb" ]]; then
    args+=(--base-ref "$mb")
  fi
  pre_pr_parity::run_standards_node "$root" "components/policy-ratchets/check-policy-ratchets.mjs" \
    "policy-ratchets CLI" "${args[@]}" --files "$@"
}

pre_pr_parity::run_max_file_lines() {
  local root="$1" mb="$2"
  local -a args=(--mode enforcing)
  if [[ -n "$mb" ]]; then
    args+=(--base-ref "$mb")
  fi
  pre_pr_parity::run_standards_node "$root" "components/max-file-lines/check-max-file-lines.mjs" \
    "max-file-lines CLI" "${args[@]}"
}

pre_pr_parity::run_bidi_unicode() {
  local root="$1"
  local -a bidi_files=()
  mapfile -d '' -t bidi_files < <(git -C "$root" ls-files -z -- .github/workflows .github/actions .claude scripts/skills AGENTS.md CLAUDE.md docs 2>/dev/null)
  if ((${#bidi_files[@]} == 0)); then
    printf 'bidi-unicode: 0 guarded files.\n'
    return 0
  fi
  pre_pr_parity::run_standards_node "$root" "components/bidi-unicode/check-bidi-unicode.mjs" \
    "check-bidi-unicode.mjs" "${bidi_files[@]}"
}

pre_pr_parity::run_vocabulary() {
  local root="$1" full_mode="$2"
  shift 2
  if ! command -v python3 >/dev/null 2>&1; then
    printf 'SKIP tool missing: python3\n'
    return 3
  fi
  if [[ "$full_mode" == "1" || $# -eq 0 ]]; then
    python3 -I "$root/scripts/check-vocabulary.py" </dev/null
  else
    python3 -I "$root/scripts/check-vocabulary.py" -- "$@" </dev/null
  fi
}

pre_pr_parity::find_ci_workflows_dir() {
  local main_root="$1" cand=""
  if [[ -n "${CI_WORKFLOWS_DIR+x}" ]]; then
    cand="$CI_WORKFLOWS_DIR"
    if [[ -n "$cand" && -f "$cand/$PRE_PR_GRAPHQL_CHECK_REL" && -f "$cand/$PRE_PR_GRAPHQL_SCHEMA_REL" ]]; then
      printf '%s\n' "$cand"
      return 0
    fi
    return 1
  fi
  cand="$main_root/../ci-workflows"
  if [[ -f "$cand/$PRE_PR_GRAPHQL_CHECK_REL" && -f "$cand/$PRE_PR_GRAPHQL_SCHEMA_REL" ]]; then
    printf '%s\n' "$cand"
    return 0
  fi
  return 1
}

pre_pr_parity::run_graphql_operations() {
  local root="$1" main_root="$2" ciw_dir="" node_path="" d=""
  if ! command -v node >/dev/null 2>&1; then
    printf 'SKIP tool missing: node\n'
    return 3
  fi
  if ! ciw_dir="$(pre_pr_parity::find_ci_workflows_dir "$main_root")"; then
    printf 'SKIP ci-workflows check-graphql-operations not found locally (set CI_WORKFLOWS_DIR)\n'
    return 3
  fi
  for d in "$root/node_modules" "$main_root/node_modules" "$ciw_dir/node_modules"; do
    if [[ -d "$d/graphql" ]]; then
      node_path="${node_path:+$node_path:}$d"
    fi
  done
  if [[ -z "$node_path" ]]; then
    printf 'SKIP node_modules/graphql not installed locally\n'
    return 3
  fi
  local -a args=(
    --root "$root"
    --schema "$ciw_dir/$PRE_PR_GRAPHQL_SCHEMA_REL"
  )
  if [[ -f "$root/$PRE_PR_GRAPHQL_ALLOWLIST_REL" ]]; then
    args+=(--allowlist "$PRE_PR_GRAPHQL_ALLOWLIST_REL")
  fi
  local -a scan_roots=()
  for d in .github plugins lib; do
    [[ -d "$root/$d" ]] && scan_roots+=("$d")
  done
  ((${#scan_roots[@]} > 0)) || return 0
  NODE_PATH="$node_path" node "$ciw_dir/$PRE_PR_GRAPHQL_CHECK_REL" "${args[@]}" "${scan_roots[@]}" </dev/null
}

pre_pr_parity::run_silent_revert() {
  local root="$1" mb="$2" commits="" head_tree="" mb_tree="" msg="" squash_sha=""
  [[ -n "$mb" ]] || return 0
  mb_tree="$(git -C "$root" log -1 --no-show-signature --format=%T "$mb" 2>/dev/null || true)"
  if [[ -z "$mb_tree" ]]; then
    bash "$root/scripts/check-silent-revert.sh" "$mb..HEAD" </dev/null
    return $?
  fi
  commits="$(git -C "$root" rev-list --first-parent "$mb..HEAD" 2>/dev/null || true)"
  if [[ -z "$commits" ]]; then
    printf 'check-silent-revert: no commits in range %s..HEAD; nothing to scan.\n' "$mb"
    return 0
  fi
  head_tree="$(git -C "$root" log -1 --no-show-signature --format=%T HEAD 2>/dev/null || true)"
  if [[ -n "$head_tree" && "$head_tree" == "$mb_tree" ]]; then
    printf 'check-silent-revert: net tree matches merge base %s; nothing to scan.\n' "${mb:0:9}"
    return 0
  fi
  msg="$(git -C "$root" log --no-show-signature --format='%B' "$mb..HEAD" 2>/dev/null || printf 'squash check\n')"
  if ! squash_sha="$(git -C "$root" -c user.name=pre-pr-check -c user.email=pre-pr-check@localhost commit-tree "$head_tree" -p "$mb" -m "${msg:-squash check}" 2>&1)" || [[ -z "$squash_sha" ]]; then
    printf 'pre-pr-check: could not build squash commit for silent-revert: %s\n' "$squash_sha" >&2
    return 2
  fi
  bash "$root/scripts/check-silent-revert.sh" --commit "$squash_sha" </dev/null
}

pre_pr_parity::run_selection_audit() {
  local root="$1"
  shift
  (($# > 0)) || return 0
  if [[ "$(uname -s 2>/dev/null)" != "Linux" ]] || ! command -v strace >/dev/null 2>&1; then
    printf 'SKIP tool missing: strace (Linux only)\n'
    return 3
  fi
  local timeout_sec="$PRE_PR_SELECTION_AUDIT_TIMEOUT_SEC"
  local budget_sec="$PRE_PR_SELECTION_AUDIT_BUDGET_SEC"
  local jobs="$PRE_PR_SELECTION_AUDIT_JOBS" cpus=""
  [[ "$timeout_sec" =~ ^[1-9][0-9]*$ ]] || timeout_sec=240
  [[ "$budget_sec" =~ ^[1-9][0-9]*$ ]] || budget_sec=210
  if [[ -z "$jobs" ]]; then
    cpus="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 2)"
    [[ "$cpus" =~ ^[1-9][0-9]*$ ]] || cpus=2
    jobs=$cpus
    ((jobs <= 4)) || jobs=4
  fi
  [[ "$jobs" =~ ^[1-9][0-9]*$ ]] || jobs=2
  if ((budget_sec >= timeout_sec)); then
    budget_sec=$((timeout_sec > 10 ? timeout_sec - 10 : timeout_sec))
  fi
  local rc=0 out=""
  if command -v timeout >/dev/null 2>&1; then
    out="$(timeout -k 10 "$timeout_sec" \
      bash "$root/scripts/selection-audit.sh" trace --strict --budget "$budget_sec" --jobs "$jobs" "$@" </dev/null 2>&1)" || rc=$?
    if ((rc == 124)); then
      printf 'SKIP selection-audit budget exhausted locally (timed out after %ss); left to CI\n' "$timeout_sec"
      return 3
    fi
  else
    out="$(bash "$root/scripts/selection-audit.sh" trace --strict --budget "$budget_sec" --jobs "$jobs" "$@" </dev/null 2>&1)" || rc=$?
  fi
  if ((rc == 1)) &&
    [[ "$out" != *"**Trace error**"* && "$out" != *"not checked: selector exit"* ]] &&
    [[ "$out" == *"No gap:"* ]] &&
    { [[ "$out" =~ [1-9][0-9]*\ not\ traced\ \(budget\) ]] || [[ "$out" == *"not checked: audit budget spent"* ]]; }; then
    printf 'SKIP selection-audit budget exhausted locally (%ss budget); left to CI\n' "$budget_sec"
    return 3
  fi
  printf '%s\n' "$out"
  return "$rc"
}

pre_pr_parity::run_fixture_git_isolation() {
  local root="$1" full_mode="$2"
  shift 2
  if [[ "$full_mode" == "1" || $# -eq 0 ]]; then
    bash "$root/scripts/check-fixture-git-isolation.sh" --check </dev/null
  else
    bash "$root/scripts/check-fixture-git-isolation.sh" --paths "$@" </dev/null
  fi
}

pre_pr_parity::collect_selection_audit_suites() {
  local -n _csas_out="$1"
  shift
  _csas_out=()
  local -A seen=()
  local p suite
  for p in "$@"; do
    case "$p" in
      *.test.sh | *.test.mjs | *.test.ts | test_*.py | */test_*.py)
        suite="$p"
        case "$suite" in
          *.test.mjs | *.test.ts)
            [[ ! -f "${suite%.test.*}.test.sh" ]] || suite="${suite%.test.*}.test.sh"
            ;;
          *) ;;
        esac
        case "$suite" in
          */evals/fixtures/* | scripts/selection-audit.test.sh | scripts/selection-audit-dist.test.sh | scripts/selection-audit-rollup.test.sh | scripts/hook-census.test.sh) ;;
          *)
            if [[ -z "${seen[$suite]:-}" ]]; then
              seen["$suite"]=1
              _csas_out+=("$suite")
            fi
            ;;
        esac
        ;;
      *) ;;
    esac
  done
}

pre_pr_parity::run_plan_test_lanes() {
  local root="$1" mb="$2"
  [[ -n "$mb" ]] || return 0
  if declare -F pre_push_extra::plan_test_lanes >/dev/null 2>&1; then
    pre_push_extra::plan_test_lanes "$root/scripts" "$mb" </dev/null
  else
    bash "$root/scripts/plan-test-lanes.sh" --base "$mb" </dev/null
  fi
}

pre_pr_parity::ensure_assembled() {
  local root="$1" name="" needs_assembled=0 test_root=""
  shift
  for name in "$@"; do
    case "$name" in
      cant-fail-scan | js-lint | comment-lint | selection-audit)
        needs_assembled=1
        break
        ;;
      *) ;;
    esac
  done
  ((needs_assembled)) || return 0
  [[ -f "$root/scripts/ensure-assembled-plugins.sh" ]] || return 0
  bash "$root/scripts/ensure-assembled-plugins.sh" --should-use >/dev/null 2>&1 || return 0
  test_root="$(bash "$root/scripts/ensure-assembled-plugins.sh" --print-root 2>/dev/null || true)"
  [[ -n "$test_root" ]] || return 0
  bash "$root/scripts/ensure-assembled-plugins.sh" --all >/dev/null 2>&1 || return 0
  export PLUGIN_TEST_ASSEMBLED_ROOT="$root/$test_root"
}

pre_pr_parity::run_exec_bit() {
  local p first_line entry mode bad=0
  for p in "$@"; do
    first_line=""
    IFS= read -r first_line <"$p" 2>/dev/null || true
    [[ "$first_line" == '#!'* ]] || continue
    entry="$(git -c core.quotePath=false ls-files --stage -- "$p" 2>/dev/null || true)"
    if [[ -n "$entry" ]]; then
      mode="${entry%% *}"
      if [[ "$mode" == "100644" ]]; then
        printf '%s has a shebang but git index mode is 100644. Fix: run "chmod +x -- %s && git update-index --chmod=+x -- %s", then commit.\n' "$p" "${p@Q}" "${p@Q}"
        bad=1
      fi
    elif [[ ! -x "$p" ]]; then
      printf '%s has a shebang but is not executable. Fix: run "chmod +x -- %s".\n' "$p" "${p@Q}"
      bad=1
    fi
  done
  return "$bad"
}

pre_pr_parity::run_claude_config_dir() {
  local root="$1"
  if ! command -v python3 >/dev/null 2>&1; then
    printf 'SKIP tool missing: python3\n'
    return 3
  fi
  python3 -I "$root/scripts/check-claude-config-dir.py" --root "$root" </dev/null
}

pre_pr_parity::run_glossary_policy() {
  local root="$1"
  pre_pr_parity::run_standards_node "$root" "components/glossary-policy/check-glossaries.mjs" \
    "glossary-policy CLI"
}

pre_pr_parity::run_banned_suffixes() {
  local root="$1"
  if ! command -v node >/dev/null 2>&1; then
    printf 'SKIP tool missing: node\n'
    return 3
  fi
  node "$root/scripts/check-banned-suffixes.mjs" --root "$root" --check </dev/null
}

pre_pr_parity::run_cant_fail_scan() {
  local root="$1" mb="$2"
  shift 2
  local head_sha dirty p scan_out scan_rc worst=0
  head_sha="$(git -C "$root" rev-parse HEAD 2>/dev/null || true)"
  dirty="$(git -C "$root" status --porcelain -- "$@" 2>/dev/null || true)"
  local scanner="$root/plugins/testing/skills/audit/scripts/cant-fail-scan.sh"
  if [[ ! -f "$scanner" || (-n "$mb" && "$head_sha" != "$mb" && -z "$dirty") ]]; then
    bash "$root/scripts/check-cant-fail-scan.sh" "$mb"
    return $?
  fi
  for p in "$@"; do
    scan_rc=0
    scan_out="$(bash "$scanner" --check --file "$root/$p" 2>&1)" || scan_rc=$?
    if ((scan_rc == 2)) && grep -q '^  adapter: none (' <<<"$scan_out"; then
      continue
    fi
    if ((scan_rc == 0)); then
      printf 'clean: %s\n' "$p"
    else
      printf '%s\n' "$scan_out"
      if ((scan_rc == 1 && worst != 2)); then worst=1; else worst=2; fi
    fi
  done
  return "$worst"
}

pre_pr_parity::dispatch() {
  local name="$1" root="$2" mb="$3"
  shift 3
  case "$name" in
    policy-ratchets) pre_pr_parity::run_policy_ratchets "$root" "$mb" "$@" ;;
    max-file-lines) pre_pr_parity::run_max_file_lines "$root" "$mb" ;;
    pipefail-grep-q) bash "$root/scripts/check-pipefail-grep-q.sh" "$@" </dev/null ;;
    dead-code-diff) bash "$root/scripts/check-dead-code-diff.sh" --base "$mb" </dev/null ;;
    purged-em-dashes) bash "$root/scripts/check-purged-em-dashes.sh" </dev/null ;;
    fixture-git-isolation) pre_pr_parity::run_fixture_git_isolation "$root" "$@" ;;
    silent-skips) bash "$root/scripts/check-silent-skips.sh" </dev/null ;;
    discriminating-test-skips) bash "$root/scripts/check-discriminating-test-skips.sh" </dev/null ;;
    portability-lint) bash "$root/scripts/check-skill-portability.sh" "$mb" </dev/null ;;
    skill-leaf-names) bash "$root/scripts/check-skill-leaf-names.sh" --check </dev/null ;;
    skill-size-ratchets) bash "$root/scripts/check-skill-size-ratchets.sh" --check </dev/null ;;
    hook-exec-form) bash "$root/scripts/check-hook-exec-form.sh" </dev/null ;;
    hooks-description) bash "$root/scripts/check-hooks-description.sh" </dev/null ;;
    bidi-unicode) pre_pr_parity::run_bidi_unicode "$root" ;;
    vocabulary) pre_pr_parity::run_vocabulary "$root" "$@" ;;
    graphql-operations) pre_pr_parity::run_graphql_operations "$root" "$1" ;;
    silent-revert) pre_pr_parity::run_silent_revert "$root" "$mb" ;;
    selection-audit) pre_pr_parity::run_selection_audit "$root" "$@" ;;
    plan-test-lanes) pre_pr_parity::run_plan_test_lanes "$root" "$mb" ;;
    cant-fail-scan) pre_pr_parity::run_cant_fail_scan "$root" "$mb" "$@" ;;
    claude-config-dir) pre_pr_parity::run_claude_config_dir "$root" ;;
    glossary-policy) pre_pr_parity::run_glossary_policy "$root" ;;
    banned-suffixes) pre_pr_parity::run_banned_suffixes "$root" ;;
    exec-bit) pre_pr_parity::run_exec_bit "$@" ;;
    *) return 2 ;;
  esac
}
