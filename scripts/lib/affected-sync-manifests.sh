# shellcheck shell=bash
declare -a SCOPE_GLOBS SCOPE_SUITES
AFFECTED_SYNC_LIB_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=plugin-bundle-manifests.sh
. "$AFFECTED_SYNC_LIB_DIR/plugin-bundle-manifests.sh"

register_sync_block() {
  local script="$1" src="$2" patterns="$3" pattern match plugin_dir
  local -a expanded=()
  if [[ -z "$src" ]]; then
    echo "error: $script --print-manifest declared copies but no src= — the shared-lib derivation cannot read it." >&2
    echo "       Teach scripts/affected-tests.sh the new manifest shape; do not hardcode a copy list." >&2
    exit 2
  fi
  if [[ "$src" == .shared-files/* ]]; then
    local input
    for input in shared-files.json shared-files.mjs package.json; do
      SYNC_SCRIPT_SRC["$input"]+="$src"$'\n'
    done
  fi
  SYNC_SCRIPT_SRC["$script"]+="$src"$'\n'
  if [[ -z "$patterns" ]]; then
    SYNC_SRC_COPIES["$src"]="${SYNC_SRC_COPIES[$src]:-}"
    return 0
  fi
  while IFS= read -r pattern; do
    [[ -n "$pattern" ]] || continue
    if [[ -e "$pattern" ]]; then
      expanded+=("$pattern")
      continue
    fi
    if [[ "$script" == "scripts/assemble-plugins.sh" && "$pattern" != *[\*\?\[]* && "$pattern" == plugins/*/* ]]; then
      plugin_dir="${pattern#plugins/}"
      plugin_dir="plugins/${plugin_dir%%/*}"
      [[ -d "$plugin_dir" ]] && expanded+=("$pattern")
      continue
    fi
    for match in $pattern; do
      [[ -e "$match" ]] && expanded+=("$match")
    done
  done <<<"$patterns"
  if [[ ${#expanded[@]} -eq 0 ]]; then
    echo "error: $script yielded ZERO copy paths for $src." >&2
    echo "       An empty derivation is the hardcoded-list failure mode one level up: it would" >&2
    echo "       silently stop fanning a shared-lib change out to its carrying plugins." >&2
    exit 2
  fi
  local cur="${SYNC_SRC_COPIES[$src]:-}" item
  for item in "${expanded[@]}"; do
    [[ -n "$item" ]] || continue
    case $'\n'"$cur" in
      *$'\n'"$item"$'\n'*) ;;
      *) cur+="$item"$'\n' ;;
    esac
  done
  SYNC_SRC_COPIES["$src"]="$cur"
}

build_sync_map() {
  local work_dir="$1" script line kind value rc errfile outfile i
  local -a block_src=() block_patterns=() manifest_scripts=()
  outfile="$work_dir/print-manifest.out"
  errfile="$work_dir/print-manifest.err"
  for script in scripts/sync-*.sh; do
    [[ -f "$script" && "$script" != *.test.sh ]] || continue
    manifest_scripts+=("$script")
  done
  if [[ -f scripts/assemble-plugins.sh ]] && { plugin_bundle_manifests::exists || [[ -f scripts/shared-copies.txt ]]; }; then
    manifest_scripts+=(scripts/assemble-plugins.sh)
  fi
  for script in "${manifest_scripts[@]}"; do
    rc=0
    bash "$script" --print-manifest >"$outfile" 2>"$errfile" || rc=$?

    block_src=()
    block_patterns=()
    while IFS= read -r line || [[ -n "$line" ]]; do
      kind="${line%%$'\t'*}"
      if [[ "$kind" == "$line" ]]; then
        value=""
      else
        value="${line#*$'\t'}"
      fi
      case "$kind" in
        alias)
          local pin=shared-files.json
          SYNC_SRC_COPIES["$pin"]+="$value"$'\n'
          ;;
        src)
          block_src+=("$value")
          block_patterns+=("")
          ;;
        part-of)
          if [[ ${#block_src[@]} -eq 0 || -z "$value" ]]; then
            echo "error: $script --print-manifest gave a part-of row without a source or owner." >&2
            exit 2
          fi
          SYNC_SCRIPT_SRC["${block_src[-1]}"]+="$value"$'\n'
          ;;
        copy)
          if [[ ${#block_src[@]} -eq 0 ]]; then
            block_src+=("")
            block_patterns+=("")
          fi
          i=$((${#block_src[@]} - 1))
          block_patterns[i]+="$value"$'\n'
          ;;
        *) ;;
      esac
    done <"$outfile"

    if ((rc != 0)); then
      if [[ ! -s "$outfile" ]] && grep -q '^usage:' "$errfile"; then
        continue
      fi
      echo "error: $script --print-manifest failed (exit $rc)." >&2
      cat "$errfile" >&2
      exit 2
    fi

    for i in "${!block_src[@]}"; do
      register_sync_block "$script" "${block_src[i]}" "${block_patterns[i]}"
    done
  done
  if [[ ${#SYNC_SCRIPT_SRC[@]} -eq 0 ]]; then
    echo "error: no scripts/sync-*.sh or scripts/assemble-plugins.sh manifests found — shared-lib fan-out would be silently empty." >&2
    exit 2
  fi
}

sync_manifest_destinations() {
  printf '%s' ${SYNC_SRC_COPIES[@]+"${SYNC_SRC_COPIES[@]}"}
}

select_scoped_batch() {
  local i glob suite
  ((${#SCOPE_GLOBS[@]} > 0 && $# > 0)) || return 0
  while IFS=$'\t' read -r suite glob; do
    [[ -n "$suite" ]] || continue
    add_suite "$suite" "test-scope $glob" || true
  done < <(
    awk -F'\t' -f "$AFFECTED_SYNC_LIB_DIR/affected-scope-batch.awk" \
      <(for i in "${!SCOPE_GLOBS[@]}"; do printf '%s\t%s\n' "${SCOPE_SUITES[i]}" "${SCOPE_GLOBS[i]}"; done) \
      <(printf '%s\n' "$@")
  )
}

select_scoped_with_sync() {
  local seed="$1" callback="$2" line copy
  local -a paths=("$seed")
  while IFS= read -r copy; do
    [[ -n "$copy" ]] && paths+=("$copy")
  done <<<"${SYNC_SRC_COPIES[$seed]:-}"
  while IFS= read -r line; do
    [[ -n "$line" ]] || continue
    paths+=("$line")
    while IFS= read -r copy; do
      [[ -n "$copy" ]] && paths+=("$copy")
    done <<<"${SYNC_SRC_COPIES[$line]:-}"
  done <<<"${SYNC_SCRIPT_SRC[$seed]:-}"
  if ((${#paths[@]} <= 8)); then
    for copy in "${paths[@]}"; do
      "$callback" "$copy"
    done
    return 0
  fi
  select_scoped_batch "${paths[@]}"
}
