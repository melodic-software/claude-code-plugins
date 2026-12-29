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
# shellcheck source=lib/pre-push-extra-checks.sh
. "$SCRIPT_DIR/lib/pre-push-extra-checks.sh" || exit 2
# shellcheck source=lib/generated-checks.sh
. "$SCRIPT_DIR/lib/generated-checks.sh" || exit 2
# shellcheck source=lib/plugin-bundle-manifests.sh
. "$SCRIPT_DIR/lib/plugin-bundle-manifests.sh" || exit 2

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

if [[ -f "$SCRIPT_DIR/prepare-shared-files.sh" ]] && command -v node >/dev/null; then sh "$SCRIPT_DIR/prepare-shared-files.sh" || exit 2; fi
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

declare -a sh_files=() py_files=() js_files=() md_files=() go_files=() wf_files=() port_files=() code_files=() test_files=() selection_audit_suites=()
need_code_comment=0
need_docs_naming=0
need_floor_drift=0
need_fragments=0
need_shared_copies_bump=0
need_plugin_bundles=0
need_contracts=0
need_ratchet=0
need_skills=0
need_skill_sizes=0
need_plan_lanes=0
need_hooks=0
need_bidi=0
need_vocab_full=0
need_graphql=0
need_fixture_isolation_full=0
need_import_cycles=0
need_claude_config_dir=0
need_glossary_policy=0
need_banned_suffixes=0
declare -A need_generated=()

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
      ;;
    *.json | *.jsonc)
      js_files+=("$p")
      need_code_comment=1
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
      if shell_portability_scope::is_extensionless_script "$p"; then sh_files+=("$p"); fi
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

pre_pr_parity::collect_selection_audit_suites selection_audit_suites ${test_files[@]+"${test_files[@]}"}

