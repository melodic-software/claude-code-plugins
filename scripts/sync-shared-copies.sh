#!/usr/bin/env bash
set -euo pipefail

script_dir="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd -P)"
outside=1
if own="$(env -u GIT_DIR -u GIT_WORK_TREE git -C "$script_dir/.." rev-parse --show-toplevel 2>/dev/null)" &&
  [[ "$(cd "$own" && pwd -P)/scripts" == "$script_dir" ]]; then
  cd "$own"
  outside=0
elif root="$(git rev-parse --show-toplevel 2>/dev/null)"; then
  cd "$root"
else
  cd "$script_dir/.."
fi
# shellcheck source=lib/gate-entry.sh
. "$script_dir/lib/gate-entry.sh" || exit 2
# shellcheck source=lib/changelog-fragments.sh
. "$script_dir/lib/changelog-fragments.sh" || exit 2
# shellcheck source=lib/read-list.sh
. "$script_dir/lib/read-list.sh" || exit 2

registry="scripts/shared-copies.txt"
parts_registry="scripts/shared-copy-parts.txt"
cluster_registry="scripts/cross-plugin-source-registry.txt"
begin_marker="# BEGIN GENERATED: scripts/sync-shared-copies.sh"
end_marker="# END GENERATED: scripts/sync-shared-copies.sh"
self="scripts/sync-shared-copies.sh"

srcs=()
declare -A copies_of=()
declare -A src_of=()
declare -A parts_of=()
declare -A entry_of=()
rows=()

inside_root() {
  local part prefix="" parts
  [[ "$1" != /* && "/$1/" != */../* && "/$1/" != */./* ]] || return 1
  IFS=/ read -ra parts <<<"$1"
  for part in "${parts[@]}"; do
    prefix+="${prefix:+/}$part"
    [[ ! -L "$prefix" ]] || return 1
  done
}

require_registry_file() {
  # shellcheck disable=SC2310  # the non-zero return IS the answer
  if ! inside_root "$1" || [[ ! -f "$1" ]]; then
    echo "error: $1 is not a regular file inside the checkout (no symbolic link)." >&2
    exit 2
  fi
}

require_paths_inside() {
  local list="$1" path
  shift
  for path in "$@"; do
    # shellcheck disable=SC2310  # the non-zero return IS the answer
    if ! inside_root "$path"; then
      echo "error: $list: $path is not a path inside the checkout (relative, no . or .. segment, no symbolic link)." >&2
      exit 2
    fi
  done
}

read_rows() {
  local list="$1" want="$2" row first second extra
  require_registry_file "$list"
  # shellcheck disable=SC2310  # the non-zero return IS the answer
  read_list::into rows "$list" --comments inline || exit 2
  for row in ${rows[@]+"${rows[@]}"}; do
    read -r first second extra <<<"$row" || true
    if [[ -z "$second" || -n "$extra" ]]; then
      echo "error: $list: want '$want', got: $row" >&2
      exit 2
    fi
    require_paths_inside "$list" "$first" "$second"
  done
}

load_parts() {
  local row src part
  [[ -e "$parts_registry" || -L "$parts_registry" ]] || return 0
  read_rows "$parts_registry" '<canonical> <part>'
  for row in ${rows[@]+"${rows[@]}"}; do
    read -r src part <<<"$row"
    if [[ "${part%/*}" != "${src%/*}" ]]; then
      echo "error: $parts_registry: part $part is not in the folder of $src, so a copy could not import it. Move the part beside $src." >&2
      exit 2
    fi
    if [[ ! -f "$part" ]]; then
      echo "error: $parts_registry: part $part does not exist. Restore the file, or delete its row if $src no longer imports it." >&2
      exit 2
    fi
    if [[ -n "${entry_of[$part]:-}" ]]; then
      echo "error: $parts_registry: part $part has two rows. Keep one; if two canonicals import it, delete both and register its copies in $registry." >&2
      exit 2
    fi
    entry_of["$part"]="$src"
    parts_of["$src"]+="$part"$'\n'
  done
  for src in "${!parts_of[@]}"; do
    if [[ -n "${entry_of[$src]:-}" ]]; then
      echo "error: $parts_registry: $src is itself a part, so its own parts would not be copied. List them as parts of ${entry_of[$src]}." >&2
      exit 2
    fi
  done
}

register_copy() {
  local src="$1" copy="$2" line="$3"
  require_paths_inside "$registry" "$src" "$copy"
  if [[ ! -f "$src" ]]; then
    echo "error: $registry: canonical $src does not exist." >&2
    exit 2
  fi
  if [[ "$copy" != plugins/?*/?* ]]; then
    echo "error: $registry: copy $copy is not inside a plugin (plugins/<name>/...)." >&2
    exit 2
  fi
  if [[ -n "${src_of[$copy]:-}" || -n "${copies_of[$copy]+set}" || -n "${src_of[$src]:-}" ]]; then
    echo "error: $registry: a path is registered twice, or as both a canonical and a copy: $line. Keep one row for each copy; $parts_registry already registers the copies of a part." >&2
    exit 2
  fi
  src_of["$copy"]="$src"
  [[ -n "${copies_of[$src]+set}" ]] || srcs+=("$src")
  copies_of["$src"]+="$copy"$'\n'
}

