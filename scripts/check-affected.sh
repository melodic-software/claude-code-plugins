#!/usr/bin/env bash
set -uo pipefail

usage() {
  echo "usage: $(basename "$0") [--tests] [--jobs N] [--budget S] [--base <ref>] [--no-fetch] [--uncommitted]" >&2
  exit 2
}

run_tests=0
mem_free_kib() {
  local free dir="${CHECK_AFFECTED_CGROUP_DIR:-/sys/fs/cgroup$(sed -n 's/^0:://p' /proc/self/cgroup 2>/dev/null)}" max cur inactive
  free="$(awk '/^MemAvailable:/ { print $2 }' "${CHECK_AFFECTED_MEMINFO:-/proc/meminfo}" 2>/dev/null)"
  [[ "$free" =~ ^[0-9]+$ ]] || return 1
  while [[ -n "$dir" ]]; do
    if [[ -r "$dir/memory.max" && -r "$dir/memory.current" ]]; then
      max="$(<"$dir/memory.max")" cur="$(<"$dir/memory.current")"
      inactive="$(awk '$1 == "inactive_file" { print $2 }' "$dir/memory.stat" 2>/dev/null)"
      if [[ "$max" =~ ^[0-9]+$ && "$cur" =~ ^[0-9]+$ ]]; then
        cur=$(((max - cur + ${inactive:-0}) / 1024))
        ((cur >= free)) || free=$((cur > 0 ? cur : 0))
      fi
    fi
    [[ "${dir%/*}" != "$dir" ]] || break
    dir="${dir%/*}"
  done
  echo "$free"
}
cores="$(nproc 2>/dev/null || sysctl -n hw.ncpu 2>/dev/null || echo 2)"
[[ "$cores" =~ ^[1-9][0-9]*$ ]] || cores=2
jobs=$((cores > 1 ? cores - 1 : 1))
((jobs <= 8)) || jobs=8
if free_kib="$(mem_free_kib)"; then
  mem_jobs=$((free_kib / (2 * 1024 * 1024)))
  ((mem_jobs >= 1)) || mem_jobs=1
  ((jobs <= mem_jobs)) || jobs=$mem_jobs
