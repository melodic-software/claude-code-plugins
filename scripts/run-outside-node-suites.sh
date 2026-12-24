#!/usr/bin/env bash
# shellcheck disable=SC2310 # false-positive: every function here answers through its return code; callers branch on it
set -euo pipefail
shopt -s inherit_errexit

cd "$(dirname "${BASH_SOURCE[0]}")/.." || exit 2
# shellcheck source=lib/test-git-env.sh
. scripts/lib/test-git-env.sh
# shellcheck source=lib/read-list.sh
. scripts/lib/read-list.sh || exit 2

PACKAGES_FILE="scripts/outside-node-packages.txt"
EXCLUSIONS_FILE="scripts/outside-node-exclusions.txt"
SUBPROJECTS_FILE="scripts/node-subprojects.txt"
paths_file=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    --paths)
      paths_file="${2:?usage: run-outside-node-suites.sh [--paths FILE]}"
      shift 2
      ;;
    *)
      echo "usage: scripts/run-outside-node-suites.sh [--paths FILE]" >&2
      exit 2
      ;;
  esac
done

packages=() exclusions=() subprojects=() subproject_owners=()
read_list::into packages "$PACKAGES_FILE" --comments inline || exit 2
read_list::into exclusions "$EXCLUSIONS_FILE" --comments inline || exit 2
read_list::into subprojects "$SUBPROJECTS_FILE" --comments inline || exit 2
for row in ${subprojects[@]+"${subprojects[@]}"}; do
  owner=""
  read -r _ owner _ <<<"$row"
  [[ -n "$owner" ]] || {
    echo "outside-node: $SUBPROJECTS_FILE row has no owner directory: $row" >&2
    exit 2
  }
  subproject_owners+=("$owner")
done

under_prefix() {
  local path="$1" prefix
  shift
  for prefix in "$@"; do
    [[ "$path" == "$prefix"* ]] && return 0
  done
  return 1
}

package_of() {
  local path="$1" pkg
  for pkg in "${packages[@]}"; do
    [[ "$path" == "$pkg" || "$path" == "$pkg"/* ]] && {
      printf '%s\n' "$pkg"
      return 0
    }
  done
  return 1
}

run_package() {
  local pkg="$1" test_cmd run_dir="$1"
  if ((assembled_active)) && [[ "$pkg" == plugins/* ]]; then
    run_dir="$assembled_root/$pkg"
    if [[ ! -d "$run_dir" ]]; then
      echo "outside-node: assembled package missing: $run_dir" >&2
      return 1
    fi
  fi
  if [[ ! -f "$run_dir/package.json" ]]; then
    echo "outside-node: $run_dir has no package.json" >&2
    return 1
  fi
  test_cmd="$(jq -r '.scripts.test // empty' "$run_dir/package.json")"
  if [[ -z "$test_cmd" ]]; then
    echo "outside-node: $run_dir/package.json has no scripts.test; refusing to guess a runner" >&2
    return 1
  fi
  install_locked_deps "$run_dir" || return 1
  echo "outside-node: npm test in $run_dir ($test_cmd)"
  (test_git_env::isolate "$git_config" && cd "$run_dir" && npm test)
}

install_locked_deps() {
  local dep dir
  while IFS= read -r dep; do
    [[ -n "$dep" ]] || continue
    dir="$(cd "$1/$dep" && pwd)" || return 1
    [[ -f "$dir/package-lock.json" && -z "${installed[$dir]:-}" ]] || continue
    installed["$dir"]=1
    echo "outside-node: npm ci in $dir, a file: dependency of $1"
    npm ci --ignore-scripts --prefix "$dir" || return 1
  done < <(jq -r '[.dependencies, .devDependencies] | map(. // {}) | add | to_entries[]
      | select(.value | startswith("file:")) | .value | ltrimstr("file:")' "$1/package.json" | tr -d '\r')
}

git_config=$(mktemp)
trap 'rm -f "$git_config"' EXIT
declare -A selected=() installed=()
failed=0

if [[ -z "$paths_file" ]]; then
  for pkg in "${packages[@]}"; do
    selected["$pkg"]=1
  done
else
  [[ -f "$paths_file" ]] || {
    echo "outside-node: paths file not found: $paths_file" >&2
    exit 2
  }
  while IFS= read -r path || [[ -n "$path" ]]; do
    [[ -n "$path" ]] || continue
    if under_prefix "$path" "${exclusions[@]}"; then
      echo "EXCLUDED: $path (eval fixture, not a suite; scripts/outside-node-exclusions.txt)"
      continue
    fi
    if pkg="$(package_of "$path")"; then
      selected["$pkg"]=1
      continue
    fi
    case "$path" in
      *.Tests.ps1)
        echo "PESER: $path is run by the test-windows Pester lane"
        continue
        ;;
      *.test.js | *.test.mjs | *.test.cjs) sh_wrapper="${path%.test.*}.test.sh" ;;
      *) sh_wrapper="" ;;
    esac
    if under_prefix "$path" ${subproject_owners[@]+"${subproject_owners[@]}"}; then
      echo "OWNED: $path is run by its sub-project CI step"
      continue
    fi
    if [[ -n "$sh_wrapper" && -f "$sh_wrapper" ]]; then
      echo "OWNED: $path is run through $sh_wrapper"
      continue
    fi
    echo "outside-node: no package test command for $path" >&2
    failed=1
  done <"$paths_file"
fi

assembled_active=0
assembled_root=".dist/test-root"
if [[ -f scripts/ensure-assembled-plugins.sh ]]; then
  assembled_rc=0
  bash scripts/ensure-assembled-plugins.sh --should-use || assembled_rc=$?
  case "$assembled_rc" in
    0)
      assembled_active=1
      assembled_root="$(bash scripts/ensure-assembled-plugins.sh --print-root)"
      selected_plugin_pkgs=()
      for pkg in "${packages[@]}"; do
        [[ -n "${selected[$pkg]:-}" && "$pkg" == plugins/* && ! -d "$assembled_root/$pkg" ]] && selected_plugin_pkgs+=("$pkg")
      done
      if ((${#selected_plugin_pkgs[@]} > 0)); then
        bash scripts/ensure-assembled-plugins.sh --from-args "${selected_plugin_pkgs[@]}" >&2 || exit 2
      fi
      ;;
    1) assembled_active=0 ;;
    *) exit 2 ;;
  esac
fi

for pkg in "${packages[@]}"; do
  [[ -n "${selected[$pkg]:-}" ]] || continue
  run_package "$pkg" || failed=1
done

((failed == 0)) || exit 1
echo "outside-node: done"
