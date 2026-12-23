#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR=.
[[ "${BASH_SOURCE[0]}" != */* ]] || SCRIPT_DIR="${BASH_SOURCE[0]%/*}"
SCRIPT_DIR="$(cd "$SCRIPT_DIR" && pwd)" || exit 2
# shellcheck source=lib/gate-entry.sh
. "$SCRIPT_DIR/lib/gate-entry.sh" || exit 2
# shellcheck source=lib/standards-cache.sh
. "$SCRIPT_DIR/lib/standards-cache.sh" || exit 2
# shellcheck source=lib/pre-pr-parity.sh
. "$SCRIPT_DIR/lib/pre-pr-parity.sh" || exit 2
# shellcheck source=lib/shell-portability-scope.sh
. "$SCRIPT_DIR/lib/shell-portability-scope.sh" || exit 2

usage() {
  cat >&2 <<'EOF'
Run batched, parallel CI lint, format, and contract checks on changed files before opening or pushing a PR.

  scripts/pre-pr-check.sh [--base <ref>] [--staged] [--jobs <n>] [--list] [--help]

  --base <ref>   diff against <ref> (default: origin/main); ignored with --staged
  --staged       check only staged files (git diff --cached)
  --jobs <n>     maximum parallel checks (default: min(cpus, 6))
  --list         print the checks selected for the current change and exit 0
  --help, -h     show this help and exit 0

Exit 0 when all selected checks pass (or nothing changed), 1 when any check fails,
2 on usage or repository setup error.
EOF
}

base="origin/main"
base_set=0
staged=0
list_only=0
jobs=""

while (($#)); do
  case "$1" in
    --base)
      [[ $# -ge 2 && -n "$2" ]] || {
        usage
        exit 2
      }
      base="$2"
      base_set=1
      shift 2
      ;;
    --base=*)
      base="${1#--base=}"
      [[ -n "$base" ]] || {
        usage
        exit 2
      }
      base_set=1
      shift
      ;;
    --staged)
      staged=1
      shift
      ;;
    --jobs)
      [[ $# -ge 2 && "$2" =~ ^[1-9][0-9]*$ ]] || {
        usage
        exit 2
      }
      jobs="$2"
      shift 2
      ;;
    --jobs=*)
      jobs="${1#--jobs=}"
      [[ "$jobs" =~ ^[1-9][0-9]*$ ]] || {
        usage
        exit 2
      }
      shift
      ;;
    --list)
      list_only=1
      shift
      ;;
    -h | --help)
      usage
      exit 0
      ;;
    *)
      echo "pre-pr-check: unknown option: $1" >&2
      usage
      exit 2
      ;;
  esac
done

if [[ -z "$jobs" ]]; then
  cpus="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 4)"
  [[ "$cpus" =~ ^[1-9][0-9]*$ ]] || cpus=4
  jobs=$cpus
  ((jobs <= 6)) || jobs=6
fi

ROOT="$(git rev-parse --show-toplevel 2>/dev/null)" || {
  echo "pre-pr-check: not inside a git work tree" >&2
  exit 2
}
cd "$ROOT" || exit 2

MAIN_ROOT="$ROOT"
if _common_dir="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)" && [[ "${_common_dir##*/}" == .git ]]; then
  MAIN_ROOT="${_common_dir%/*}"
fi

resolve_node_bin() {
  local name="$1"
  if [[ -x "$ROOT/node_modules/.bin/$name" ]]; then
    printf '%s\n' "$ROOT/node_modules/.bin/$name"
  elif [[ "$MAIN_ROOT" != "$ROOT" && -x "$MAIN_ROOT/node_modules/.bin/$name" ]]; then
    printf '%s\n' "$MAIN_ROOT/node_modules/.bin/$name"
  elif command -v "$name" >/dev/null 2>&1; then
    command -v "$name"
  fi
}

now_ms() {
  if [[ -n "${EPOCHREALTIME:-}" ]]; then
    printf '%s' $((${EPOCHREALTIME//[!0-9]/} / 1000))
  else
    printf '0'
  fi
}

t_start="$(now_ms)"

mb=""
declare -a existing_files=()
declare -a all_paths=()
declare -A seen_existing=()
declare -A seen_all=()

add_path() {
  local p="$1"
  [[ -n "$p" ]] || return 0
  if [[ -z "${seen_all[$p]:-}" ]]; then
    seen_all[$p]=1
    all_paths+=("$p")
  fi
  if [[ -f "$p" && ! -L "$p" && -z "${seen_existing[$p]:-}" ]]; then
    seen_existing[$p]=1
    existing_files+=("$p")
  fi
}

if ((staged)); then
  declare -A wt_dirty=()
  declare -a staged_mismatch=()
  while IFS= read -r -d '' p; do
    [[ -n "$p" ]] && wt_dirty[$p]=1
  done < <(git diff --name-only -z 2>/dev/null)
  while IFS= read -r -d '' p; do
    if [[ ! -e "$p" ]]; then
      staged_mismatch+=("$p (missing from working tree)")
    elif [[ -n "${wt_dirty[$p]:-}" ]]; then
      staged_mismatch+=("$p (partially staged)")
    else
      add_path "$p"
    fi
  done < <(git diff --cached --name-only -z --diff-filter=ACMRT 2>/dev/null)
  if ((${#staged_mismatch[@]} > 0)); then
    echo "pre-pr-check: --staged cannot check files whose working tree differs from the index:" >&2
    for p in "${staged_mismatch[@]}"; do
      printf '  %s\n' "$p" >&2
    done
    echo "pre-pr-check: stage or stash the remaining working-tree edits, then re-run." >&2
    exit 1
  fi
  while IFS= read -r -d '' p; do
    if [[ -z "${seen_all[$p]:-}" ]]; then
      seen_all[$p]=1
      all_paths+=("$p")
    fi
  done < <(git diff --cached --name-only -z 2>/dev/null)
else
  if ! changed_files::verify_base "$base"; then
    if ((! base_set)) && changed_files::verify_base HEAD; then
      echo "pre-pr-check: $base is not fetched; comparing working tree against HEAD" >&2
      base="HEAD"
    else
      gate_entry::require_base "$base" "pre-pr-check: base ref '$base' does not resolve to a commit"
    fi
  fi
  mb="$(git merge-base "$base" HEAD 2>/dev/null)" || {
    echo "pre-pr-check: '$base' and HEAD share no merge base" >&2
    exit 2
  }
  while IFS= read -r -d '' p; do
    add_path "$p"
  done < <(git diff --name-only -z --no-renames "$mb" 2>/dev/null)
  while IFS= read -r -d '' p; do
    add_path "$p"
  done < <(git ls-files -z --others --exclude-standard 2>/dev/null)
fi

if ((${#all_paths[@]} == 0)); then
  if ((list_only)); then
    exit 0
  fi
  echo "pre-pr-check: no changed files; 0 checks run."
  exit 0
fi

declare -a sh_files=() py_files=() js_files=() md_files=() go_files=() wf_files=() port_files=() code_files=() test_files=()
need_code_comment=0
need_rules_index=0
need_docs_naming=0
need_floor_drift=0
need_fragments=0
need_shared_copies_bump=0
need_parity=0
need_options_docs=0
need_contracts=0
need_marketplace=0
need_catalog=0
need_cheatsheet=0
need_ratchet=0
need_skills=0
need_hooks=0
need_bidi=0
need_ctx_budget=0
need_max_lines=0

for p in "${existing_files[@]}"; do
  case "$p" in
    *.sh | *.bash)
      sh_files+=("$p")
      port_files+=("$p")
      code_files+=("$p")
      need_code_comment=1
      ;;
    *.py | *.pyi)
      py_files+=("$p")
      code_files+=("$p")
      need_code_comment=1
      need_ratchet=1
      ;;
    *.js | *.mjs | *.cjs | *.ts | *.tsx | *.jsx)
      js_files+=("$p")
      code_files+=("$p")
      need_code_comment=1
      need_ratchet=1
      ;;
    *.json | *.jsonc)
      js_files+=("$p")
      need_code_comment=1
      need_ratchet=1
      ;;
    *.md | *.mdc)
      md_files+=("$p")
      case "$p" in
        plugins/*/skills/*.md | plugins/*/reference/*.md) port_files+=("$p") ;;
        *) ;;
      esac
      ;;
    *.go)
      go_files+=("$p")
      code_files+=("$p")
      need_code_comment=1
      ;;
    *)
      if shell_portability_scope::includes "$p"; then port_files+=("$p"); fi
      ;;
  esac
  case "$p" in
    *.test.sh | *.test.mjs | *.test.js | *.test.cjs | *.test.ts | test_*.py | */test_*.py | *_test.py | *.Tests.ps1)
      test_files+=("$p")
      ;;
    *) ;;
  esac
  case "$p" in
    .github/workflows/*.yml | .github/workflows/*.yaml) wf_files+=("$p") ;;
    *) ;;
  esac
done

for p in "${all_paths[@]}"; do
  case "$p" in
    AGENTS.md | */AGENTS.md | */CLAUDE.md)
      need_rules_index=1
      need_bidi=1
      need_ctx_budget=1
      ;;
    .github/workflows/* | .github/actions/* | .claude/* | scripts/skills/* | docs/*)
      need_bidi=1
      ;;
    .github/context-budget.json) need_ctx_budget=1 ;;
    .github/max-file-lines.json) need_max_lines=1 ;;
    plugins/*/hooks/*) need_hooks=1 ;;
    plugins/*/skills/*) need_skills=1 ;;
    *) ;;
  esac
  case "$p" in
    docs/* | *.md) need_docs_naming=1 ;;
    *) ;;
  esac
  case "$p" in
    prompts/loops/* | plugins/rate-limits/reference/reader-contract.md | scripts/check-loop-lane-floor-drift.sh)
      need_floor_drift=1
      ;;
    *) ;;
  esac
  case "$p" in
    .github/lint-ratchets.json | ruff.toml | pyproject.toml | pyrightconfig.json | biome.json) need_ratchet=1 ;;
    *) ;;
  esac
  case "$p" in
    plugins/*/.claude-plugin/plugin.json)
      need_fragments=1
      need_parity=1
      need_options_docs=1
      need_contracts=1
      need_marketplace=1
      need_catalog=1
      need_cheatsheet=1
      ;;
    *) ;;
  esac
  case "$p" in
    plugins/* | .changes/* | scripts/fragment-plugins.txt)
      need_fragments=1
      ;;
    *) ;;
  esac
  case "$p" in
    plugins/* | .changes/* | docs/contracts/*/CHANGELOG.md | docs/conventions/*/CHANGELOG.md | scripts/check-changelog-parity.sh | scripts/changelog-no-op-bumps.txt | scripts/lib/*)
      need_parity=1
      ;;
    *) ;;
  esac
  case "$p" in
    plugins/*/README.md | scripts/sync-plugin-options-docs.py)
      need_options_docs=1
      ;;
    *) ;;
  esac
  case "$p" in
    plugins/* | docs/contracts/config-cascade/* | docs/conventions/config-cascade/* | docs/plugin-artifact-protocol.md | .claude-plugin/marketplace.json | .changes/autonomy/* | scripts/validate-plugin-contracts.mjs | scripts/plugin-contracts/* | scripts/lib/sharded-baseline.mjs | scripts/org-agnosticism-tokens.txt | scripts/docs-anchor-baseline.txt | scripts/docs-anchor-baselines/* | scripts/fragment-plugins.txt | docs/contracts/plugin-option-naming/shared-options.json | scripts/plugin-option-title-baseline.txt | scripts/skill-description-baseline.txt | scripts/sync-shared-plugin-options.mjs | lib/view-registry.mjs)
      need_contracts=1
      ;;
    *) ;;
  esac
  case "$p" in
    .claude-plugin/marketplace.json | scripts/generate-marketplace.mjs | scripts/lib/marker-block.mjs)
      need_marketplace=1
      ;;
    *) ;;
  esac
  case "$p" in
    .claude-plugin/marketplace.json | docs/catalog.md | docs/catalog-taxonomy.md | scripts/generate-catalog.mjs | scripts/lib/marker-block.mjs)
      need_catalog=1
      ;;
    *) ;;
  esac
  case "$p" in
    docs/skill-cheat-sheet.md | docs/upstream/* | plugins/*/skills/* | scripts/generate-cheatsheet.mjs | scripts/cheatsheet-config.mjs | scripts/lib/marker-block.mjs)
      need_cheatsheet=1
      ;;
    *) ;;
  esac
done

if ((! staged)) && [[ -f "$ROOT/scripts/sync-shared-copies.sh" && -f "$ROOT/scripts/shared-copies.txt" ]]; then
  if awk '
    NR == FNR { changed[$0] = 1; next }
    {
      sub(/#.*/, "")
      if (NF >= 2 && (changed[$1] || changed[$2])) { found = 1; exit 0 }
    }
    END { exit(found ? 0 : 1) }
  ' <(printf '%s\n' "${all_paths[@]}") "$ROOT/scripts/shared-copies.txt"; then
    need_shared_copies_bump=1
  fi