fi
jobs="${CHECK_AFFECTED_JOBS:-$jobs}"
[[ "$jobs" =~ ^[1-9][0-9]*$ ]] || jobs=1
budget="${CHECK_AFFECTED_BUDGET:-120}"
[[ "$budget" =~ ^[1-9][0-9]*$ ]] || budget=120
fetch=1
uncommitted=0
base=
while (($#)); do
  case "$1" in
    --tests) run_tests=1 ;;
    --no-fetch) fetch=0 ;;
    --uncommitted) uncommitted=1 ;;
    --jobs)
      [[ $# -ge 2 ]] || usage
      jobs="$2"
      shift
      ;;
    --jobs=*) jobs="${1#--jobs=}" ;;
    --budget)
      [[ $# -ge 2 ]] || usage
      budget="$2"
      shift
      ;;
    --budget=*) budget="${1#--budget=}" ;;
    --base)
      [[ $# -ge 2 && -n "$2" ]] || usage
      base="$2"
      shift
      ;;
    *) usage ;;
  esac
  shift
done
[[ "$jobs" =~ ^[1-9][0-9]*$ && "$budget" =~ ^[1-9][0-9]*$ ]] || usage

tools="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd -P)" || exit 2
top="$(git -C "${CHECK_DATA_ROOT:-$tools}" rev-parse --show-toplevel 2>/dev/null)" || {
  echo "check-affected: ${CHECK_DATA_ROOT:-$tools} is not inside a git work tree" >&2
  exit 2
}
if [[ -f "$tools/scripts/prepare-shared-files.sh" ]]; then sh "$tools/scripts/prepare-shared-files.sh" || exit 2; fi
cd "$top" || exit 2

if ((uncommitted)); then
  default_base=0
  if [[ -z "$base" ]]; then
    base=origin/main
    default_base=1
  fi
  if ((fetch)) && [[ "$base" == */* ]]; then
    git fetch --quiet "${base%%/*}" "${base#*/}" 2>/dev/null || export CHECK_AFFECTED_FETCH_FAILED=1
  fi
  if ((default_base)) && ! git merge-base HEAD "$base" >/dev/null 2>&1; then
    echo "check-affected: $base has no merge-base with HEAD here, so only the uncommitted change is checked, against HEAD" >&2
    unset CHECK_AFFECTED_FETCH_FAILED
    base=HEAD
  fi
  base="$(git rev-parse --verify --quiet "$base^{commit}")" || {
    echo "check-affected: cannot resolve the base to a commit" >&2
    exit 2
  }
  snap="$(mktemp -d)" || exit 2
  trap 'rm -rf "$snap"' EXIT
  objects="$(cd "$(git rev-parse --git-common-dir)/objects" && pwd -P)" || exit 2
  index="$(git rev-parse --git-path index)" || exit 2
  shallow="$(git rev-parse --git-path shallow)" || exit 2
  [[ ! -f "$index" ]] || cp "$index" "$snap/index" || exit 2
  mkdir "$snap/objects" || exit 2
  export GIT_INDEX_FILE="$snap/index" GIT_OBJECT_DIRECTORY="$snap/objects" GIT_ALTERNATE_OBJECT_DIRECTORIES="$objects"
  paths=()
  while IFS= read -r -d '' f; do
    if [[ -f "$f" || -L "$f" || -d "$f" || ! -e "$f" ]]; then paths+=("$f"); fi
  done < <(git ls-files -z --modified --others --exclude-standard)
  if ((${#paths[@]})); then
    printf '%s\0' "${paths[@]}" | git add -A --pathspec-from-file=- --pathspec-file-nul || exit 2
  fi
  tree="$(git write-tree)" || exit 2
  if [[ "$tree" == "$(git rev-parse "HEAD^{tree}")" ]]; then
    commit="$(git rev-parse HEAD)" || exit 2
  else
    commit="$(git -c user.name=check-affected -c user.email=check-affected@localhost \
      commit-tree "$tree" -p HEAD -m 'check-affected: uncommitted work')" || exit 2
  fi
  unset GIT_INDEX_FILE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
  git -c init.defaultBranch=snapshot init --quiet --template= "$snap/tree" || exit 2
  printf '%s\n' "$snap/objects" "$objects" >"$snap/tree/.git/objects/info/alternates" || exit 2
  [[ ! -f "$shallow" ]] || cp "$shallow" "$snap/tree/.git/shallow" || exit 2
  git -C "$snap/tree" -c core.hooksPath=/dev/null checkout --quiet --detach "$commit" || exit 2
  if [[ -f "$snap/tree/shared-files.json" ]] && cmp -s "$tools/shared-files.json" "$snap/tree/shared-files.json"; then
    cp -R "$tools/.shared-files" "$snap/tree/" || exit 2
  fi
  args=(--base "$base" --no-fetch --jobs "$jobs" --budget "$budget")
  ((run_tests)) && args+=(--tests)
  own=
  [[ "$(pwd -P)" != "$tools" ]] || own="$tools"
  rc=0
  CHECK_AFFECTED_SNAPSHOT_OF="$own" CHECK_DATA_ROOT="$snap/tree" bash "$tools/scripts/check-affected.sh" "${args[@]}" || rc=$?
  exit "$rc"
fi
printf -v deadline '%(%s)T' -1
deadline=$((deadline + budget))
base="${base:-origin/main}"
snapshot=0
[[ -z "${CHECK_AFFECTED_SNAPSHOT_OF-}" || "$CHECK_AFFECTED_SNAPSHOT_OF" != "$tools" ]] || snapshot=1
unset CHECK_AFFECTED_SNAPSHOT_OF
foreign=0
if [[ "$(pwd -P)" != "$tools" ]]; then
  foreign=1
  export CHECK_DATA_ROOT="$PWD"
  # UV_NO_CONFIG stops uv reading uv.toml or [tool.uv] from the checked tree's directories.
  # https://docs.astral.sh/uv/reference/environment/#uv_no_config
  export UV_NO_CONFIG=1
else
  unset CHECK_DATA_ROOT
fi

gates_file="$tools/scripts/check-affected-gates.txt"
declare -a passed=() skipped=() failed=() ci_only=()
out="$(mktemp)" || exit 2
trap 'rm -rf "$out" "$out.failures" "$out.patterns.base" "$out.patterns" "$out.not-run" "$out.left" "$out.node" "$out.md" "$out.cl" "$out.voc"' EXIT

skip() { skipped+=("$1 ($2)"); }
leave_to_ci() { ci_only+=("$1 ($2)"); }

parity_gate() {
  local cond="$1" req="$2" name="$3" reason="$4"
  if ((cond)) && [[ -z "$req" || -f "$req" ]]; then
    return 0
  fi
  skip "$name" "$reason"
  return 1
}

local_parity_gate() {
  if ((foreign)); then
    skip "$3" "checker scans its own script tree; skipped in foreign mode"
    return 1
  fi
  parity_gate "$@"
}

std_cached_cli() {
  local rel="$1" dir=""
  if [[ -f "$tools/scripts/lib/standards-cache.sh" ]]; then
    # shellcheck source=lib/standards-cache.sh
    . "$tools/scripts/lib/standards-cache.sh"
    dir="$(standards_cache::dir "$tools" "$rel" 2>/dev/null || true)"
  elif [[ -n "${STANDARDS_DIR:-}" && -f "$STANDARDS_DIR/$rel" ]]; then
    dir="$STANDARDS_DIR"
  fi
  [[ -n "$dir" && -f "$dir/$rel" ]] && printf '%s\n' "$dir/$rel"
}

node_cli=""
node_cli_gate() {
  node_cli=""
  if (($1)) && command -v node >/dev/null 2>&1; then
    node_cli="$(std_cached_cli "$2")"
  fi
  parity_gate "$((${#node_cli} > 0))" "" "$3" "$4"
}

stage_blob() {
  mkdir -p "$3/$(dirname "$2")" && git show "$1:$2" >"$3/$2"
}

org_config() {
  local org
  org="$(bash "$tools/lib/org-standards.sh" dir --root "${2:-$tools}" 2>/dev/null)" && [[ -f "$org/$1" ]] && printf '%s\n' "$org/$1"
}

std_config() {
  if [[ -f "$tools/$1" ]]; then
    printf '%s\n' "$tools/$1"
  else
    org_config "$1"
  fi
}

std_unread() {
  echo "$1: neither this tree nor the standards org layer has it (lib/org-standards.sh dir could not read the org layer)"
  return 1
}
no_std_config() {
  if [[ -n "${CI:-}" || -n "${STANDARDS_DIR:-}" ]]; then
    run_check "$1" "bash lib/org-standards.sh dir --root ." std_unread "$2"
  else
    skip "$1" "no $2 here, and the standards org layer could not be read"
  fi
}

fail_check() {
  failed+=("$1")
  {
    printf '\nFAIL %s (exit %s). Reproduce: %s\n' "$1" "$2" "$3"
    tail -n 15 "$out"
  } >>"$out.failures"
}

run_check() {
  local name="$1" repro="$2" rc=0
  shift 2
  "$@" >"$out" 2>&1 || rc=$?
  local line
  while IFS= read -r line; do
    skip "$name: ${line#SKIP }" "reported by the check"
  done < <(grep '^SKIP ' "$out")
  case "$rc" in
    0) passed+=("$name") ;;
    2 | 127) skip "$name" "could not run, exit $rc: $(tail -n 1 "$out")" ;;
    *) fail_check "$name" "$rc" "$repro" ;;
  esac
}

fetched=1
[[ -z "${CHECK_AFFECTED_FETCH_FAILED-}" ]] || fetched=0
if ((fetch)) && [[ "$base" == */* ]]; then
  git fetch --quiet "${base%%/*}" "${base#*/}" 2>/dev/null || fetched=0
fi
base_name="$base"
base="$(git rev-parse --verify --quiet "$base^{commit}")" || {
  echo "check-affected: cannot compute the merge-base of HEAD and $base_name: it names no commit" >&2
  exit 2
}

merge_base="$(git merge-base HEAD "$base" 2>/dev/null)" || {
  echo "check-affected: cannot compute the merge-base of HEAD and $base" >&2
  exit 2
}
if ! all_raw="$(git diff --name-only "$merge_base" HEAD)" ||
  ! changed_raw="$(git diff --name-only --diff-filter=d "$merge_base" HEAD)"; then
  echo "check-affected: git diff against $merge_base failed" >&2
  exit 2
fi
mapfile -t changed <<<"$changed_raw"
[[ -n "${changed[0]-}" ]] || changed=()
if [[ -z "$all_raw" && "$(git rev-list --count "$base...HEAD")" != 0 ]]; then
  echo "check-affected: no changed files in $top since $merge_base, yet HEAD is not $base_name, so nothing would be checked. Run the check-affected.sh inside the tree you mean to check, or name that tree in CHECK_DATA_ROOT." >&2
  exit 2
fi

if ((${#changed[@]})) && ! git diff --quiet HEAD -- "${changed[@]}"; then
  echo "check-affected: SKIP every check (uncommitted edits to changed files; the checks read the working tree, a push sends HEAD, and CI checks the pushed commit). Commit or stash them, then rerun." >&2
  exit 0
fi

extensionless_shell_shebang='^#![[:blank:]]*/([^[:space:]]*/)?(env[[:blank:]]+(-S[[:blank:]]+)?([^[:space:]]*/)?)?(sh|bash|dash)([[:space:]]|$)'
is_extensionless_shell() {
  local first_line=""
  [[ "${1##*/}" != *.* && -f "$1" && ! -L "$1" ]] || return 1
  IFS= read -r -n 256 first_line <"$1" || true
  [[ "$first_line" =~ $extensionless_shell_shebang ]]
}

declare -a md=() sh=() py=() plugins=() test_files=() code_files=()
skill_touched=0
drift_touched=0
org_tokens_touched=0
docs_touched=0
floor_touched=0
hooks_touched=0
hooks_json_touched=0
bidi_touched=0
for f in ${changed[@]+"${changed[@]}"}; do
  case "$f" in
    *.md)
      md+=("$f")
      docs_touched=1
      ;;
    *.sh | *.bash)
      sh+=("$f")
      code_files+=("$f")
      ;;
    *.py)
      py+=("$f")
      code_files+=("$f")
      ;;
    *.js | *.mjs | *.cjs | *.ts | *.tsx | *.jsx)
      code_files+=("$f")
      ;;
    *.go) code_files+=("$f") ;;
    *)
      if is_extensionless_shell "$f"; then
        sh+=("$f")
        code_files+=("$f")
      fi
      ;;
  esac
  case "$f" in
    *.test.sh | *.test.mjs | *.test.js | *.test.cjs | *.test.ts | test_*.py | */test_*.py | *_test.py | *.Tests.ps1)
      test_files+=("$f")
      ;;
    *) ;;
  esac