load_registry() {
  local line src copy part
  load_parts
  read_rows "$registry" '<canonical> <copy>'
  for line in ${rows[@]+"${rows[@]}"}; do
    read -r src copy <<<"$line"
    register_copy "$src" "$copy" "$line"
    while IFS= read -r part; do
      [[ -z "$part" ]] || register_copy "$part" "${copy%/*}/${part##*/}" "$line (part $part)"
    done <<<"${parts_of[$src]:-}"
  done
  for src in "${!parts_of[@]}"; do
    if [[ -z "${copies_of[$src]+set}" ]]; then
      echo "error: $parts_registry: $src has no copy in $registry. Delete its rows." >&2
      exit 2
    fi
  done
}

render() {
  local src="$1" prefix first="" close=""
  case "$src" in
    *.json)
      cat "$src"
      return 0
      ;;
    *.css)
      printf '/* GENERATED from %s by %s. Do not edit this copy:\n' "$src" "$self"
      printf '   edit the canonical source, then rerun the script. */\n'
      cat "$src"
      return 0
      ;;
    *.mjs | *.cjs | *.js | *.ts) prefix='//' ;;
    *.sh | *.bash | *.py | *.ps1 | *.psm1 | *.awk | *.jq | *.env | *.yaml | *.yml) prefix='#' ;;
    *.html)
      IFS= read -r first <"$src" || true
      shopt -s nocasematch
      if [[ "$first" == '<!doctype '* ]]; then
        printf '%s\n' "$first"
        close=1
      fi
      shopt -u nocasematch
      printf '<!-- GENERATED from %s by %s. Do not edit this copy:\n' "$src" "$self"
      printf 'edit the canonical source, then rerun the script. -->\n'
      if [[ -n "$close" ]]; then
        tail -n +2 "$src"
      else
        cat "$src"
      fi
      return 0
      ;;
    *.md)
      IFS= read -r first <"$src" || true
      if [[ "$first" == '---' ]]; then
        close="$(awk 'NR > 1 && /^---$/ { print NR; exit }' "$src")"
      fi
      if [[ -n "$close" ]]; then
        head -n "$close" "$src"
        printf '\n'
      fi
      printf '<!-- GENERATED from %s by %s. Do not edit this copy:\n' "$src" "$self"
      printf 'edit the canonical source, then rerun the script. -->\n'
      if [[ -n "$close" ]]; then
        tail -n +"$((close + 1))" "$src"
      else
        printf '\n'
        cat "$src"
      fi
      return 0
      ;;
    *)
      echo "error: no comment syntax known for $src; teach $self its extension." >&2
      return 2
      ;;
  esac
  IFS= read -r first <"$src" || true
  if [[ "$first" == '#!'* ]]; then
    printf '%s\n' "$first"
  fi
  printf '%s GENERATED from %s by %s. Do not edit this copy:\n' "$prefix" "$src" "$self"
  printf '%s edit the canonical source, then rerun the script.\n' "$prefix"
  if [[ "$first" == '#!'* ]]; then
    tail -n +2 "$src"
  else
    cat "$src"
  fi
}

rendered="$(mktemp)"
reg_section="$(mktemp)"
reg_full="$(mktemp)"
diff_list="$(mktemp)"
trap 'rm -f "$rendered" "$reg_section" "$reg_full" "$diff_list"' EXIT
each_copy() {
  local fn="$1" src copy
  for src in "${srcs[@]}"; do
    render "$src" >"$rendered"
    while IFS= read -r copy; do
      [[ -z "$copy" ]] || "$fn" "$src" "$copy" "$rendered"
    done <<<"${copies_of[$src]}"
  done
}