fi

std_dir="$(standards_cache::dir "$ROOT" 2>/dev/null || true)"

resolve_cfg() {
  local name="$1"
  if [[ -f "$ROOT/$name" ]]; then
    printf '%s\n' "$ROOT/$name"
  elif [[ -n "$std_dir" && -f "$std_dir/$name" ]]; then
    printf '%s\n' "$std_dir/$name"
  fi
}

resolve_org_cfg() {
  local name="$1"
  if [[ -n "$std_dir" && -f "$std_dir/$name" ]]; then
    printf '%s\n' "$std_dir/$name"
  elif [[ -f "$ROOT/$name" ]]; then
    printf '%s\n' "$ROOT/$name"
  fi
}

declare -a check_names=()
declare -a check_fixes=()

register_check() {
  check_names+=("$1")
  check_fixes+=("$2")
}

((${#existing_files[@]})) && register_check "exec-bit" "git update-index --chmod=+x -- <file> && chmod +x <file>"
((${#sh_files[@]})) && register_check "shfmt" "shfmt -w ${sh_files[*]}"
((${#sh_files[@]})) && register_check "shellcheck" "shellcheck -x ${sh_files[*]}"
if ((${#port_files[@]})) && [[ -f "$ROOT/scripts/check-shell-portability.sh" ]]; then
  port_paths=("${port_files[@]}")
  port_fix=""
  if [[ -n "$mb" ]]; then
    mapfile -d '' -t port_paths < <(git ls-files -z --others --exclude-standard -- "${port_files[@]}")
    port_fix="bash scripts/check-shell-portability.sh $mb"
  fi
  ((${#port_paths[@]})) && port_fix+="${port_fix:+ && }bash scripts/check-shell-portability.sh --paths ${port_paths[*]}"
  register_check "shell-portability" "$port_fix"
fi
((${#py_files[@]})) && register_check "ruff-format" "ruff format ${py_files[*]}"
((${#py_files[@]})) && register_check "ruff-lint" "ruff check --fix ${py_files[*]}"
((${#js_files[@]})) && register_check "biome" "biome check --write ${js_files[*]}"
if ((${#js_files[@]})) && [[ -f "$ROOT/plugins/javascript-format/git-hooks/lint.sh" ]]; then
  register_check "js-lint" "sh plugins/javascript-format/git-hooks/lint.sh --worktree"
fi
((${#md_files[@]})) && register_check "markdownlint" "markdownlint-cli2 --fix ${md_files[*]}"
((${#md_files[@]})) && register_check "lychee-offline" "lychee --offline ${md_files[*]}"
((${#go_files[@]})) && register_check "goimports" "goimports -w ${go_files[*]}"
((${#wf_files[@]})) && register_check "actionlint" "actionlint ${wf_files[*]}"
((${#existing_files[@]})) && register_check "typos" "typos -w ${existing_files[*]}"
if ((${#sh_files[@]})) && [[ -f "$ROOT/scripts/check-pipefail-grep-q.sh" ]]; then
  register_check "pipefail-grep-q" "bash scripts/check-pipefail-grep-q.sh ${sh_files[*]}"
fi
if ((${#code_files[@]} && ! staged)); then
  register_check "size-check" "bash plugins/code-metrics/skills/audit/scripts/audit-size.sh --check --base $mb"
  if [[ -f "$ROOT/scripts/check-dead-code-diff.sh" ]]; then
    register_check "dead-code-diff" "bash scripts/check-dead-code-diff.sh --base $mb"
  fi
fi
if ((${#existing_files[@]} && ! staged)) && standards_cache::dir "$ROOT" "components/policy-ratchets/check-policy-ratchets.mjs" >/dev/null 2>&1; then
  register_check "policy-ratchets" "node <standards>/components/policy-ratchets/check-policy-ratchets.mjs --root . --base-ref $mb --files ..."
fi
if ((! staged)) && ((need_max_lines || (${#existing_files[@]} > 0 && $(pre_pr_parity::any_file_at_least_lines 1000 "${existing_files[@]}" && echo 1 || echo 0)))) && standards_cache::dir "$ROOT" "components/max-file-lines/check-max-file-lines.mjs" >/dev/null 2>&1; then
  register_check "max-file-lines" "node <standards>/components/max-file-lines/check-max-file-lines.mjs --root . --config .github/max-file-lines.json --base-ref $mb"
fi
if ((${#md_files[@]})) && [[ -f "$ROOT/scripts/check-purged-em-dashes.sh" ]]; then
  register_check "purged-em-dashes" "bash scripts/check-purged-em-dashes.sh"
fi
if ((${#test_files[@]} && ! staged)) && [[ -f "$ROOT/scripts/check-cant-fail-scan.sh" ]]; then
  register_check "cant-fail-scan" "bash scripts/check-cant-fail-scan.sh $mb"
fi
if ((${#test_files[@]} && ! staged)) && [[ -f "$ROOT/scripts/selection-audit.sh" && -n "$mb" && "$(git rev-parse HEAD 2>/dev/null)" != "$mb" ]]; then
  register_check "selection-audit" "bash scripts/selection-audit.sh trace --strict <changed-suites>"
fi
if ((${#test_files[@]})); then
  [[ -f "$ROOT/scripts/check-fixture-git-isolation.sh" ]] && register_check "fixture-git-isolation" "bash scripts/check-fixture-git-isolation.sh --check"
  [[ -f "$ROOT/scripts/check-silent-skips.sh" ]] && register_check "silent-skips" "bash scripts/check-silent-skips.sh"
  [[ -f "$ROOT/scripts/check-discriminating-test-skips.sh" ]] && register_check "discriminating-test-skips" "bash scripts/check-discriminating-test-skips.sh"
fi
if ((need_skills)); then
  ((! staged)) && [[ -f "$ROOT/scripts/check-skill-portability.sh" ]] && register_check "portability-lint" "bash scripts/check-skill-portability.sh $mb"
  [[ -f "$ROOT/scripts/check-skill-leaf-names.sh" ]] && register_check "skill-leaf-names" "bash scripts/check-skill-leaf-names.sh --check"
fi
if ((need_hooks)); then
  [[ -f "$ROOT/scripts/check-hook-exec-form.sh" ]] && register_check "hook-exec-form" "bash scripts/check-hook-exec-form.sh"
  [[ -f "$ROOT/scripts/check-hooks-description.sh" ]] && register_check "hooks-description" "bash scripts/check-hooks-description.sh"
fi
if ((need_bidi)) && standards_cache::dir "$ROOT" "components/bidi-unicode/check-bidi-unicode.mjs" >/dev/null 2>&1; then
  register_check "bidi-unicode" "node <standards>/components/bidi-unicode/check-bidi-unicode.mjs --root ."
fi
if ((need_ctx_budget)) && standards_cache::dir "$ROOT" "components/context-budget/check-context-budget.mjs" >/dev/null 2>&1; then
  register_check "context-budget" "node <standards>/components/context-budget/check-context-budget.mjs --root ."
fi
if ((need_code_comment)) && [[ -f "$ROOT/plugins/code-tidying/git-hooks/comment-lint.sh" ]]; then
  register_check "comment-lint" "sh plugins/code-tidying/git-hooks/comment-lint.sh --worktree"
fi
if ((need_rules_index)) && [[ -f "$ROOT/plugins/instruction-placement/scripts/render-index.sh" && -f "$ROOT/AGENTS.md" ]]; then
  register_check "rules-index" "bash plugins/instruction-placement/scripts/render-index.sh write --file AGENTS.md"
fi
if ((need_docs_naming)) && [[ -f "$ROOT/scripts/check-docs-naming.sh" ]]; then
  register_check "docs-naming" "bash scripts/check-docs-naming.sh --check"
fi
if ((need_floor_drift)) && [[ -f "$ROOT/scripts/check-loop-lane-floor-drift.sh" ]]; then
  register_check "loop-lane-floor-drift" "bash scripts/check-loop-lane-floor-drift.sh --check"
fi
if ((need_fragments && ! staged)) && [[ -f "$ROOT/scripts/check-changelog-fragments.sh" ]]; then
  register_check "changelog-fragments" "scripts/new-changelog-fragment.sh"
fi
if ((need_shared_copies_bump && ! staged)) && [[ -f "$ROOT/scripts/sync-shared-copies.sh" ]]; then
  register_check "shared-copies-bump" "scripts/sync-shared-copies.sh --check-bump $mb"
fi
if ((need_parity && ! staged)) && [[ -f "$ROOT/scripts/check-changelog-parity.sh" ]]; then
  register_check "changelog-parity" "scripts/check-changelog-parity.sh --check"
fi
if ((need_options_docs)) && [[ -f "$ROOT/scripts/sync-plugin-options-docs.py" ]]; then
  register_check "plugin-options-docs" "python3 scripts/sync-plugin-options-docs.py"
fi
if ((need_contracts)) && [[ -f "$ROOT/scripts/validate-plugin-contracts.mjs" ]]; then
  register_check "plugin-contracts" "node scripts/validate-plugin-contracts.mjs"
fi
if ((need_marketplace)) && [[ -f "$ROOT/scripts/generate-marketplace.mjs" ]]; then
  register_check "marketplace" "node scripts/generate-marketplace.mjs"
fi
if ((need_catalog)) && [[ -f "$ROOT/scripts/generate-catalog.mjs" ]]; then
  register_check "catalog" "node scripts/generate-catalog.mjs"
fi
if ((need_cheatsheet)) && [[ -f "$ROOT/scripts/generate-cheatsheet.mjs" ]]; then
  register_check "cheatsheet" "node scripts/generate-cheatsheet.mjs --root ."
fi
if ((need_ratchet)) && [[ -f "$ROOT/lib/ratchet.py" && -f "$ROOT/.github/lint-ratchets.json" ]]; then
  register_check "lint-ratchets" "python3 lib/ratchet.py check --file .github/lint-ratchets.json"
fi

if ((list_only)); then
  for name in "${check_names[@]}"; do
    printf '%s\n' "$name"
  done
  exit 0
fi

if ((${#check_names[@]} == 0)); then
  echo "pre-pr-check: no applicable checks for ${#all_paths[@]} changed path(s)."
  exit 0
fi

work="$(mktemp -d "${TMPDIR:-/tmp}/pre-pr-check.XXXXXX")" || exit 2
trap 'rm -rf "$work"' EXIT

run_ruff() {
  if [[ -f "$ROOT/scripts/run-ruff.sh" && -f "$ROOT/.github/requirements-ci.txt" ]]; then
    bash "$ROOT/scripts/run-ruff.sh" "$@"
  elif command -v ruff >/dev/null 2>&1; then
    ruff "$@"
  else
    return 127
  fi
}

run_exec_bit() {
  local p first_line entry mode bad=0
  for p in "${existing_files[@]}"; do
    first_line=""
    IFS= read -r first_line <"$p" 2>/dev/null || true
    [[ "$first_line" == '#!'* ]] || continue
    entry="$(git -c core.quotePath=false ls-files --stage -- "$p" 2>/dev/null || true)"
    if [[ -n "$entry" ]]; then
      mode="${entry%% *}"
      if [[ "$mode" == "100644" ]]; then
        printf '%s: shebang file has git index mode 100644; run: git update-index --chmod=+x -- "%s"\n' "$p" "$p"
        bad=1
      fi
    elif [[ ! -x "$p" ]]; then
      printf '%s: untracked shebang file is not executable; run: chmod +x "%s"\n' "$p" "$p"
      bad=1
    fi
  done
  return "$bad"
}

run_size_check() {
  if [[ -z "${PRE_PR_SIZE_CHECK_BUILTIN:-}" && -f "$ROOT/plugins/code-metrics/skills/audit/scripts/audit-size.sh" ]]; then
    bash "$ROOT/plugins/code-metrics/skills/audit/scripts/audit-size.sh" --check --base "$mb"
    return $?
  fi
  local p head_lines base_lines bad=0 limit="${PRE_PR_SIZE_LIMIT:-1000}"
  for p in "${code_files[@]}"; do
    head_lines="$(grep -c '[^[:space:]]' "$p" 2>/dev/null || true)"
    head_lines="${head_lines:-0}"
    if ((head_lines < limit)); then
      continue
    fi
    if git cat-file -e "$mb:$p" 2>/dev/null; then
      base_lines="$(git show "$mb:$p" 2>/dev/null | grep -c '[^[:space:]]' || true)"
    else
      base_lines=0
    fi
    base_lines="${base_lines:-0}"
    if ((base_lines < limit && head_lines >= limit)); then
      printf 'FAIL: %s crossed %d non-blank lines (%d -> %d)\n' "$p" "$limit" "$base_lines" "$head_lines"
      bad=1
    fi
  done
  return "$bad"
}

run_cant_fail_scan() {
  local head_sha dirty p scan_out scan_rc worst=0
  head_sha="$(git rev-parse HEAD 2>/dev/null || true)"
  dirty="$(git status --porcelain -- "${test_files[@]}" 2>/dev/null || true)"
  if [[ -n "$mb" && "$head_sha" != "$mb" && -z "$dirty" ]]; then
    bash "$ROOT/scripts/check-cant-fail-scan.sh" "$mb"
    return $?
  fi
  local scanner="$ROOT/plugins/testing/skills/audit/scripts/cant-fail-scan.sh"
  if [[ ! -f "$scanner" ]]; then
    bash "$ROOT/scripts/check-cant-fail-scan.sh" "$mb"
    return $?
  fi
  for p in "${test_files[@]}"; do
    scan_rc=0
    scan_out="$(bash "$scanner" --check --file "$ROOT/$p" 2>&1)" || scan_rc=$?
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

run_js_lint() {
  local bin="" bin_dir="" run_path="$PATH" rc=0
  bin="$(resolve_node_bin biome)"
  if [[ -z "$bin" ]]; then
    printf 'SKIP tool missing: biome\n'
    return 3
  fi
  bin_dir="${bin%/*}"
  [[ -n "$bin_dir" && "$bin_dir" != "$bin" ]] && run_path="$bin_dir:$PATH"
  if ((staged)); then
    PATH="$run_path" sh "$ROOT/plugins/javascript-format/git-hooks/lint.sh" || rc=$?
    return "$rc"
  fi
  if [[ -z "$mb" || "$(git rev-parse HEAD 2>/dev/null || true)" == "$mb" ]]; then
    PATH="$run_path" sh "$ROOT/plugins/javascript-format/git-hooks/lint.sh" --worktree || rc=$?
    return "$rc"
  fi
  (
    scratch="$(mktemp -d "${TMPDIR:-/tmp}/pre-pr-js-lint.XXXXXX")" || exit 2
    tree="$scratch/head"
    # shellcheck disable=SC2329 # invoked via trap on EXIT
    cleanup_js_lint() {
      git -C "$ROOT" worktree remove --force "$tree" 2>/dev/null || true
      git -C "$ROOT" worktree prune 2>/dev/null || true
      rm -rf "${scratch:?}"
    }
    trap cleanup_js_lint EXIT
    trap 'exit 130' INT
    trap 'exit 143' TERM

    git -C "$ROOT" worktree add --quiet --no-checkout --detach "$tree" "$mb" 2>/dev/null || exit 2
    git -C "$tree" read-tree "$mb" || exit 2

    while IFS= read -r -d '' cfg_path; do
      if [[ -f "$ROOT/$cfg_path" && ! -L "$ROOT/$cfg_path" ]]; then
        [[ "$cfg_path" != */* ]] || mkdir -p "$tree/${cfg_path%/*}"
        cp -- "$ROOT/$cfg_path" "$tree/$cfg_path"
        git -C "$tree" add -f -- "$cfg_path"
      else
        rm -f "$tree/$cfg_path"
        git -C "$tree" rm -q --cached --ignore-unmatch -- "$cfg_path"
      fi
    done < <(git -C "$tree" ls-files -z -- ':(glob)**/biome.json' ':(glob)**/biome.jsonc' 2>/dev/null)

    for p in "${all_paths[@]}"; do
      case "$p" in
        *.ts | *.tsx | *.js | *.jsx | *.mjs | *.cjs | *.mts | *.cts | *.json | *.jsonc)
          if [[ -f "$ROOT/$p" && ! -L "$ROOT/$p" ]]; then
            [[ "$p" != */* ]] || mkdir -p "$tree/${p%/*}"
            cp -- "$ROOT/$p" "$tree/$p"
            git -C "$tree" add -f -- "$p"
          else
            rm -f "$tree/$p"
            git -C "$tree" rm -q --cached --ignore-unmatch -- "$p"
          fi
          ;;
        *) ;;
      esac
    done

    cd "$tree" && PATH="$run_path" sh "$ROOT/plugins/javascript-format/git-hooks/lint.sh"
  ) || rc=$?
  return "$rc"
}

run_one() {
  local name="$1" out="$2" rc=0 cfg="" bin="" msg=""
  case "$name" in
    exec-bit)
      run_exec_bit >"$out" 2>&1 || rc=$?
      ;;
    size-check)
      run_size_check >"$out" 2>&1 || rc=$?
      ;;
    lychee-offline)
      if ! command -v lychee >/dev/null 2>&1; then
        printf 'SKIP tool missing: lychee (install lychee for offline link checks)\n' >"$out"
        return 3
      fi
      cfg="$(resolve_org_cfg lychee.toml)"
      if [[ -n "$cfg" ]]; then
        lychee --offline --no-progress --config "$cfg" "${md_files[@]}" >"$out" 2>&1 || rc=$?
      else
        lychee --offline --no-progress "${md_files[@]}" >"$out" 2>&1 || rc=$?
      fi
      ;;
    cant-fail-scan)
      run_cant_fail_scan >"$out" 2>&1 || rc=$?
      ;;
    policy-ratchets)
      pre_pr_parity::dispatch "$name" "$ROOT" "$mb" "$jobs" "$work" "${existing_files[@]}" >"$out" 2>&1 || rc=$?
      ;;
    pipefail-grep-q)
      pre_pr_parity::dispatch "$name" "$ROOT" "$mb" "$jobs" "$work" "${sh_files[@]}" >"$out" 2>&1 || rc=$?
      ;;
    selection-audit | max-file-lines | dead-code-diff | purged-em-dashes | fixture-git-isolation | silent-skips | discriminating-test-skips | portability-lint | skill-leaf-names | hook-exec-form | hooks-description | bidi-unicode | context-budget)
      pre_pr_parity::dispatch "$name" "$ROOT" "$mb" "$jobs" "$work" >"$out" 2>&1 || rc=$?
      ;;
    shfmt)
      if ! command -v shfmt >/dev/null 2>&1; then
        printf 'SKIP tool missing: shfmt\n' >"$out"
        return 3
      fi
      shfmt -d "${sh_files[@]}" >"$out" 2>&1 || rc=$?
      ;;
    shellcheck)
      if ! command -v shellcheck >/dev/null 2>&1; then
        printf 'SKIP tool missing: shellcheck\n' >"$out"
        return 3
      fi
      cfg="$(resolve_cfg .shellcheckrc)"
      if [[ -n "$cfg" ]]; then
        shellcheck -x -P SCRIPTDIR --rcfile "$cfg" "${sh_files[@]}" >"$out" 2>&1 || rc=$?
      else
        shellcheck -x -P SCRIPTDIR "${sh_files[@]}" >"$out" 2>&1 || rc=$?
      fi
      ;;
    shell-portability)
      if [[ -n "$mb" ]]; then
        bash "$ROOT/scripts/check-shell-portability.sh" "$mb" >"$out" 2>&1 || rc=$?
      fi
      if ((${#port_paths[@]})); then
        bash "$ROOT/scripts/check-shell-portability.sh" --paths "${port_paths[@]}" >>"$out" 2>&1 || rc=$?
      fi
      ;;
    ruff-format)
      if ! command -v ruff >/dev/null 2>&1 && ! command -v uvx >/dev/null 2>&1; then
        printf 'SKIP tool missing: ruff\n' >"$out"
        return 3
      fi
      run_ruff format --check --diff "${py_files[@]}" >"$out" 2>&1 || rc=$?
      ;;
    ruff-lint)
      if ! command -v ruff >/dev/null 2>&1 && ! command -v uvx >/dev/null 2>&1; then
        printf 'SKIP tool missing: ruff\n' >"$out"
        return 3
      fi
      run_ruff check --no-cache "${py_files[@]}" >"$out" 2>&1 || rc=$?
      ;;
    biome)
      bin="$(resolve_node_bin biome)"
      if [[ -z "$bin" ]]; then
        printf 'SKIP tool missing: biome\n' >"$out"
        return 3
      fi
      "$bin" check --no-errors-on-unmatched "${js_files[@]}" >"$out" 2>&1 || rc=$?
      ;;
    js-lint)
      run_js_lint >"$out" 2>&1 || rc=$?
      ;;
    markdownlint)
      bin="$(resolve_node_bin markdownlint-cli2)"
      if [[ -z "$bin" ]]; then
        printf 'SKIP tool missing: markdownlint-cli2\n' >"$out"
        return 3
      fi
      cfg="$(resolve_org_cfg .markdownlint-cli2.jsonc)"
      if [[ -n "$cfg" ]]; then
        "$bin" --config "$cfg" "${md_files[@]}" >"$out" 2>&1 || rc=$?
      else
        "$bin" "${md_files[@]}" >"$out" 2>&1 || rc=$?
      fi
      ;;
    goimports)
      if ! command -v goimports >/dev/null 2>&1; then
        printf 'SKIP tool missing: goimports\n' >"$out"
        return 3
      fi
      msg="$(goimports -l "${go_files[@]}" 2>&1)" || rc=$?
      printf '%s\n' "$msg" >"$out"
      if ((rc == 0)) && [[ -n "${msg//[[:space:]]/}" ]]; then
        rc=1
      fi
      ;;
    actionlint)
      if ! command -v actionlint >/dev/null 2>&1; then
        printf 'SKIP tool missing: actionlint\n' >"$out"
        return 3
      fi
      actionlint "${wf_files[@]}" >"$out" 2>&1 || rc=$?
      ;;
    typos)
      if ! command -v typos >/dev/null 2>&1; then
        printf 'SKIP tool missing: typos\n' >"$out"
        return 3
      fi
      cfg="$(resolve_org_cfg _typos.toml)"
      if [[ -n "$cfg" ]]; then
        typos --config "$cfg" "${existing_files[@]}" >"$out" 2>&1 || rc=$?
      else
        typos "${existing_files[@]}" >"$out" 2>&1 || rc=$?
      fi
      ;;
    comment-lint)
      if ((staged)); then
        STANDARDS_DIR="$std_dir" sh "$ROOT/plugins/code-tidying/git-hooks/comment-lint.sh" >"$out" 2>&1 || rc=$?
      else
        {
          if [[ -n "$mb" && "$(git rev-parse HEAD 2>/dev/null)" != "$mb" && -f "$ROOT/plugins/code-tidying/git-hooks/comment-lint-ci.sh" ]]; then
            STANDARDS_DIR="$std_dir" bash "$ROOT/plugins/code-tidying/git-hooks/comment-lint-ci.sh" HEAD "$mb"
          fi &&
            STANDARDS_DIR="$std_dir" sh "$ROOT/plugins/code-tidying/git-hooks/comment-lint.sh" --worktree
        } >"$out" 2>&1 || rc=$?
      fi
      ;;
    rules-index)
      bash "$ROOT/plugins/instruction-placement/scripts/render-index.sh" check --file AGENTS.md >"$out" 2>&1 || rc=$?
      ;;
    docs-naming)
      bash "$ROOT/scripts/check-docs-naming.sh" --check >"$out" 2>&1 || rc=$?
      ;;
    loop-lane-floor-drift)
      bash "$ROOT/scripts/check-loop-lane-floor-drift.sh" --check >"$out" 2>&1 || rc=$?
      ;;
    changelog-fragments)
      if [[ -n "$(git status --porcelain --untracked-files=normal -- plugins .changes 2>/dev/null)" ]]; then
        {
          echo "pre-pr-check: uncommitted changes under plugins/ or .changes/ cannot be verified by check-changelog-fragments.sh --check-required (which compares merge-base..HEAD)."
          echo "Commit the plugin and fragment changes, then re-run scripts/pre-pr-check.sh."
        } >"$out"
        rc=1
      else
        {
          bash "$ROOT/scripts/check-changelog-fragments.sh" --check &&
            bash "$ROOT/scripts/check-changelog-fragments.sh" --check-required "$mb"
        } >"$out" 2>&1 || rc=$?
      fi
      ;;
    shared-copies-bump)
      bash "$ROOT/scripts/sync-shared-copies.sh" --check-bump "$mb" >"$out" 2>&1 || rc=$?
      ;;
    changelog-parity)
      {
        bash "$ROOT/scripts/check-changelog-parity.sh" --check &&
          CHANGELOG_PARITY_COLLISIONS=advisory bash "$ROOT/scripts/check-changelog-parity.sh" --check-bump "$mb" &&
          bash "$ROOT/scripts/check-changelog-parity.sh" --check-preserved "$mb" &&
          bash "$ROOT/scripts/check-changelog-parity.sh" --check-order
      } >"$out" 2>&1 || rc=$?
      ;;
    plugin-options-docs)
      if ! command -v python3 >/dev/null 2>&1; then
        printf 'SKIP tool missing: python3\n' >"$out"
        return 3
      fi
      python3 "$ROOT/scripts/sync-plugin-options-docs.py" --check >"$out" 2>&1 || rc=$?
      ;;
    plugin-contracts)
      if ! command -v node >/dev/null 2>&1; then
        printf 'SKIP tool missing: node\n' >"$out"
        return 3
      fi
      if [[ -n "$mb" ]]; then
        VALIDATE_CONTRACTS_BASE_REF="$mb" node "$ROOT/scripts/validate-plugin-contracts.mjs" >"$out" 2>&1 || rc=$?
      else
        node "$ROOT/scripts/validate-plugin-contracts.mjs" >"$out" 2>&1 || rc=$?
      fi
      if ((rc == 0)) && grep -q '^warning: ' "$out"; then
        printf 'pre-pr-check: a contract warning fails like an error.\n' >>"$out"
        rc=1
      fi
      ;;
    marketplace)
      if ! command -v node >/dev/null 2>&1; then
        printf 'SKIP tool missing: node\n' >"$out"
        return 3
      fi
      node "$ROOT/scripts/generate-marketplace.mjs" --check >"$out" 2>&1 || rc=$?
      ;;
    catalog)
      if ! command -v node >/dev/null 2>&1; then
        printf 'SKIP tool missing: node\n' >"$out"
        return 3
      fi
      node "$ROOT/scripts/generate-catalog.mjs" --check >"$out" 2>&1 || rc=$?
      ;;
    cheatsheet)
      if ! command -v node >/dev/null 2>&1; then
        printf 'SKIP tool missing: node\n' >"$out"
        return 3
      fi
      node "$ROOT/scripts/generate-cheatsheet.mjs" --check --root . >"$out" 2>&1 || rc=$?
      ;;
    lint-ratchets)
      if ! command -v python3 >/dev/null 2>&1; then
        printf 'SKIP tool missing: python3\n' >"$out"
        return 3
      fi
      python3 "$ROOT/lib/ratchet.py" check --file "$ROOT/.github/lint-ratchets.json" >"$out" 2>&1 || rc=$?
      ;;
    *)
      printf 'pre-pr-check: unknown check: %s\n' "$name" >"$out"
      return 2
      ;;
  esac
  return "$rc"
}

run_worker() {
  local idx="$1" name="$2" t0 t1 rc=0
  t0="$(now_ms)"
  run_one "$name" "$work/$idx.out" || rc=$?
  t1="$(now_ms)"
  printf '%s %s\n' "$rc" "$((t1 - t0))" >"$work/$idx.meta"
}

declare -a active_pids=()
for i in "${!check_names[@]}"; do
  while ((${#active_pids[@]} >= jobs)); do
    wait "${active_pids[0]}" || true
    active_pids=("${active_pids[@]:1}")
  done
  run_worker "$i" "${check_names[i]}" &
  active_pids+=("$!")
done
for pid in "${active_pids[@]}"; do
  wait "$pid" || true
done

passed=0
failed=0
skipped=0
for i in "${!check_names[@]}"; do
  name="${check_names[i]}"
  rc=2
  ms=0
  if [[ -r "$work/$i.meta" ]]; then
    read -r rc ms <"$work/$i.meta"
  fi
  case "$rc" in
    0)
      printf '  PASS  %-24s %5d ms\n' "$name" "$ms"
      passed=$((passed + 1))
      ;;
    3)
      reason="$(head -n 1 "$work/$i.out" 2>/dev/null)"
      printf '  SKIP  %-24s %5d ms  (%s)\n' "$name" "$ms" "${reason#SKIP }"
      skipped=$((skipped + 1))
      ;;
    *)
      printf '  FAIL  %-24s %5d ms  (exit %s)\n' "$name" "$ms" "$rc" >&2
      sed 's/^/        | /' "$work/$i.out" >&2
      printf '        fix: %s\n' "${check_fixes[i]}" >&2
      failed=$((failed + 1))
      ;;
  esac
done

total_ms="$(($(now_ms) - t_start))"
printf 'pre-pr-check: %d passed, %d failed, %d skipped in %d ms (%d changed path(s)).\n' \
  "$passed" "$failed" "$skipped" "$total_ms" "${#all_paths[@]}"

((failed == 0)) || exit 1
exit 0