done
while IFS= read -r f; do
  case "$f" in
    plugins/*/*)
      p="${f#plugins/}"
      p="${p%%/*}"
      [[ -d "plugins/$p" && " ${plugins[*]-} " != *" $p "* ]] && plugins+=("$p")
      [[ "$f" == plugins/*/skills/* ]] && skill_touched=1
      [[ "$f" == plugins/*/hooks/* || "$f" == plugins/*/.claude-plugin/plugin.json ]] && hooks_touched=1
      [[ "$f" == plugins/*/hooks/hooks.json ]] && hooks_json_touched=1
      [[ "$f" == plugins/rate-limits/reference/reader-contract.md ]] && floor_touched=1
      drift_touched=1
      org_tokens_touched=1
      ;;
    scripts/cross-plugin-source-registry.txt | scripts/check-cross-plugin-source-drift.sh | scripts/lib/plugin-file-clusters.awk) drift_touched=1 ;;
    scripts/org-repo-tokens-allow.tsv | scripts/org-repo-tokens-allow/* | scripts/check-org-repo-tokens.sh | scripts/lib/org-repo-tokens-*.awk) org_tokens_touched=1 ;;
    AGENTS.md | */AGENTS.md | */CLAUDE.md | .github/workflows/* | .github/actions/* | .claude/* | scripts/skills/* | docs/*) bidi_touched=1 ;;
    prompts/loops/* | scripts/check-loop-lane-floor-drift.sh) floor_touched=1 ;;
    *) ;;
  esac
  [[ "$f" == docs/* ]] && docs_touched=1
done <<<"$all_raw"

md_config=""
((${#md[@]} == 0)) || md_config="$(org_config .markdownlint-cli2.jsonc)"
if ((${#md[@]} == 0)); then
  skip markdown "no changed .md"
elif ! command -v markdownlint-cli2 >/dev/null 2>&1; then
  skip markdown "markdownlint-cli2 not installed"
elif [[ -z "$md_config" ]]; then
  no_std_config markdown .markdownlint-cli2.jsonc
elif ((foreign)); then
  markdown_staged() {
    local stage f kind mode data rc=0
    stage="$out.md"
    mkdir "$stage" || return 2
    while IFS= read -r f; do
      mkdir -p "$stage/${f%/*}" && cp "$tools/$f" "$stage/$f" || rc=2
    done < <(cd "$tools" && find . -name node_modules -prune -o -name .git -prune -o -name '.markdownlint*' -type f -print)
    cp "$md_config" "$stage/org.markdownlint-cli2.jsonc" || rc=2
    for f in ${changed[@]+"${changed[@]}"}; do
      case "${f##*/}" in
        .markdownlint-cli2.jsonc) kind=options ;;
        .markdownlint.jsonc | .markdownlint.json) kind=config ;;
        .markdownlint*)
          echo "SKIP config $f (refused: only .markdownlint-cli2.jsonc, .markdownlint.jsonc and .markdownlint.json are read as data)"
          continue
          ;;
        *) continue ;;
      esac
      mode="$(git ls-tree HEAD -- "$f" | cut -d' ' -f1)"
      if [[ "$mode" != 100644 && "$mode" != 100755 ]]; then
        echo "SKIP config $f (refused: not a regular file)"
      elif data="$(git show "HEAD:$f" | node "$tools/scripts/lib/markdownlint-config-data.mjs" "$kind")"; then
        mkdir -p "$stage/$(dirname "$f")" && printf '%s\n' "$data" >"$stage/$f" || rc=2
      else
        echo "SKIP config $f (refused: ${data:-the data check could not run})"
      fi
    done
    for f in "${md[@]}"; do
      stage_blob HEAD "$f" "$stage" || rc=2
    done
    ((rc)) || (cd "$stage" && markdownlint-cli2 --config org.markdownlint-cli2.jsonc "${md[@]}") || rc=$?
    rm -rf "$stage"
    return "$rc"
  }
  run_check markdown "markdownlint-cli2 --config org.markdownlint-cli2.jsonc ${md[*]}" markdown_staged
else
  run_check markdown "markdownlint-cli2 --config $md_config ${md[*]}" \
    markdownlint-cli2 --config "$md_config" "${md[@]}"
fi