write_copy() {
  local src="$1" copy="$2" rendered="$3"
  if [[ ! -e "$copy" ]]; then
    mkdir -p "${copy%/*}"
    cp "$src" "$copy"
  fi
  if ! cmp -s "$rendered" "$copy"; then
    cat "$rendered" >"$copy"
    echo "generated: $copy"
  fi
  if [[ -x "$src" && ! -x "$copy" ]]; then
    chmod +x "$copy"
    echo "generated: $copy (executable bit)"
  elif [[ ! -x "$src" && -x "$copy" ]]; then
    chmod -x "$copy"
    echo "generated: $copy (executable bit)"
  fi
}

same_content() {
  local hashes first
  hashes="$(git hash-object --no-filters -- "$@" 2>/dev/null)" || return 1
  first="${hashes%%$'\n'*}"
  hashes="${hashes//"$first"/}"
  [[ -z "${hashes//$'\n'/}" ]]
}

drifted=0
hashed_src=""
copies_match=0
check_copy() {
  local src="$1" copy="$2" rendered="$3" copies=()
  if [[ "$src" != "$hashed_src" ]]; then
    hashed_src="$src"
    copies_match=0
    mapfile -t copies <<<"${copies_of[$src]%$'\n'}"
    # shellcheck disable=SC2310  # the non-zero return IS the answer
    if same_content "$rendered" "${copies[@]}"; then copies_match=1; fi
  fi
  if ((! copies_match)) && ! cmp -s "$rendered" "$copy"; then
    echo "DRIFT: $copy differs from the copy $src generates" >&2
    drifted=1
  fi
  if [[ -x "$src" && ! -x "$copy" ]] || [[ ! -x "$src" && -x "$copy" ]]; then
    echo "DRIFT: $copy has a different executable bit than $src" >&2
    drifted=1
  fi
}