for p in "${all_paths[@]}"; do
  case "$p" in
    AGENTS.md | */AGENTS.md | CLAUDE.md | */CLAUDE.md | .github/workflows/* | .github/actions/* | .claude/* | scripts/skills/* | docs/*)
      need_bidi=1
      ;;
    plugins/*/hooks/*) need_hooks=1 ;;
    *) ;;
  esac
  case "$p" in
    plugins/*/skills/*) need_skills=1 ;;
    *) ;;
  esac
  if pre_push_extra::is_skill_size_trigger "$p"; then
    need_skill_sizes=1
  fi
  if pre_push_extra::is_test_lane_trigger "$p"; then
    need_plan_lanes=1
  fi
  case "$p" in
    docs/* | *.md) need_docs_naming=1 ;;
    *) ;;
  esac
  case "$p" in
    GLOSSARY*.md | */GLOSSARY*.md | .github/glossary-policy.json | docs/conventions/domain-driven-design.yaml) need_glossary_policy=1 ;;
    *) ;;
  esac
  case "$p" in
    scripts/check-banned-suffixes.mjs | scripts/banned-suffix-baseline.txt | *.mjs | *.cjs | *.js | *.ts | *.py | *.sh | *.bash | *.ps1 | *.go) need_banned_suffixes=1 ;;
    *) ;;
  esac
  case "$p" in
    prompts/loops/* | plugins/rate-limits/reference/reader-contract.md | scripts/check-loop-lane-floor-drift.sh)
      need_floor_drift=1
      ;;
    *) ;;
  esac
  case "$p" in
    pyrightconfig.json) need_ratchet=1 ;;
    scripts/check-claude-config-dir.py | scripts/check-claude-config-dir.test.sh) need_claude_config_dir=1 ;;
    scripts/check-import-cycles.py | scripts/test_check_import_cycles.py) need_import_cycles=1 ;;
    scripts/check-vocabulary.py | scripts/vocabulary-senses.json) need_vocab_full=1 ;;
    scripts/check-fixture-git-isolation.sh | scripts/lib/fixture-git-isolation-scan.awk | scripts/fixture-git-isolation-baseline.txt | scripts/fixture-git-global-baseline.txt)
      need_fixture_isolation_full=1
      ;;
    *) ;;
  esac
  case "$p" in
    .github/scripts/graphql-operations/unextractable.txt) need_graphql=1 ;;
    .github/* | plugins/* | lib/*)
      case "$p" in
        *.js | *.cjs | *.mjs | *.sh | *.bash | *.yml | *.yaml | *.py) need_graphql=1 ;;
        *) ;;
      esac
      ;;
    *) ;;
  esac
  case "$p" in
    plugins/*)
      case "$p" in
        *.sh | *.bash | *.py | *.mjs | *.js | *.ts | *.tsx | *.cjs) need_claude_config_dir=1 ;;
        *) ;;
      esac
      ;;
    *) ;;
  esac
  case "$p" in
    plugins/* | lib/*)
      case "$p" in
        *.py | *.ts | *.tsx | *.mts | *.cts | *.js | *.jsx | *.mjs | *.cjs) need_import_cycles=1 ;;
        *) ;;
      esac
      ;;
    *) ;;
  esac
  generated_checks::mark need_generated "$p"
  case "$p" in
    plugins/* | .changes/* | scripts/fragment-plugins.txt)
      need_fragments=1
      ;;
    *) ;;
  esac
  case "$p" in
    plugins/* | lib/references/* | docs/plugin-artifact-protocol.md | .claude-plugin/marketplace.json | .changes/autonomy/* | scripts/validate-plugin-contracts.mjs | scripts/plugin-contracts/* | scripts/lib/sharded-baseline.mjs | scripts/org-agnosticism-tokens.txt | scripts/docs-anchor-baseline.txt | scripts/docs-anchor-baselines/* | scripts/fragment-plugins.txt | schemas/plugin-option-naming/shared-options.json | scripts/plugin-option-title-baseline.txt | scripts/plugin-option-usage-baseline.txt | scripts/skill-description-baseline.txt | scripts/sync-shared-plugin-options.mjs | lib/view-registry.mjs)
      need_contracts=1
      ;;
    *) ;;
  esac
done

if ((! staged)) && [[ -f "$ROOT/scripts/assemble-plugins.sh" ]] && plugin_bundle_manifests::exists "$ROOT"; then
  if awk '
    NR == FNR {
      changed[$0] = 1
      if ($0 ~ /^scripts\/plugin-bundles\.d\/[^\/]+\.txt$/) changed_manifest = 1
      next
    }
    {
      sub(/#.*/, "")
      if (NF >= 2 && (changed[$1] || changed[$2])) { found = 1; exit 0 }
    }
    END {
      exit((found || changed_manifest || changed["scripts/plugin-bundles.txt"] || changed["scripts/plugin-bundle-parts.txt"] || changed["scripts/shared-copy-parts.txt"]) ? 0 : 1)
    }
  ' <(printf '%s\n' "${all_paths[@]}") <(
    plugin_bundle_manifests::cat "$ROOT"
    cat "$ROOT/scripts/plugin-bundle-parts.txt" "$ROOT/scripts/shared-copy-parts.txt" 2>/dev/null || true
  ); then
    need_plugin_bundles=1
  fi
fi