sc_rc=""
((${#sh[@]} == 0)) || sc_rc="$(std_config .shellcheckrc)"
if ((${#sh[@]} == 0)); then
  skip shellcheck "no changed shell"
elif ! command -v shellcheck >/dev/null 2>&1; then
  skip shellcheck "shellcheck not installed"
elif [[ -z "$sc_rc" ]]; then
  no_std_config shellcheck .shellcheckrc
else
  run_check shellcheck "bash scripts/shellcheck-scripts.sh $sc_rc ${sh[*]}" \
    bash "$tools/scripts/shellcheck-scripts.sh" "$sc_rc" "${sh[@]}"
fi

run_check shell-portability "scripts/check-shell-portability.sh $merge_base" \
  "$tools/scripts/check-shell-portability.sh" "$merge_base"

frag() {
  "$tools/scripts/check-changelog-fragments.sh" --check &&
    "$tools/scripts/check-changelog-fragments.sh" --check-required "$base"
}
run_check changelog-fragments \
  "scripts/check-changelog-fragments.sh --check && scripts/check-changelog-fragments.sh --check-required $base" frag

if ((fetched)); then
  run_check stale-base-overlap "scripts/check-stale-base-overlap.sh --check $base" \
    "$tools/scripts/check-stale-base-overlap.sh" --check "$base"
else
  skip stale-base-overlap "git fetch of $base_name failed"
fi

if ((${#py[@]} == 0)); then
  skip ruff "no changed .py"
else
  run_check ruff "scripts/run-ruff.sh check --force-exclude ${py[*]}" "$tools/scripts/run-ruff.sh" check --force-exclude "${py[@]}"
fi

# shellcheck source=lib/run-checks-excludes.sh
. "$tools/scripts/lib/run-checks-excludes.sh" || exit 2

typos_check() {
  local g listed
  local -a excludes=()
  listed="$(run_checks_excludes::list typos "$merge_base")" || return 1
  while IFS= read -r g; do [[ -z "$g" ]] || excludes+=(--exclude "$g"); done <<<"$listed"
  typos --config "$1" --force-exclude ${excludes[@]+"${excludes[@]}"} -- "${changed[@]}" || return 1
}
typos_org=1
typos_config="$(org_config _typos.toml)" || {
  typos_org=0
  typos_config="$tools/_typos.toml"
  [[ -f "$typos_config" ]] || typos_config="$PWD/_typos.toml"
}
if ((${#changed[@]} == 0)); then
  skip typos "no changed files"
elif ! command -v typos >/dev/null 2>&1; then
  leave_to_ci typos "typos not installed here"
elif ((! typos_org)) && [[ -n "${CI:-}" || -n "${STANDARDS_DIR:-}" ]]; then
  no_std_config typos _typos.toml
elif [[ ! -f "$typos_config" ]]; then
  skip typos "no _typos.toml"
else
  run_check typos "typos --config $typos_config ${changed[*]}" typos_check "$typos_config"
fi

if ((${#changed[@]} == 0)); then
  skip comment-hygiene "no changed files"
else
  run_check comment-hygiene "bash scripts/check-comment-hygiene.sh $merge_base ${changed[*]}" \
    bash "$tools/scripts/check-comment-hygiene.sh" "$merge_base" "${changed[@]}"
fi

comment_lint=plugins/code-tidying/git-hooks/comment-lint.sh
if ((${#changed[@]} == 0)); then
  skip comment-lint "no changed files"
elif [[ ! -f "$tools/$comment_lint" && ! -f "$tools/plugins/code-tidying/git-hooks/entries.json" ]]; then
  skip comment-lint "no $comment_lint beside this script"
elif ! python3 -c 'import pygments' >/dev/null 2>&1; then
  skip comment-lint "python3 with pygments not installed"
else
  # shellcheck source=lib/comment-lint-merge-base.sh
  . "$tools/scripts/lib/comment-lint-merge-base.sh" || exit 2
  run_check comment-lint \
    "AI_AGENT=ci sh $comment_lint --worktree for uncommitted edits, else bash plugins/code-tidying/git-hooks/comment-lint-ci.sh HEAD $merge_base" \
    comment_lint_merge_base_diff
fi

vocabulary=scripts/check-vocabulary.py
vocabulary_senses=scripts/vocabulary-senses.json
declare -a vocabulary_files=() vocabulary_links=()
declare -A head_mode=()
if ((${#changed[@]})); then
  while IFS= read -r -d '' entry; do
    head_mode["${entry#*$'\t'}"]="${entry%% *}"
  done < <(git ls-tree -z HEAD -- "${changed[@]}")
fi
for f in ${changed[@]+"${changed[@]}"}; do
  case "${head_mode[$f]:-}" in
    100644 | 100755) vocabulary_files+=("$f") ;;
    120000) vocabulary_links+=("$f") ;;
    *) ;;
  esac
done
vocabulary_staged() {
  local d="$out.voc" f
  for f in "${vocabulary_files[@]}"; do
    stage_blob HEAD "$f" "$d" || return 2
  done
  mkdir -p "$d/scripts" && cp "$tools/$vocabulary" "$tools/$vocabulary_senses" "$d/scripts/" || return 2
  (cd "$d" && python3 -I "$vocabulary" -- "${vocabulary_files[@]}")
}
if ! command -v python3 >/dev/null 2>&1; then
  skip vocabulary "python3 not installed"
elif [[ ! -f "$tools/$vocabulary" || ! -f "$tools/$vocabulary_senses" ]]; then
  skip vocabulary "no $vocabulary and $vocabulary_senses beside this script"
elif grep -qxE 'scripts/(check-vocabulary\.py|vocabulary-senses\.json)' <<<"$all_raw"; then
  if ((foreign)); then
    skip vocabulary "the branch changes the checker or its senses file; CI runs the branch's copy"
  elif ! git diff --quiet HEAD; then
    skip vocabulary "the branch changes the checker or its senses file, and the whole-tree scan would read uncommitted edits a push does not send"
  else
    run_check vocabulary "python3 -I scripts/check-vocabulary.py" python3 -I "$tools/$vocabulary"
  fi
elif ((${#vocabulary_files[@]} == 0)); then
  skip vocabulary "no changed regular file"
else
  for f in ${vocabulary_links[@]+"${vocabulary_links[@]}"}; do
    skip "vocabulary: $f" "a symlink, which CI scans through to its target"
  done
  run_check vocabulary "python3 -I scripts/check-vocabulary.py ${vocabulary_files[*]}" vocabulary_staged
fi

machine_paths_lib=plugins/guardrails/lib/path-detection/machine-path-patterns.sh
machine_paths_default_types='*.cs *.csproj *.json *.jsonc *.js *.jsx *.md *.props *.ps1 *.psm1 *.py *.sh *.slnx *.targets *.tmpl *.toml *.ts *.tsx *.yaml *.yml'
declare -a machine_paths_types=() machine_paths_excludes=() machine_paths_files=()
read -ra machine_paths_types <<<"$machine_paths_default_types"
for f in ${changed[@]+"${changed[@]}"}; do
  for g in "${machine_paths_types[@]}"; do
    # shellcheck disable=SC2053 # false-positive: $g is a glob on purpose.
    if [[ "$f" == $g ]]; then
      machine_paths_files+=(":(literal)$f")
      break
    fi
  done
done

machine_paths_load() {
  if ! git show "$merge_base:$machine_paths_lib" >"$out.patterns" 2>/dev/null; then
    local bundle=scripts/plugin-bundles.d/standards.txt src
    src="$(git show "$merge_base:$bundle" 2>/dev/null | awk -v dest="$machine_paths_lib" '$2 == dest { print $1 }')" || return 1
    [[ "$src" == .shared-files/* && "$src" != *..* ]] || return 1
    if git show "$merge_base:shared-files.json" | cmp -s - "$tools/shared-files.json"; then
      cp "$tools/$src" "$out.patterns" || return 1
    else
      local prior="$out.patterns.base" file
      git init -q "$prior" || return 1
      for file in .gitignore shared-files.json shared-files.mjs; do
        git show "$merge_base:$file" >"$prior/$file" || return 1
      done
      node "$prior/shared-files.mjs" >/dev/null && cp "$prior/$src" "$out.patterns" || return 1
    fi
  fi
  # shellcheck source=../.shared-files/standards/components/path-detection/machine-path-patterns.sh
  . "$out.patterns" || return 1
  [[ -n "${HPP_WIN_USER_BODY-}" && -n "${HPP_MACOS_USER_BODY-}" && -n "${HPP_LINUX_USER_BODY-}" &&
    -n "${HPP_WIN_REPO_BODY-}" && -n "${HPP_ESCAPED_WIN_REPO_BODY-}" ]]
}

machine_paths_exempt() {
  local span child rest trimmed n=0
  while IFS= read -r span; do
    [[ -n "$span" ]] || continue
    n=$((n + 1))
    child="${span##*[/\\]}"
    rest="$(printf '%s' "$child" | LC_ALL=C tr -d '[:punct:]')" || return 1
    rest="${rest//$'\342\200\246'/}"
    [[ -n "$child" && -z "$rest" ]] && continue
    if [[ "$2" == 1 ]]; then
      trimmed="$(printf '%s\n' "$child" | LC_ALL=C sed 's/[^A-Za-z0-9._-]*$//')" || return 1
      [[ "${trimmed%.}" == Shared ]] && continue
    fi
    return 1
  done < <(printf '%s\n' "$3" | grep -oE -- "$1")
  ((n))
}

machine_paths_scan() {
  local matches line content rc=0 found=0
  matches="$(git grep -nIE -e "$3" -- "${machine_paths_files[@]}" ${machine_paths_excludes[@]+"${machine_paths_excludes[@]}"})" || rc=$?
  ((rc <= 1)) || return 2
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    content="${line#*:*:}"
    if [[ "$content" != "$line" ]]; then
      [[ "$content" == *machine-path:allow* ]] && continue
      machine_paths_exempt "$3" "$2" "$content" && continue
    fi
    echo "$1: $line"
    found=1
  done <<<"$matches"
  return "$found"
}

machine_paths_check() {
  local boundary i g rc found=0 errored=0 listed
  listed="$(run_checks_excludes::list machineSpecificPaths "$merge_base")" || return 1
  while IFS= read -r g; do
    [[ -n "$g" ]] || continue
    if [[ "$g" != ':(exclude)'* && "$g" != ':!'* && "$g" != ':^'* ]]; then
      echo "machine-specific-paths: automation.json checks.runChecks.machineSpecificPathsExclude holds '$g', which does not exclude anything. Fix: write it as ':(exclude)<path>', or remove it. Not a fix: excluding more paths."
      return 1
    fi
    machine_paths_excludes+=("$g")
  done <<<"$listed"
  boundary=$'(^|[[:space:]"\'`(=]|file://)'
  local -a labels=("Windows user path" "macOS user path" "Linux user path" "Windows repo path" "Escaped Windows repo path")
  local -a patterns=("$HPP_WIN_USER_BODY" "$boundary$HPP_MACOS_USER_BODY" "$boundary$HPP_LINUX_USER_BODY"
    "$HPP_WIN_REPO_BODY" "$HPP_ESCAPED_WIN_REPO_BODY")
  for i in "${!labels[@]}"; do
    rc=0
    machine_paths_scan "${labels[i]}" "$((i == 1))" "${patterns[i]}" || rc=$?
    case "$rc" in
      0) ;;
      1) found=1 ;;
      *)
        echo "${labels[i]}: git grep failed"
        errored=1
        ;;
    esac
  done
  if ((found)); then
    echo "Use portable placeholders (<repo-root>, <user>) or relative paths, or mark the line machine-path:allow."
    return 1
  fi
  ((errored)) && return 2
  return 0
}

if ((${#machine_paths_files[@]} == 0)); then
  skip machine-specific-paths "no changed file of a type it scans"
elif ! machine_paths_load; then
  skip machine-specific-paths "no loadable $machine_paths_lib at the merge-base"
else
  run_check machine-specific-paths "scripts/check-affected.sh --base $base" machine_paths_check
fi

run_check spoke-plugin-root "scripts/check-spoke-plugin-root.sh --check" \
  "$tools/scripts/check-spoke-plugin-root.sh" --check

run_check cost-figures "scripts/check-cost-figures.sh --check" \
  "$tools/scripts/check-cost-figures.sh" --check

run_check token-literals "scripts/check-token-literals.sh --base $merge_base" \
  "$tools/scripts/check-token-literals.sh" --base "$merge_base"

resolve_plugin_tool() {
  local rel="$1"
  if [[ -f "$tools/scripts/ensure-assembled-plugins.sh" ]] &&
    bash "$tools/scripts/ensure-assembled-plugins.sh" --should-use 2>/dev/null; then
    bash "$tools/scripts/ensure-assembled-plugins.sh" --resolve "$rel"
    return $?
  fi
  printf '%s/%s\n' "$tools" "$rel"
}

rv=plugins/guardrails/git-hooks/reference-verify.sh
if parity_gate 1 "$tools/$rv" reference-verify "no $rv in this repository"; then
  rv_run="$(resolve_plugin_tool "$rv")" || exit 2
  run_check reference-verify "sh $rv --base $base" sh "$rv_run" --base "$base"
fi
rg=plugins/instruction-placement/scripts/check-rule-globs.sh
if parity_gate 1 "$tools/$rg" rule-globs "no $rg in this repository"; then
  rg_run="$(resolve_plugin_tool "$rg")" || exit 2
  run_check rule-globs "bash $rg --base $base" bash "$rg_run" --base "$base"
fi
lf=plugins/bash-format/git-hooks/lint-full.sh
if parity_gate 1 "$tools/$lf" lint-full "no $lf in this repository"; then
  lf_run="$(resolve_plugin_tool "$lf")" || exit 2
  run_check lint-full "sh $lf --base $base" sh "$lf_run" --base "$base"
fi

parity_gate "$drift_touched" "" cross-plugin-source-drift "no plugin file, drift script or registry changed" &&
  run_check cross-plugin-source-drift "scripts/check-cross-plugin-source-drift.sh --check" "$tools/scripts/check-cross-plugin-source-drift.sh" --check

parity_gate "$org_tokens_touched" "" org-repo-tokens "no plugin file, org-repo-tokens script or allow file changed" &&
  run_check org-repo-tokens "scripts/check-org-repo-tokens.sh --check" "$tools/scripts/check-org-repo-tokens.sh" --check

run_check plugin-imports "scripts/check-plugin-imports.sh" \
  "$tools/scripts/check-plugin-imports.sh"

if ((foreign)) && grep -qx scripts/sync-plugin-options-docs.py <<<"$all_raw"; then
  skip plugin-options-docs "the branch changes the generator; CI runs the branch's copy"
else
  run_check plugin-options-docs "python3 scripts/sync-plugin-options-docs.py --check" \
    python3 "$tools/scripts/sync-plugin-options-docs.py" --check
fi

parity() {
  local p="$tools/scripts/check-changelog-parity.sh"
  "$p" --check &&
    CHANGELOG_PARITY_COLLISIONS=advisory "$p" --check-bump "$base" &&
    "$p" --check-preserved "$base" &&
    "$p" --check-order
}
run_check changelog-parity \
  "scripts/check-changelog-parity.sh --check; CHANGELOG_PARITY_COLLISIONS=advisory scripts/check-changelog-parity.sh --check-bump $base; scripts/check-changelog-parity.sh --check-preserved $base; scripts/check-changelog-parity.sh --check-order" \
  parity

node_cli_gate "$((${#changed[@]} > 0))" components/policy-ratchets/check-policy-ratchets.mjs policy-ratchets "no changed files or cached standards policy-ratchets CLI unavailable" &&
  run_check policy-ratchets "node $node_cli --root . --base-ref $merge_base --files ${changed[*]}" node "$node_cli" --root "$top" --base-ref "$merge_base" --files "${changed[@]}"

node_cli_gate "$((${#all_raw} > 0))" components/max-file-lines/check-max-file-lines.mjs max-file-lines "no changed files or cached standards max-file-lines CLI unavailable" &&
  run_check max-file-lines "node $node_cli --root . --mode enforcing --base-ref $merge_base" node "$node_cli" --root "$top" --mode enforcing --base-ref "$merge_base"

parity_gate "$((${#test_files[@]} > 0))" "$tools/scripts/check-cant-fail-scan.sh" cant-fail-scan "no changed test file or checker absent" &&
  run_check cant-fail-scan "scripts/check-cant-fail-scan.sh $merge_base" "$tools/scripts/check-cant-fail-scan.sh" "$merge_base"

local_parity_gate "$((${#sh[@]} > 0))" "$tools/scripts/check-pipefail-grep-q.sh" pipefail-grep-q "no changed shell or checker absent" &&
  run_check pipefail-grep-q "scripts/check-pipefail-grep-q.sh ${sh[*]}" "$tools/scripts/check-pipefail-grep-q.sh" "${sh[@]}"

pyright_touched="$(grep -cE '(^pyrightconfig\.json|\.pyi?)$' <<<"$all_raw")"
local_parity_gate "$pyright_touched" "$tools/scripts/lint-ratchet.py" lint-ratchet-pyright "no Python file or pyrightconfig.json changed, or checker absent" &&
  run_check lint-ratchet-pyright "python3 scripts/lint-ratchet.py pyright --base-ref $merge_base" python3 "$tools/scripts/lint-ratchet.py" pyright --base-ref "$merge_base"

import_cycles_touched="$(grep -cE '(^scripts/(check-import-cycles\.py|test_check_import_cycles\.py)$|^(plugins|lib)/.*\.(py|ts|tsx|mts|cts|js|jsx|mjs|cjs)$)' <<<"$all_raw")"
local_parity_gate "$import_cycles_touched" "$tools/scripts/check-import-cycles.py" import-cycles "no Python or JS/TS file under plugins/ or lib/ changed, or checker absent" &&
  run_check import-cycles "python3 scripts/check-import-cycles.py" python3 "$tools/scripts/check-import-cycles.py" --root "$top"

local_parity_gate "$((${#code_files[@]} > 0))" "$tools/scripts/check-dead-code-diff.sh" dead-code-diff "no changed code file or checker absent" &&
  run_check dead-code-diff "bash scripts/check-dead-code-diff.sh --base $merge_base" bash "$tools/scripts/check-dead-code-diff.sh" --base "$merge_base"

local_parity_gate "$((${#md[@]} > 0))" "$tools/scripts/check-purged-em-dashes.sh" purged-em-dashes "no changed .md or checker absent" &&
  run_check purged-em-dashes "scripts/check-purged-em-dashes.sh" "$tools/scripts/check-purged-em-dashes.sh"

local_parity_gate "$skill_touched" "$tools/scripts/check-skill-portability.sh" portability-lint "no changed skill file or checker absent" &&
  run_check portability-lint "scripts/check-skill-portability.sh $merge_base" "$tools/scripts/check-skill-portability.sh" "$merge_base"

local_parity_gate "$skill_touched" "$tools/scripts/check-skill-leaf-names.sh" skill-leaf-names "no changed skill file or checker absent" &&
  run_check skill-leaf-names "scripts/check-skill-leaf-names.sh --check" "$tools/scripts/check-skill-leaf-names.sh" --check

parity_gate "$skill_touched" "$tools/scripts/check-skill-size-ratchets.sh" skill-size-ratchets "no changed skill file or checker absent" &&
  run_check skill-size-ratchets "scripts/check-skill-size-ratchets.sh --check" "$tools/scripts/check-skill-size-ratchets.sh" --check

local_parity_gate "$docs_touched" "$tools/scripts/check-docs-naming.sh" docs-naming "no changed docs or .md file, or checker absent" &&
  run_check docs-naming "scripts/check-docs-naming.sh --check" "$tools/scripts/check-docs-naming.sh" --check

local_parity_gate "$floor_touched" "$tools/scripts/check-loop-lane-floor-drift.sh" loop-lane-floor-drift "no changed loop-lane floor input or checker absent" &&
  run_check loop-lane-floor-drift "scripts/check-loop-lane-floor-drift.sh --check" "$tools/scripts/check-loop-lane-floor-drift.sh" --check

local_parity_gate "$hooks_touched" "$tools/scripts/check-hook-exec-form.sh" hook-exec-form "no changed plugin hook or checker absent" &&
  run_check hook-exec-form "scripts/check-hook-exec-form.sh" "$tools/scripts/check-hook-exec-form.sh"

local_parity_gate "$hooks_json_touched" "$tools/scripts/check-hooks-description.sh" hooks-description "no changed hooks.json or checker absent" &&
  run_check hooks-description "scripts/check-hooks-description.sh" "$tools/scripts/check-hooks-description.sh"

local_parity_gate "$((${#test_files[@]} > 0))" "$tools/scripts/check-fixture-git-isolation.sh" fixture-git-isolation "no changed test file or checker absent" &&
  run_check fixture-git-isolation "scripts/check-fixture-git-isolation.sh --check" "$tools/scripts/check-fixture-git-isolation.sh" --check

local_parity_gate "$((${#test_files[@]} > 0))" "$tools/scripts/check-silent-skips.sh" silent-skips "no changed test file or checker absent" &&
  run_check silent-skips "scripts/check-silent-skips.sh" "$tools/scripts/check-silent-skips.sh"

local_parity_gate "$((${#test_files[@]} > 0))" "$tools/scripts/check-discriminating-test-skips.sh" discriminating-test-skips "no changed test file or checker absent" &&
  run_check discriminating-test-skips "scripts/check-discriminating-test-skips.sh" "$tools/scripts/check-discriminating-test-skips.sh"

bidi_check() {
  local -a bf=()
  mapfile -d '' -t bf < <(git ls-files -z -- .github/workflows .github/actions .claude scripts/skills AGENTS.md CLAUDE.md docs 2>/dev/null)
  ((${#bf[@]} == 0)) || node "$node_cli" --root "$top" "${bf[@]}"
}
node_cli_gate "$bidi_touched" components/bidi-unicode/check-bidi-unicode.mjs bidi-unicode "no guarded file changed or cached standards CLI unavailable" &&
  run_check bidi-unicode "node $node_cli --root . ..." bidi_check

mod_gate_skip=
if ((foreign && ! snapshot)) &&
  awk '/^scripts\/plugin-mod-gate\// && !/\.test\.(mjs|sh)$/ { found = 1 } END { exit !found }' <<<"$all_raw"; then
  mod_gate_skip="the branch changes the mod gate; CI runs the branch's copy"
fi
mod_declarations() {
  node "$tools/scripts/plugin-mod-gate/check-mod-declarations.mjs" . "$tools/scripts/plugin-mod-gate/mod-policy.json" || return 1
}
if [[ -n "$mod_gate_skip" ]]; then
  skip mod-declarations "$mod_gate_skip"
elif parity_gate "$((${#all_raw} > 0))" "$tools/scripts/plugin-mod-gate/check-mod-declarations.mjs" mod-declarations "no changed files or checker absent"; then
  if command -v node >/dev/null 2>&1; then
    run_check mod-declarations "node scripts/plugin-mod-gate/check-mod-declarations.mjs . scripts/plugin-mod-gate/mod-policy.json" mod_declarations
  else
    skip mod-declarations "node not installed"
  fi
fi

halt=${#failed[@]}
halt_why="a static check failed above"

if ((halt)); then
  skip validate-plugins "$halt_why"
elif ((${#plugins[@]} == 0)); then
  skip validate-plugins "no plugin changed"
elif [[ -n "$mod_gate_skip" ]]; then
  skip validate-plugins "$mod_gate_skip"
elif ! command -v claude >/dev/null 2>&1; then
  skip validate-plugins "claude CLI not installed"
elif ((foreign && ! snapshot)) && [[ -f shared-files.json && ! -d .shared-files ]]; then
  skip validate-plugins "the checked tree has no .shared-files; --uncommitted supplies them when both shared-files.json match"
else
  contracts_skip=
  if ((foreign && ! snapshot)) && grep -qxE 'scripts/(validate-plugin-contracts\.(mjs|test\.sh)|plugin-contracts/[^/]+\.mjs|sync-shared-plugin-options\.mjs|lib/sharded-baseline\.mjs)' <<<"$all_raw"; then
    contracts_skip="the branch changes the validator; CI runs the branch's copy"
  fi
  run_check validate-plugins "CHECK_AFFECTED_JOBS=$jobs scripts/validate-plugins.sh --only \"${plugins[*]}\"" \
    env CHECK_AFFECTED_JOBS="$jobs" CHECK_SKIP_CONTRACTS="$contracts_skip" "$tools/scripts/validate-plugins.sh" --only "${plugins[*]}"
fi

if ((halt)); then
  skip changed-skills "$halt_why"
elif ((! skill_touched)); then
  skip changed-skills "no changed skill file"
elif ((foreign)); then
  skip changed-skills "runs the checked tree's own skill-quality code"
elif ((run_tests)); then
  run_check changed-skills "scripts/check-changed-skills.sh $base" \
    env PLUGIN_TEST_DEADLINE="$deadline" "$tools/scripts/check-changed-skills.sh" "$base"
else
  run_check changed-skills "CHECK_SKILL_SKIP_SCRIPT_TESTS=1 scripts/check-changed-skills.sh $base" \
    env CHECK_SKILL_SKIP_SCRIPT_TESTS=1 "$tools/scripts/check-changed-skills.sh" "$base"
fi

scoped_suites=()
for f in ${changed[@]+"${changed[@]}"}; do
  case "${f##*/}" in
    *.test.sh | *.test.js | *.test.mjs | *.test.ts | test_*.py | *.Tests.ps1) grep -q 'test-scope:' "$f" 2>/dev/null && scoped_suites+=("$f") ;;
    *) ;;
  esac
done
scope_globs() {
  local rc=0
  "$tools/scripts/affected-tests.sh" --allow-unmapped "$@" >/dev/null || rc=$?
  ((rc == 0)) && return 0
  ((rc == 2)) && grep -q 'declares test-scope globs that match no file' "$out" && return 1
  return 2
}
if ((halt)); then
  skip test-scope-globs "$halt_why"
elif ((${#scoped_suites[@]} == 0)); then
  skip test-scope-globs "no changed test file declares test-scope"
else
  run_check test-scope-globs "scripts/affected-tests.sh --allow-unmapped ${scoped_suites[*]}" scope_globs "${scoped_suites[@]}"
fi

plan_test_lanes() {
  local rc=0 now left
  local -a paths=() cmd=(env -u CHECK_DATA_ROOT bash "$tools/scripts/plan-test-lanes.sh" --)
  mapfile -d '' -t paths < <(git diff --name-only -z "$merge_base" HEAD)
  ((${#paths[@]})) || return 0
  printf -v now '%(%s)T' -1
  if ((left = deadline - now, left <= 0)); then echo "past the ${budget}s budget, left to CI" && return 2; fi
  ! command -v timeout >/dev/null 2>&1 || cmd=(timeout "${left}s" "${cmd[@]}")
  "${cmd[@]}" "${paths[@]}" >/dev/null || rc=$?
  ((rc == 0)) && return 0
  ((rc == 2)) && grep -qE 'is a selected Node suite that no lane runs|which is no suite kind this planner knows|scripts/affected-tests\.sh exited 1|declares test-scope globs that match no file|a suite path carries a quote or a backslash|has no rows|has no owner directory|names a job and no step key' "$out" && return 1
  return 2
}
if ((halt)); then
  skip plan-test-lanes "$halt_why"
elif ((foreign)); then
  skip plan-test-lanes "checker scans its own script tree; skipped in foreign mode"
elif [[ ! -f "$tools/scripts/plan-test-lanes.sh" ]]; then
  skip plan-test-lanes "no scripts/plan-test-lanes.sh in this repository"
elif [[ -z "$all_raw" ]]; then
  skip plan-test-lanes "no changed files"
elif [[ -n "$(git status --porcelain -- '*.test.sh' scripts/node-subprojects.txt scripts/outside-node-packages.txt scripts/outside-node-exclusions.txt scripts/plan-test-lanes.sh 2>/dev/null)" ]]; then
  skip plan-test-lanes "uncommitted planner inputs in the working tree; commit or stash them so HEAD is checked"
else
  run_check plan-test-lanes "scripts/plan-test-lanes.sh --base $base" plan_test_lanes
fi

if ((run_tests && halt)); then
  skip tests "$halt_why"
elif ((run_tests && foreign && ! snapshot)); then
  skip tests "runs the checked tree's own test code"
elif ((run_tests)); then
  npm_failed=0
  rc=0
  bash "$tools/scripts/setup-env.sh" --node --root "$tools" >"$out" 2>&1 || rc=$?
  if ((rc == 0)) && grep -q '^setup-env: lefthook install failed' "$out"; then
    cat "$out" >&2
  elif ((rc == 0)); then
    grep -E '^setup-env: (installed|lefthook )' "$out" >&2
  elif ((rc == 2 || rc == 127)); then
    skip npm-deps "could not run, exit $rc: $(tail -n 1 "$out")"
  else
    npm_failed=1
    fail_check npm-deps "$rc" "bash scripts/setup-env.sh --node"
  fi
  affected() {
    local rc=0 node_rc=0 s pkg ex t n=0 missing='' now
    local -a pkgs=() exclusions=() node=() unrun=() left=()
    local -A pkg_suites=()
    leave() {
      left+=("$1")
      echo "SKIP $1 (past the ${budget}s budget, left to CI)"
    }
    env -u CHECK_DATA_ROOT PLUGIN_TEST_SHARE_WARN_ONLY=1 PLUGIN_TEST_DEADLINE="$deadline" PLUGIN_TEST_LEFT_FILE="$out.left" \
      "$tools/scripts/affected-tests.sh" --run --jobs "$jobs" --budget "$budget" --base "$base" --write-not-run "$out.not-run" || rc=$?
    if [[ -s "$out.left" ]]; then
      while IFS= read -r s; do leave "$s"; done <"$out.left"
    fi
    if ((rc == 0 && ${#left[@]})); then
      echo "${#left[@]} selected suite(s) left to CI, past the ${budget}s budget"
      return 2
    fi
    ((rc == 3)) || return "$rc"
    # shellcheck source=lib/read-list.sh
    . "$tools/scripts/lib/read-list.sh" &&
      read_list::into pkgs "$tools/scripts/outside-node-packages.txt" --comments inline &&
      read_list::into exclusions "$tools/scripts/outside-node-exclusions.txt" --comments inline || return 2
    while IFS= read -r s; do
      [[ -n "$s" ]] || continue
      n=$((n + 1))
      for ex in ${exclusions[@]+"${exclusions[@]}"}; do
        [[ "$s" == "$ex"* ]] && continue 2
      done
      for pkg in ${pkgs[@]+"${pkgs[@]}"}; do
        if [[ "$s" == "$pkg"/* ]]; then
          node+=("$s")
          pkg_suites[$pkg]+="$s"$'\n'
          continue 2
        fi
      done
      case "$s" in
        *.test.js | *.test.mjs) [[ -f "${s%.test.*}.test.sh" ]] && continue ;;
        *) ;;
      esac
      unrun+=("$s")
    done <"$out.not-run"
    if ((n == 0)); then
      echo "affected-tests exited 3 but named no unrun suite"
      return 2
    fi
    if ((${#node[@]})); then
      for t in npm jq; do
        command -v "$t" >/dev/null 2>&1 || missing+="${missing:+, }$t"
      done
    fi
    if [[ -n "$missing" ]]; then
      unrun+=("${node[@]}")
    else
      for pkg in ${pkgs[@]+"${pkgs[@]}"}; do
        [[ -n "${pkg_suites[$pkg]-}" ]] || continue
        printf -v now '%(%s)T' -1
        if ((now >= deadline)); then
          while IFS= read -r s; do leave "$s"; done <<<"${pkg_suites[$pkg]%$'\n'}"
          continue
        fi
        printf '%s' "${pkg_suites[$pkg]}" >"$out.node" || return 2
        rc=0
        bash "$tools/scripts/run-outside-node-suites.sh" --paths "$out.node" || rc=$?
        ((rc == 0 || node_rc == 1)) || node_rc=$rc
      done
    fi
    local summary=''
    ((${#left[@]} == 0)) || summary="${#left[@]} selected suite(s) left to CI, past the ${budget}s budget"
    if ((${#unrun[@]})); then
      printf 'not run here: %s\n' "${unrun[@]}"
      summary+="${summary:+; }${#unrun[@]} selected suite(s) not run here, left to their own CI lanes${missing:+ ($missing not installed)}"
    fi
    [[ -z "$summary" ]] || echo "$summary"
    ((node_rc == 0)) || return "$node_rc"
    [[ -z "$summary" ]] || return 2
  }
  if ((npm_failed)); then
    skip tests "npm dependencies did not install"
  else
    run_check tests "scripts/affected-tests.sh --run --jobs $jobs --budget $budget --base $base" affected
  fi
fi

for s in ${skipped[@]+"${skipped[@]}"}; do echo "check-affected: SKIP $s" >&2; done
for s in ${ci_only[@]+"${ci_only[@]}"}; do echo "check-affected: CI only: $s" >&2; done
if [[ -f "$gates_file" ]]; then
  while read -r gate kind reason; do
    [[ "$kind" == ci-only ]] && echo "check-affected: CI only: $gate ($reason)" >&2
  done < <(grep -v '^[[:space:]]*\(#\|$\)' "$gates_file")
else
  echo "check-affected: SKIP the CI-only list ($gates_file is missing)" >&2
fi
if ((${#failed[@]})); then
  cat "$out.failures" >&2
  printf '\ncheck-affected: %d failed (%s), %d passed, %d skipped. Diff: %s..HEAD\n' \
    "${#failed[@]}" "${failed[*]}" "${#passed[@]}" "${#skipped[@]}" "$merge_base" >&2
  exit 1
fi
printf 'check-affected: %d passed, %d skipped over %d changed files since %s\n' \
  "${#passed[@]}" "${#skipped[@]}" "${#changed[@]}" "$merge_base"