only_copies_of() {
  local rel="$1" src="$2" p
  for p in plugins/*/"$rel"; do
    [[ -e "$p" ]] || continue
    [[ "${src_of[$p]:-}" == "$src" ]] || return 1
  done
}

build_registry_section() {
  local out_file="$1" src copy rel
  local -A rel_canon=() src_rel_count=() src_rel_copies=()
  local -a src_rels=() members=() rel_copies=()

  for src in "${srcs[@]}"; do
    while IFS= read -r copy; do
      [[ -n "$copy" ]] || continue
      rel="${copy#plugins/}"
      rel="${rel#*/}"
      if [[ -z "${rel_canon[$rel]:-}" ]]; then
        rel_canon["$rel"]="$src"
      elif [[ "${rel_canon[$rel]}" != "$src" ]]; then
        rel_canon["$rel"]="__CONFLICT__"
      fi
    done <<<"${copies_of[$src]}"
  done

  {
    printf '%s\n' "$begin_marker"
    printf '# Derived from %s and %s by %s.\n' "$registry" "$parts_registry" "$self"
    printf '# Do not edit manually between these markers.\n'
    for src in "${srcs[@]}"; do
      src_rels=()
      src_rel_count=()
      src_rel_copies=()
      while IFS= read -r copy; do
        [[ -n "$copy" ]] || continue
        rel="${copy#plugins/}"
        rel="${rel#*/}"
        if [[ -z "${src_rel_count[$rel]:-}" ]]; then
          src_rels+=("$rel")
          src_rel_copies["$rel"]="$copy"
          src_rel_count["$rel"]=1
        else
          src_rel_copies["$rel"]+=$'\n'"$copy"
          src_rel_count["$rel"]=$((src_rel_count["$rel"] + 1))
        fi
      done <<<"${copies_of[$src]}"

      members=()
      for rel in "${src_rels[@]}"; do
        # shellcheck disable=SC2310  # false-positive: the return value is the answer, so set -e must not act on it
        if ((src_rel_count["$rel"] < 2)) || ! only_copies_of "$rel" "$src"; then
          mapfile -t rel_copies <<<"${src_rel_copies[$rel]}"
          members+=("${rel_copies[@]}")
          continue
        fi
        members+=("plugins/*/$rel")
        [[ "${rel_canon[$rel]}" != "__CONFLICT__" ]] || continue
        case "${rel##*/}" in
          SKILL.md | README.md | plugin.json | CHANGELOG.md | evals.json | hooks.json | .gitignore) ;;
          *)
            printf '# Dedicated check: %s --check. Canonical: %s.\n%s\n' "$self" "$src" "$rel"
            ;;
        esac
      done
      if ((${#members[@]} > 0)); then
        printf '# Dedicated check: %s --check.\n%s -> %s\n' "$self" "$src" "${members[*]}"
      fi
    done
    printf '%s\n' "$end_marker"
  } >"$out_file"
}

render_full_registry() {
  local section_file="$1" out_file="$2"
  awk -v begin="$begin_marker" -v end="$end_marker" -v sec="$section_file" '
    function append_sec(   line) {
      while ((getline line < sec) > 0) print line
      close(sec)
    }
    BEGIN {
      begin_count = 0
      end_count = 0
      order_bad = 0
      aborted = 0
      while ((getline line < ARGV[1]) > 0) {
        sub(/\r$/, "", line)
        if (line == begin) {
          begin_count++
        } else if (line == end) {
          end_count++
          if (begin_count < end_count) order_bad = 1
        }
      }
      close(ARGV[1])
      if (begin_count != end_count || begin_count > 1 || order_bad) {
        aborted = 1
        printf "error: incomplete or malformed generated markers in %s\n", ARGV[1] > "/dev/stderr"
        exit 2
      }
      marked = (begin_count == 1)
      in_gen = 0
      dropping = 0
      comment_buf = ""
      out_count = 0
    }
    {
      sub(/\r$/, "")
      if (marked) {
        if ($0 == begin) {
          append_sec()
          in_gen = 1
          next
        }
        if (in_gen) {
          if ($0 == end) in_gen = 0
          next
        }
        print $0
        next
      }
      if ($0 ~ /^[[:space:]]*#/) {
        dropping = 0
        comment_buf = comment_buf $0 "\n"
        next
      }
      if ($0 ~ /^[[:space:]]*$/) {
        dropping = 0
        if (comment_buf != "") {
          out_lines[++out_count] = comment_buf
          comment_buf = ""
        } else if (out_count > 0 && out_lines[out_count] != "") {
          out_lines[++out_count] = ""
        }
        next
      }
      if (dropping) next
      if (comment_buf ~ /Dedicated check:[[:space:]]*scripts\/sync-shared-copies\.sh/) {
        comment_buf = ""
        dropping = 1
        next
      }
      if (comment_buf != "") {
        out_lines[++out_count] = comment_buf
        comment_buf = ""
      }
      out_lines[++out_count] = $0
    }
    END {
      if (aborted) exit 2
      if (marked) exit 0
      if (comment_buf != "" && comment_buf !~ /Dedicated check:[[:space:]]*scripts\/sync-shared-copies\.sh/) {
        out_lines[++out_count] = comment_buf
      }
      while (out_count > 0 && out_lines[out_count] == "") out_count--
      for (i = 1; i <= out_count; i++) {
        line = out_lines[i]
        sub(/\n$/, "", line)
        print line
      }
      if (out_count > 0) print ""
      append_sec()
    }
  ' "$cluster_registry" >"$out_file"
}

sync_cluster_registry() {
  local mode="$1"
  [[ -e "$cluster_registry" || -L "$cluster_registry" ]] || return 0
  require_registry_file "$cluster_registry"
  build_registry_section "$reg_section"
  render_full_registry "$reg_section" "$reg_full"
  ! cmp -s "$reg_full" "$cluster_registry" || return 0
  if [[ "$mode" == sync ]]; then
    cat "$reg_full" >"$cluster_registry"
    echo "generated: $cluster_registry"
  else
    echo "DRIFT: $cluster_registry differs from generated section for $registry" >&2
    drifted=1
  fi
}

fragment_hint() {
  local targets="" src copy plugin names="" exact=1
  for src in "${stale_srcs[@]}"; do
    targets+=" --carriers-of $src"
    names+="${names:+, }\`$(basename "$src")\`"
    while IFS= read -r copy; do
      [[ -n "$copy" ]] || continue
      plugin="${copy#plugins/}"
      plugin="${plugin%%/*}"
      [[ -z "${stale_seen[$plugin]:-}" ]] || continue
      # shellcheck disable=SC2310  # the non-zero return IS the answer; check_bump already read the list
      changelog_fragments::in_mode "$plugin" || continue
      exact=0
    done <<<"${copies_of[$src]}"
  done
  ((exact)) || targets=" ${stale_plugins[*]}"
  echo "Add a patch fragment for every carrying plugin in fragment mode; the release pull request bumps its version (ADR 0048). One command covers them all:" >&2
  echo "  scripts/new-changelog-fragment.sh --stdin$targets patch <<'EOF'" >&2
  printf '### Changed\n\n- Shared %s synced where this plugin carries it (<link to the change>).\nEOF\n' "$names" >&2
}

check_bump() {
  local base="$1" src copy rest plugin manifest base_version head_version stale=0 changed=0 src_changed rc mb path listed=1
  local -a stale_plugins=() stale_srcs=()
  local -A stale_seen=() src_seen=() diffed=()
  gate_entry::require_base "$base" "error: base ref $base does not resolve to a commit."
  if ! mb="$(git merge-base "$base" HEAD)"; then
    echo "error: 'git merge-base $base HEAD' failed (no common ancestor, or history not fetched deeply enough); refusing to pass without checking." >&2
    exit 2
  fi
  git diff --name-only -z --no-renames "$mb" -- >"$diff_list" 2>/dev/null || listed=0
  while IFS= read -r -d '' path; do
    diffed["$path"]=1
  done <"$diff_list"
  for src in "${srcs[@]}"; do
    src_changed=0
    while IFS= read -r copy; do
      [[ -n "$copy" ]] || continue
      if ((listed)) && [[ "$src$copy" != *//* && -z "${diffed[$src]:-}${diffed[$copy]:-}" ]]; then continue; fi
      git diff --quiet "$mb" -- "$src" "$copy" && continue
      src_changed=1
      rest="${copy#plugins/}"
      plugin="${rest%%/*}"
      rest="${rest#*/}"
      manifest="plugins/$plugin/.claude-plugin/plugin.json"
      base_version=$(git show "$mb:$manifest" 2>/dev/null | jq -r '.version // empty' || true)
      [[ -n "$base_version" ]] || continue
      head_version=$(jq -r '.version // empty' "$manifest")
      rc=0
      # shellcheck disable=SC2310  # the non-zero return IS the answer; rc 2 exits below
      changelog_fragments::bump_delivered "$mb" "$plugin" "$base_version" "$head_version" || rc=$?
      ((rc < 2)) || exit 2
      if ((rc == 1)); then
        # shellcheck disable=SC2310  # bump_delivered already read the list; rc 2 cannot recur
        if changelog_fragments::in_mode "$plugin"; then
          echo "STALE VERSION: $src or its copy $copy changed vs $base but $plugin, in fragment mode, has no fragment for it" >&2
          [[ -n "${stale_seen[$plugin]:-}" ]] || stale_plugins+=("$plugin")
          [[ -n "${src_seen[$src]:-}" ]] || stale_srcs+=("$src")
          stale_seen["$plugin"]=1
          src_seen["$src"]=1
        else
          echo "STALE VERSION: $src or its copy $copy changed vs $base but $manifest is still $head_version" >&2
          echo "  A bump that only carries the change gets the CHANGELOG entry: Shared \`$(basename "$src")\` synced (<link to the change>); no change to this plugin's ${rest%%/*}." >&2
          stale=1
        fi
      fi
    done <<<"${copies_of[$src]}"
    changed=$((changed + src_changed))
  done
  if ((stale)); then
    echo "Bump the version of every carrying plugin so consumers receive the change." >&2
  fi
  if ((${#stale_plugins[@]})); then
    fragment_hint
  fi
  if ((stale || ${#stale_plugins[@]})); then
    exit 1
  fi
  if ((changed)); then
    echo "$changed canonical source(s) or their copies changed vs $base; every carrying plugin bumped its version."
  else
    echo "No canonical source or copy changed vs $base; no version bumps required."
  fi
}

mode="${1:-sync}"
if ((outside)) && [[ "$mode" == --check-bump ]]; then
  echo "refused: --check-bump runs only from inside the repository it syncs; this copy runs from outside it." >&2
  exit 2
fi
case "$mode" in
  sync)
    load_registry
    each_copy write_copy
    sync_cluster_registry sync
    ;;
  --check)
    load_registry
    each_copy check_copy
    sync_cluster_registry check
    if ((drifted)); then
      echo "Run $self and commit the result." >&2
      exit 1
    fi
    echo "All ${#src_of[@]} registered copies match their canonical sources."
    ;;
  --check-bump)
    base="${2:?usage: sync-shared-copies.sh --check-bump <base-ref>}"
    load_registry
    check_bump "$base"
    ;;
  --print-manifest)
    load_registry
    for src in "${srcs[@]}"; do
      printf 'src\t%s\n' "$src"
      while IFS= read -r copy; do
        [[ -z "$copy" ]] || printf 'copy\t%s\n' "$copy"
      done <<<"${copies_of[$src]}"
    done
    ;;
  *)
    echo "usage: sync-shared-copies.sh [--check | --check-bump <base-ref> | --print-manifest]" >&2
    exit 2
    ;;
esac