if ((! staged)) && [[ -f "$ROOT/scripts/sync-shared-copies.sh" && -f "$ROOT/scripts/shared-copies.txt" ]]; then
  if awk '
    NR == FNR { changed[$0] = 1; next }
    {
      sub(/#.*/, "")
      if (NF >= 2 && (changed[$1] || changed[$2])) { found = 1; exit 0 }
    }
    END { exit(found ? 0 : 1) }
  ' <(printf '%s\n' "${all_paths[@]}") <(cat "$ROOT/scripts/shared-copies.txt" "$ROOT/scripts/shared-copy-parts.txt" 2>/dev/null); then
    need_shared_copies_bump=1
  fi
fi

std_dir="$(standards_cache::dir "$ROOT" 2>/dev/null || true)"

has_standard() {
  standards_cache::has_path "$std_dir" "$1" || standards_cache::dir "$ROOT" "$1" >/dev/null 2>&1
}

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

((${#existing_files[@]})) && register_check "exec-bit" "run the command that each line above states. If nothing runs the file directly, remove the shebang instead; in a shell file, replace it with '# shellcheck shell=<shell>' so that ShellCheck still reads the file. Not a fix: removing the shebang of a script that is run"
((${#sh_files[@]})) && register_check "shfmt" "shfmt -w ${sh_files[*]}"
shellcheck_rc="$(resolve_cfg .shellcheckrc)"
shellcheck_command=(bash "$SCRIPT_DIR/shellcheck-scripts.sh" "$shellcheck_rc" "${sh_files[@]}")
((${#sh_files[@]})) && register_check "shellcheck" "correct what the output above reports, not with a disable comment, then rerun: ${shellcheck_command[*]}"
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
biome_flags=()
if ((${#js_files[@]})) && [[ -f "$ROOT/plugins/javascript-format/git-hooks/lint.sh" ]]; then
  biome_flags=(--linter-enabled=false)
  register_check "js-lint" "sh \"\$(bash scripts/ensure-assembled-plugins.sh --resolve plugins/javascript-format/git-hooks/lint.sh)\" --worktree"
fi
((${#js_files[@]})) && register_check "biome" "bash scripts/run-biome.sh check --write ${biome_flags[*]+"${biome_flags[*]} "}${js_files[*]}"
((${#md_files[@]})) && register_check "markdownlint" "markdownlint-cli2 --fix ${md_files[*]}"
((${#md_files[@]})) && register_check "lychee-offline" "lychee --offline ${md_files[*]}"
((${#go_files[@]})) && register_check "goimports" "goimports -w ${go_files[*]}"
((${#wf_files[@]})) && register_check "actionlint" "actionlint ${wf_files[*]}"
((${#existing_files[@]})) && register_check "typos" "typos -w ${existing_files[*]}"
if ((${#sh_files[@]})) && [[ -f "$ROOT/scripts/check-pipefail-grep-q.sh" ]]; then
  register_check "pipefail-grep-q" "bash scripts/check-pipefail-grep-q.sh ${sh_files[*]}"
fi
if ((${#code_files[@]} && ! staged)) && [[ -f "$ROOT/scripts/check-dead-code-diff.sh" ]]; then
  register_check "dead-code-diff" "bash scripts/check-dead-code-diff.sh --base $mb"
fi
if ((${#existing_files[@]} && ! staged)) && has_standard "components/policy-ratchets/check-policy-ratchets.mjs"; then
  register_check "policy-ratchets" "node <standards>/components/policy-ratchets/check-policy-ratchets.mjs --root . --base-ref $mb --files ..."
fi
if ((! staged)) && has_standard "components/max-file-lines/check-max-file-lines.mjs"; then
  register_check "max-file-lines" "node <standards>/components/max-file-lines/check-max-file-lines.mjs --root . --mode enforcing --base-ref $mb"
fi
if ((${#md_files[@]})) && [[ -f "$ROOT/scripts/check-purged-em-dashes.sh" ]]; then
  register_check "purged-em-dashes" "bash scripts/check-purged-em-dashes.sh"
fi
if ((${#test_files[@]} && ! staged)) && [[ -f "$ROOT/scripts/check-cant-fail-scan.sh" ]]; then
  register_check "cant-fail-scan" "bash scripts/check-cant-fail-scan.sh $mb"
fi
if ((${#test_files[@]} > 0 || need_fixture_isolation_full)); then
  if [[ -f "$ROOT/scripts/check-fixture-git-isolation.sh" ]]; then
    if ((need_fixture_isolation_full || ${#test_files[@]} == 0)); then
      register_check "fixture-git-isolation" "bash scripts/check-fixture-git-isolation.sh --check"
    else
      register_check "fixture-git-isolation" "bash scripts/check-fixture-git-isolation.sh --paths ${test_files[*]}"
    fi
  fi
fi
if ((${#test_files[@]})); then
  [[ -f "$ROOT/scripts/check-silent-skips.sh" ]] && register_check "silent-skips" "bash scripts/check-silent-skips.sh"
  [[ -f "$ROOT/scripts/check-discriminating-test-skips.sh" ]] && register_check "discriminating-test-skips" "bash scripts/check-discriminating-test-skips.sh"
fi
if ((${#existing_files[@]})) && [[ -f "$ROOT/scripts/check-vocabulary.py" && -f "$ROOT/scripts/vocabulary-senses.json" ]]; then
  if ((need_vocab_full && ! staged)); then
    register_check "vocabulary" "python3 -I scripts/check-vocabulary.py"
  else
    register_check "vocabulary" "python3 -I scripts/check-vocabulary.py -- ${existing_files[*]}"
  fi
fi
if ((need_graphql)) && [[ -f "$ROOT/.github/scripts/graphql-operations/unextractable.txt" || -n "${CI_WORKFLOWS_DIR:-}" ]]; then
  register_check "graphql-operations" "fix invalid GraphQL operation or allowlist drift (see .github/scripts/graphql-operations/unextractable.txt)"
fi
if ((! staged)) && [[ -n "$mb" && -f "$ROOT/scripts/check-silent-revert.sh" ]]; then
  register_check "silent-revert" "bash scripts/check-silent-revert.sh $mb..HEAD"
fi
if ((! staged && ${#selection_audit_suites[@]} > 0)) && [[ -f "$ROOT/scripts/selection-audit.sh" ]]; then
  register_check "selection-audit" "timeout 240 bash scripts/selection-audit.sh trace --strict ${selection_audit_suites[*]} </dev/null"
fi
if ((! staged && need_plan_lanes)) && [[ -n "$mb" && -f "$ROOT/scripts/plan-test-lanes.sh" ]]; then
  register_check "plan-test-lanes" "bash scripts/plan-test-lanes.sh --base $mb"
fi
if ((need_skills)); then
  ((! staged)) && [[ -f "$ROOT/scripts/check-skill-portability.sh" ]] && register_check "portability-lint" "bash scripts/check-skill-portability.sh $mb"
  [[ -f "$ROOT/scripts/check-skill-leaf-names.sh" ]] && register_check "skill-leaf-names" "bash scripts/check-skill-leaf-names.sh --check"
fi
if ((need_skill_sizes)); then
  [[ -f "$ROOT/scripts/check-skill-size-ratchets.sh" ]] && register_check "skill-size-ratchets" "bash scripts/check-skill-size-ratchets.sh --check"
fi
if ((need_hooks)); then
  [[ -f "$ROOT/scripts/check-hook-exec-form.sh" ]] && register_check "hook-exec-form" "bash scripts/check-hook-exec-form.sh"
  [[ -f "$ROOT/scripts/check-hooks-description.sh" ]] && register_check "hooks-description" "bash scripts/check-hooks-description.sh"
fi
if ((need_bidi)) && has_standard "components/bidi-unicode/check-bidi-unicode.mjs"; then
  register_check "bidi-unicode" "node <standards>/components/bidi-unicode/check-bidi-unicode.mjs --root ."
fi
if ((need_code_comment)) && [[ -f "$ROOT/plugins/code-tidying/git-hooks/entries.json" || -f "$ROOT/plugins/code-tidying/git-hooks/comment-lint.sh" ]]; then
  register_check "comment-lint" "sh plugins/code-tidying/git-hooks/comment-lint.sh --worktree"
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
if ((need_plugin_bundles && ! staged)) && [[ -f "$ROOT/scripts/assemble-plugins.sh" ]]; then
  register_check "plugin-bundles" "scripts/assemble-plugins.sh --check --strict-no-committed-copies"
fi
if ((! staged)) && [[ -n "${need_generated["changelog-parity"]:-}" && -f "$ROOT/scripts/check-changelog-parity.sh" ]]; then
  register_check "changelog-parity" "scripts/check-changelog-parity.sh --check"
fi
if [[ -n "${need_generated["plugin-options-docs"]:-}" && -f "$ROOT/scripts/sync-plugin-options-docs.py" ]]; then
  register_check "plugin-options-docs" "python3 scripts/sync-plugin-options-docs.py"
fi
if ((need_contracts)) && [[ -f "$ROOT/scripts/validate-plugin-contracts.mjs" ]]; then
  register_check "plugin-contracts" "node scripts/validate-plugin-contracts.mjs"
fi
if [[ -n "${need_generated["marketplace"]:-}" && -f "$ROOT/scripts/generate-marketplace.mjs" ]]; then
  register_check "marketplace" "node scripts/generate-marketplace.mjs"
fi
if [[ -n "${need_generated["catalog"]:-}" && -f "$ROOT/scripts/generate-catalog.mjs" ]]; then
  register_check "catalog" "node scripts/generate-catalog.mjs"
fi
if [[ -n "${need_generated["cheatsheet"]:-}" && -f "$ROOT/scripts/generate-cheatsheet.mjs" ]]; then
  register_check "cheatsheet" "node scripts/generate-cheatsheet.mjs --root ."
fi
if ((need_ratchet)) && [[ -f "$ROOT/scripts/lint-ratchet.py" ]]; then
  register_check "lint-ratchets" "python3 scripts/lint-ratchet.py pyright --base-ref ${mb:-HEAD}"
fi
if ((need_import_cycles)) && [[ -f "$ROOT/scripts/check-import-cycles.py" ]]; then
  register_check "import-cycles" "python3 scripts/check-import-cycles.py"
fi
if ((need_claude_config_dir)) && [[ -f "$ROOT/scripts/check-claude-config-dir.py" ]]; then
  register_check "claude-config-dir" "python3 scripts/check-claude-config-dir.py"
fi
if ((need_glossary_policy)) && has_standard "components/glossary-policy/check-glossaries.mjs"; then
  register_check "glossary-policy" "node <standards>/components/glossary-policy/check-glossaries.mjs --root ."
fi
if ((need_banned_suffixes)) && [[ -f "$ROOT/scripts/check-banned-suffixes.mjs" ]]; then
  register_check "banned-suffixes" "node scripts/check-banned-suffixes.mjs --root . --check"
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
pre_pr_parity::ensure_assembled "$ROOT" "${check_names[@]}"

run_ruff() {
  if [[ -f "$ROOT/scripts/run-ruff.sh" && -f "$ROOT/.github/requirements-ci.txt" ]]; then
    bash "$ROOT/scripts/run-ruff.sh" "$@"
  elif command -v ruff >/dev/null 2>&1; then
    ruff "$@"
  else
    return 127
  fi
}

resolve_plugin_script() {
  local rel="$1"
  if [[ -f "$ROOT/scripts/ensure-assembled-plugins.sh" ]] &&
    bash "$ROOT/scripts/ensure-assembled-plugins.sh" --should-use >/dev/null 2>&1; then
    bash "$ROOT/scripts/ensure-assembled-plugins.sh" --resolve "$rel"
  else
    printf '%s\n' "$ROOT/$rel"
  fi
}

run_js_lint() {
  local bin="" bin_dir="" run_path="$PATH" js_lint_script="" shared_lint="" rc=0
  bin="$(resolve_node_bin biome)"
  if [[ -z "$bin" ]]; then
    printf 'SKIP tool missing: biome\n'
    return 3
  fi
  js_lint_script="$(resolve_plugin_script "plugins/javascript-format/git-hooks/lint.sh")" || return 2
  bin_dir="${bin%/*}"
  [[ -n "$bin_dir" && "$bin_dir" != "$bin" ]] && run_path="$bin_dir:$PATH"
  shared_lint="$(git rev-parse --path-format=absolute --git-path info/lefthook-remotes/standards-main)/.lefthook/pre-commit/standards-lint-js.sh"
  # shellcheck disable=SC2329 # false-positive: called below, also from the subshell
  lint_index() {
    local lint_rc=0
    PATH="$run_path" sh "$js_lint_script" || lint_rc=$?
    if [[ -f "$shared_lint" ]]; then
      PATH="$run_path" sh "$shared_lint" "${js_files[@]}" || lint_rc=$?
    else
      printf "pre-pr-check: %s is missing, so the shared rules were not checked. Fix: run 'lefthook install' in this repository.\n" "$shared_lint"
      lint_rc=1
    fi
    return "$lint_rc"
  }
  if ((staged)); then
    lint_index || rc=$?
    return "$rc"
  fi
  if [[ -z "$mb" ]]; then
    PATH="$run_path" sh "$js_lint_script" --worktree || rc=$?
    return "$rc"
  fi
  (
    scratch="$(mktemp -d "${TMPDIR:-/tmp}/pre-pr-js-lint.XXXXXX")" || exit 2
    tree="$scratch/head"
    # shellcheck disable=SC2329 # false-positive: invoked via trap on EXIT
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

    mirror_path() {
      local rel="$1"
      if [[ -f "$ROOT/$rel" && ! -L "$ROOT/$rel" ]]; then
        [[ "$rel" != */* ]] || mkdir -p "$tree/${rel%/*}"
        cp -- "$ROOT/$rel" "$tree/$rel"
        git -C "$tree" add -f -- "$rel"
      else
        rm -f "$tree/$rel"
        git -C "$tree" rm -q --cached --ignore-unmatch -- "$rel"
      fi
    }

    while IFS= read -r -d '' cfg_path; do
      mirror_path "$cfg_path"
    done < <(git -C "$tree" ls-files -z -- ':(glob)**/biome.json' ':(glob)**/biome.jsonc' 2>/dev/null)

    for p in "${all_paths[@]}"; do
      case "$p" in
        *.ts | *.tsx | *.js | *.jsx | *.mjs | *.cjs | *.mts | *.cts | *.json | *.jsonc)
          mirror_path "$p"
          ;;
        *) ;;
      esac
    done

    cd "$tree" && lint_index
  ) || rc=$?
  return "$rc"
}

require_tool() {
  command -v "$1" >/dev/null 2>&1 && return 0
  printf 'SKIP tool missing: %s\n' "$1"
  return 1
}

run_one() {
  local name="$1" rc=0 cfg="" bin="" msg=""
  local -a cfg_args=()
  case "$name" in
    exec-bit)
      pre_pr_parity::dispatch "$name" "$ROOT" "$mb" "${existing_files[@]}" || rc=$?
      ;;
    lychee-offline)
      if ! command -v lychee >/dev/null 2>&1; then
        printf 'SKIP tool missing: lychee (install lychee for offline link checks)\n'
        return 3
      fi
      cfg="$(resolve_org_cfg lychee.toml)"
      [[ -z "$cfg" ]] || cfg_args+=(--config "$cfg")
      if [[ -f "$ROOT/lychee.toml" && "$ROOT/lychee.toml" != "$cfg" ]]; then
        cfg_args+=(--config "$ROOT/lychee.toml")
      fi
      lychee --offline --no-progress ${cfg_args[@]+"${cfg_args[@]}"} "${md_files[@]}" || rc=$?
      ;;
    cant-fail-scan)
      pre_pr_parity::dispatch "$name" "$ROOT" "$mb" ${test_files[@]+"${test_files[@]}"} || rc=$?
      ;;
    policy-ratchets)
      pre_pr_parity::dispatch "$name" "$ROOT" "$mb" "${existing_files[@]}" || rc=$?
      ;;
    pipefail-grep-q)
      pre_pr_parity::dispatch "$name" "$ROOT" "$mb" "${sh_files[@]}" || rc=$?
      ;;
    fixture-git-isolation)
      pre_pr_parity::dispatch "$name" "$ROOT" "$mb" "$need_fixture_isolation_full" ${test_files[@]+"${test_files[@]}"} || rc=$?
      ;;
    vocabulary)
      vocab_full_arg=0
      ((need_vocab_full && ! staged)) && vocab_full_arg=1
      pre_pr_parity::dispatch "$name" "$ROOT" "$mb" "$vocab_full_arg" "${existing_files[@]}" || rc=$?
      ;;
    graphql-operations)
      pre_pr_parity::dispatch "$name" "$ROOT" "$mb" "$MAIN_ROOT" || rc=$?
      ;;
    silent-revert | plan-test-lanes)
      pre_pr_parity::dispatch "$name" "$ROOT" "$mb" || rc=$?
      ;;
    selection-audit)
      pre_pr_parity::dispatch "$name" "$ROOT" "$mb" "${selection_audit_suites[@]}" || rc=$?
      ;;
    claude-config-dir | glossary-policy | banned-suffixes | max-file-lines | dead-code-diff | purged-em-dashes | silent-skips | discriminating-test-skips | portability-lint | skill-leaf-names | skill-size-ratchets | hook-exec-form | hooks-description | bidi-unicode)
      pre_pr_parity::dispatch "$name" "$ROOT" "$mb" || rc=$?
      ;;
    shfmt)
      require_tool shfmt || return 3
      shfmt -d "${sh_files[@]}" || rc=$?
      ;;
    shellcheck)
      require_tool shellcheck || return 3
      if [[ -z "$shellcheck_rc" ]]; then
        printf 'SKIP no .shellcheckrc here or in a local standards copy; fetch one: bash lib/org-standards.sh dir --root .\n'
        return 3
      fi
      "${shellcheck_command[@]}" || rc=1
      ;;
    shell-portability)
      if [[ -n "$mb" ]]; then
        bash "$ROOT/scripts/check-shell-portability.sh" "$mb" || rc=$?
      fi
      if ((${#port_paths[@]})); then
        bash "$ROOT/scripts/check-shell-portability.sh" --paths "${port_paths[@]}" || rc=$?
      fi
      ;;
    ruff-format)
      if ! command -v ruff >/dev/null 2>&1 && ! command -v uvx >/dev/null 2>&1; then
        printf 'SKIP tool missing: ruff\n'
        return 3
      fi
      run_ruff format --check --diff "${py_files[@]}" || rc=$?
      ;;
    ruff-lint)
      if ! command -v ruff >/dev/null 2>&1 && ! command -v uvx >/dev/null 2>&1; then
        printf 'SKIP tool missing: ruff\n'
        return 3
      fi
      run_ruff check --no-cache "${py_files[@]}" || rc=$?
      ;;
    biome)
      bin="$(resolve_node_bin biome)"
      if [[ -z "$bin" ]]; then
        printf 'SKIP tool missing: biome\n'
        return 3
      fi
      PATH="${bin%/*}:$PATH" bash "$SCRIPT_DIR/run-biome.sh" check ${biome_flags[@]+"${biome_flags[@]}"} "${js_files[@]}" || rc=$?
      ;;
    js-lint)
      run_js_lint || rc=$?
      ;;
    markdownlint)
      bin="$(resolve_node_bin markdownlint-cli2)"
      if [[ -z "$bin" ]]; then
        printf 'SKIP tool missing: markdownlint-cli2\n'
        return 3
      fi
      cfg="$(resolve_org_cfg .markdownlint-cli2.jsonc)"
      [[ -z "$cfg" ]] || cfg_args=(--config "$cfg")
      "$bin" ${cfg_args[@]+"${cfg_args[@]}"} "${md_files[@]}" || rc=$?
      ;;
    goimports)
      require_tool goimports || return 3
      msg="$(goimports -l "${go_files[@]}" 2>&1)" || rc=$?
      printf '%s\n' "$msg"
      if ((rc == 0)) && [[ -n "${msg//[[:space:]]/}" ]]; then
        rc=1
      fi
      ;;
    actionlint)
      require_tool actionlint || return 3
      actionlint "${wf_files[@]}" || rc=$?
      ;;
    typos)
      require_tool typos || return 3
      cfg="$(resolve_org_cfg _typos.toml)"
      [[ -z "$cfg" ]] || cfg_args=(--config "$cfg")
      typos ${cfg_args[@]+"${cfg_args[@]}"} "${existing_files[@]}" || rc=$?
      ;;
    comment-lint)
      local cl_script="" cl_ci_script=""
      cl_script="$(resolve_plugin_script "plugins/code-tidying/git-hooks/comment-lint.sh")" || return 2
      if ((staged)); then
        STANDARDS_DIR="$std_dir" sh "$cl_script" || rc=$?
      else
        {
          if [[ -n "$mb" && "$(git rev-parse HEAD 2>/dev/null)" != "$mb" && -f "${cl_script%.sh}-ci.sh" ]]; then
            cl_ci_script="$(resolve_plugin_script "plugins/code-tidying/git-hooks/comment-lint-ci.sh")" || return 2
            STANDARDS_DIR="$std_dir" bash "$cl_ci_script" HEAD "$mb"
          fi &&
            STANDARDS_DIR="$std_dir" sh "$cl_script" --worktree
        } || rc=$?
      fi
      ;;
    docs-naming)
      bash "$ROOT/scripts/check-docs-naming.sh" --check || rc=$?
      ;;
    loop-lane-floor-drift)
      bash "$ROOT/scripts/check-loop-lane-floor-drift.sh" --check || rc=$?
      ;;
    changelog-fragments)
      if [[ -n "$(git status --porcelain --untracked-files=normal -- plugins .changes 2>/dev/null)" ]]; then
        {
          echo "pre-pr-check: uncommitted changes under plugins/ or .changes/ cannot be verified by check-changelog-fragments.sh --check-required (which compares merge-base..HEAD)."
          echo "Commit the plugin and fragment changes, then re-run scripts/pre-pr-check.sh."
        }
        rc=1
      else
        {
          bash "$ROOT/scripts/check-changelog-fragments.sh" --check &&
            bash "$ROOT/scripts/check-changelog-fragments.sh" --check-required "$mb"
        } || rc=$?
      fi
      ;;
    shared-copies-bump)
      bash "$ROOT/scripts/sync-shared-copies.sh" --check-bump "$mb" || rc=$?
      ;;
    plugin-bundles)
      require_tool node || return 3
      bash "$ROOT/scripts/assemble-plugins.sh" --check --strict-no-committed-copies || rc=$?
      ;;
    changelog-parity)
      {
        bash "$ROOT/scripts/check-changelog-parity.sh" --check &&
          CHANGELOG_PARITY_COLLISIONS=advisory bash "$ROOT/scripts/check-changelog-parity.sh" --check-bump "$mb" &&
          bash "$ROOT/scripts/check-changelog-parity.sh" --check-preserved "$mb" &&
          bash "$ROOT/scripts/check-changelog-parity.sh" --check-order
      } || rc=$?
      ;;
    plugin-options-docs)
      require_tool python3 || return 3
      python3 "$ROOT/scripts/sync-plugin-options-docs.py" --check || rc=$?
      ;;
    plugin-contracts)
      require_tool node || return 3
      if [[ -n "$mb" ]]; then
        msg="$(VALIDATE_CONTRACTS_BASE_REF="$mb" node "$ROOT/scripts/validate-plugin-contracts.mjs" 2>&1)" || rc=$?
      else
        msg="$(node "$ROOT/scripts/validate-plugin-contracts.mjs" 2>&1)" || rc=$?
      fi
      printf '%s\n' "$msg"
      if ((rc == 0)) && grep -q '^warning: ' <<<"$msg"; then
        printf 'pre-pr-check: a contract warning fails like an error.\n'
        rc=1
      fi
      ;;
    marketplace)
      require_tool node || return 3
      node "$ROOT/scripts/generate-marketplace.mjs" --check || rc=$?
      ;;
    catalog)
      require_tool node || return 3
      node "$ROOT/scripts/generate-catalog.mjs" --check || rc=$?
      ;;
    cheatsheet)
      require_tool node || return 3
      node "$ROOT/scripts/generate-cheatsheet.mjs" --check --root . || rc=$?
      ;;
    lint-ratchets)
      require_tool python3 || return 3
      python3 "$ROOT/scripts/lint-ratchet.py" pyright --root "$ROOT" --base-ref "${mb:-HEAD}" || rc=$?
      ;;
    import-cycles)
      require_tool python3 || return 3
      python3 "$ROOT/scripts/check-import-cycles.py" --root "$ROOT" || rc=$?
      ;;
    *)
      printf 'pre-pr-check: unknown check: %s\n' "$name"
      return 2
      ;;
  esac
  return "$rc"
}

run_worker() {
  local idx="$1" name="$2" t0 t1 rc=0
  t0="$(now_ms)"
  run_one "$name" </dev/null >"$work/$idx.out" 2>&1 || rc=$?
  t1="$(now_ms)"
  printf '%s %s\n' "$rc" "$((t1 - t0))" >"$work/$idx.meta"
}

use_wait_n=$((BASH_VERSINFO[0] > 4 || (BASH_VERSINFO[0] == 4 && BASH_VERSINFO[1] >= 3)))
declare -a active_pids=()
running=0
next_wait=0
for i in "${!check_names[@]}"; do
  if ((running >= jobs)); then
    if ((use_wait_n)); then
      wait -n || true
    else
      wait "${active_pids[next_wait]}" || true
      next_wait=$((next_wait + 1))
    fi
    running=$((running - 1))
  fi
  run_worker "$i" "${check_names[i]}" &
  active_pids+=("$!")
  running=$((running + 1))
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
