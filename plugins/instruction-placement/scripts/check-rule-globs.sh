#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GLOB_TOOLS="$SCRIPT_DIR/glob-tools.sh"
DISCOVER="$SCRIPT_DIR/lib/discover.sh"
[[ -f "$DISCOVER" ]] || DISCOVER="$SCRIPT_DIR/discover.sh"
EMPTY_TREE=4b825dc642cb6eb9a060e54bf8d69288fbee4904

usage() {
  cat <<'EOF'
check-rule-globs.sh — fail when a change turns a valid .claude/rules paths: glob invalid,
or leaves a rule with front matter Claude Code ignores.

Usage:
  check-rule-globs.sh --base <ref> [--head <ref>] [--root <dir>] [--breadth-max <pct>]
  check-rule-globs.sh --staged [--root <dir>] [--breadth-max <pct>]
  check-rule-globs.sh --worktree [--root <dir>] [--breadth-max <pct>]
  check-rule-globs.sh --help

Compares `glob-tools.sh rules` on the merge base and on the head (or HEAD vs the
staged index / working tree). Fails only on patterns that are invalid on head
(zero-match, bad-bracket, over-budget) and were not already invalid on base.
Also fails, unless base had the same defect, on a rule whose front matter does
not parse or scopes with globs, applyTo, alwaysApply or path and has no paths:
Claude Code reads only paths, so such a rule loads in every session.
Skips without invoking glob-tools.sh when the diff deletes or renames no tracked
file and touches no .claude/rules/ path (or target of a symlinked rule).

Exit: 0 clean or skipped; 1 newly invalid rule glob or front matter, or runner
error; 2 usage error.
EOF
}

die() {
  printf 'ERROR: %s\n' "$1" >&2
  exit 2
}

MODE=""
BASE_REF=""
HEAD_REF="HEAD"
HEAD_GIVEN=0
ROOT="$PWD"
BREADTH_MAX=""

while [[ $# -gt 0 ]]; do
  case "$1" in
    -h | --help)
      usage
      exit 0
      ;;
    --base)
      [[ $# -lt 2 ]] && die "--base needs a ref"
      [[ -z "$MODE" ]] || die "choose only one of --base, --staged, --worktree"
      MODE="range"
      BASE_REF="$2"
      shift 2
      ;;
    --head)
      [[ $# -lt 2 ]] && die "--head needs a ref"
      HEAD_REF="$2"
      HEAD_GIVEN=1
      shift 2
      ;;
    --staged)
      [[ -z "$MODE" ]] || die "choose only one of --base, --staged, --worktree"
      MODE="staged"
      shift
      ;;
    --worktree)
      [[ -z "$MODE" ]] || die "choose only one of --base, --staged, --worktree"
      MODE="worktree"
      shift
      ;;
    --root)
      [[ $# -lt 2 ]] && die "--root needs a path"
      ROOT="$2"
      shift 2
      ;;
    --breadth-max)
      [[ $# -lt 2 ]] && die "--breadth-max needs an integer percent"
      [[ "$2" =~ ^[0-9]+$ ]] || die "--breadth-max must be an integer percent"
      BREADTH_MAX="$2"
      shift 2
      ;;
    *) die "unknown argument: $1" ;;
  esac
done

[[ -n "$MODE" ]] || {
  usage >&2
  exit 2
}
((! HEAD_GIVEN)) || [[ "$MODE" == "range" ]] || die "--head is only valid with --base"
[[ -d "$ROOT" ]] || die "--root is not a directory: $ROOT"
[[ -f "$GLOB_TOOLS" ]] || die "glob-tools.sh not found at: $GLOB_TOOLS"

ROOT="$(cd "$ROOT" && git rev-parse --show-toplevel 2>/dev/null)" || die "--root is not inside a git work tree: $ROOT"

TMP="$(mktemp -d "${TMPDIR:-/tmp}/rule-globs.XXXXXX")" || exit 1
trap 'rm -rf "$TMP"' EXIT

is_rule_path() {
  case "$1" in
    .claude | */.claude | .claude/rules | */.claude/rules | .claude/rules/* | */.claude/rules/*)
      return 0
      ;;
    *) return 1 ;;
  esac
}

is_fixture_path() {
  case "$1" in
    evals/fixtures/* | */evals/fixtures/* | tests/fixtures/* | */tests/fixtures/*)
      return 0
      ;;
    *) return 1 ;;
  esac
}

resolve_manifest_target() {
  local manifest="$1" base_dir="$2" target="$3" hops="$4" out_targets="$5"
  RESOLVED_KIND=""
  RESOLVED_PATH=""
  RESOLVED_DEPTH="$hops"

  if [[ "$target" == /* ]]; then
    RESOLVED_KIND="ext"
    RESOLVED_PATH="$target"
    return 0
  fi

  local -a raw_segs=() stack=() pending=() sym_segs=()
  local seg cur hit mode oid sym_target ext_rest i

  if [[ -n "$base_dir" && "$base_dir" != "." ]]; then
    IFS=/ read -r -a raw_segs <<<"$base_dir"
    for seg in "${raw_segs[@]+"${raw_segs[@]}"}"; do
      [[ -z "$seg" || "$seg" == "." ]] || stack+=("$seg")
    done
  fi

  IFS=/ read -r -a raw_segs <<<"$target"
  for seg in "${raw_segs[@]+"${raw_segs[@]}"}"; do
    [[ -z "$seg" || "$seg" == "." ]] || pending+=("$seg")
  done

  while ((${#pending[@]} > 0)); do
    seg="${pending[0]}"
    if ((${#pending[@]} > 1)); then
      pending=("${pending[@]:1}")
    else
      pending=()
    fi

    if [[ "$seg" == ".." ]]; then
      if ((${#stack[@]} == 0)); then
        ext_rest=".."
        for ((i = 0; i < ${#pending[@]}; i++)); do
          ext_rest+="/${pending[$i]}"
        done
        RESOLVED_KIND="ext"
        RESOLVED_PATH="$ROOT/$ext_rest"
        RESOLVED_DEPTH="$hops"
        return 0
      fi
      unset 'stack[${#stack[@]}-1]'
      stack=("${stack[@]+"${stack[@]}"}")
      continue
    fi

    stack+=("$seg")
    if ((${#pending[@]} > 0)); then
      cur="${stack[0]}"
      for ((i = 1; i < ${#stack[@]}; i++)); do
        cur+="/${stack[$i]}"
      done
      hit="$(manifest_lookup "$manifest" "$cur")"
      if [[ -n "$hit" ]]; then
        mode="${hit%%$'\t'*}"
        oid="${hit#*$'\t'}"
        [[ "$mode" == "120000" ]] || return 1
        ((hops < 32)) || return 1
        hops=$((hops + 1))
        printf '%s\n' "$cur" >>"$out_targets"
        sym_target="$(git -C "$ROOT" cat-file blob "$oid" 2>/dev/null)" || return 1
        [[ -n "$sym_target" ]] || return 1
        unset 'stack[${#stack[@]}-1]'
        stack=("${stack[@]+"${stack[@]}"}")
        if [[ "$sym_target" == /* ]]; then
          ext_rest="${sym_target%/}"
          for ((i = 0; i < ${#pending[@]}; i++)); do
            ext_rest+="/${pending[$i]}"
          done
          RESOLVED_KIND="ext"
          RESOLVED_PATH="$ext_rest"
          RESOLVED_DEPTH="$hops"
          return 0
        fi
        raw_segs=()
        sym_segs=()
        IFS=/ read -r -a raw_segs <<<"$sym_target"
        for seg in "${raw_segs[@]+"${raw_segs[@]}"}"; do
          [[ -z "$seg" || "$seg" == "." ]] || sym_segs+=("$seg")
        done
        if ((${#sym_segs[@]} > 0)); then
          pending=("${sym_segs[@]}" "${pending[@]}")
        fi
      fi
    fi
  done

  ((${#stack[@]} > 0)) || return 1
  cur="${stack[0]}"
  for ((i = 1; i < ${#stack[@]}; i++)); do
    cur+="/${stack[$i]}"
  done
  RESOLVED_KIND="repo"
  RESOLVED_PATH="$cur"
  RESOLVED_DEPTH="$hops"
  return 0
}

write_commit_manifest() {
  local sha="$1" out="$2"
  git -C "$ROOT" ls-tree -r -z "$sha" | tr '\0' '\n' | awk '
    {
      t = index($0, "\t")
      if (!t) next
      split(substr($0, 1, t - 1), m, " ")
      printf "%s\t%s\t%s\n", m[1], m[3], substr($0, t + 1)
    }
  ' >"$out"
}

write_staged_manifest() {
  local out="$1"
  git -C "$ROOT" ls-files -s -z | tr '\0' '\n' | awk '
    {
      t = index($0, "\t")
      if (!t) next
      split(substr($0, 1, t - 1), m, " ")
      printf "%s\t%s\t%s\n", m[1], m[2], substr($0, t + 1)
    }
  ' >"$out"
}

manifest_lookup() {
  awk -F'\t' -v p="$2" '$3 == p { printf "%s\t%s\n", $1, $2; exit }' "$1"
}

manifest_has_prefix() {
  awk -F'\t' -v pre="$2/" 'index($3, pre) == 1 { found = 1; exit } END { exit !found }' "$1"
}

manifest_list_prefix() {
  awk -F'\t' -v pre="$2/" 'index($3, pre) == 1 { printf "%s\t%s\t%s\n", $1, $2, substr($3, length(pre) + 1) }' "$1"
}

resolve_fs_realpath() {
  local p="$1" dir base target hops=0
  [[ -n "$p" && -e "$p" ]] || {
    printf '%s' "$p"
    return 0
  }
  case "$p" in
    */*) dir="${p%/*}" ;;
    *) dir=. ;;
  esac
  dir="$(CDPATH='' cd -P -- "${dir:-/}" 2>/dev/null && pwd -P)" || {
    printf '%s' "$p"
    return 0
  }
  base="${p##*/}"
  while [[ -L "$dir/$base" ]] && ((hops < 32)); do
    target="$(readlink "$dir/$base" 2>/dev/null)" || break
    [[ -n "$target" ]] || break
    case "$target" in
      /*) dir="$(CDPATH='' cd -P -- "$(dirname "$target")" 2>/dev/null && pwd -P)" || break ;;
      *) dir="$(CDPATH='' cd -P -- "$dir/$(dirname "$target")" 2>/dev/null && pwd -P)" || break ;;
    esac
    base="$(basename "$target")"
    hops=$((hops + 1))
  done
  printf '%s/%s' "$dir" "$base"
}

resolve_manifest_rules() {
  local manifest="$1" out_files="$2" out_targets="$3"
  : >"$out_files"
  : >"$out_targets"

  local raw_files="$TMP/raw-rules.$$"
  local queue="$TMP/link-queue.$$"
  local next_queue="$TMP/link-next.$$"
  : >"$raw_files"
  awk -F'\t' -v files_out="$raw_files" -v links_out="$queue" '
    $3 ~ /(^|\/)(evals|tests)\/fixtures\// { next }
    $1 ~ /^100/ && $3 ~ /(^|\/)\.claude\/rules\/.*\.md$/ {
      printf "REPO:%s\t%s\t%s\n", $3, $2, $3 > files_out
      next
    }
    $1 == "120000" && ($3 ~ /(^|\/)\.claude$/ || $3 ~ /(^|\/)\.claude\/rules$/ || $3 ~ /(^|\/)\.claude\/rules\//) {
      printf "0\t%s\t%s\t%s\n", $2, $3, $3 > links_out
    }
  ' "$manifest"

  local depth oid vpath srcpath target base_dir resolved hit hit_mode hit_oid
  local emode eoid erel sub_vpath sub_src ext_path ext_real
  local RESOLVED_KIND RESOLVED_PATH RESOLVED_DEPTH
  while [[ -s "$queue" ]]; do
    : >"$next_queue"
    while IFS=$'\t' read -r depth oid vpath srcpath; do
      [[ -n "$oid" ]] || continue
      ((depth < 32)) || continue
      target="$(git -C "$ROOT" cat-file blob "$oid" 2>/dev/null)" || continue
      [[ -n "$target" ]] || continue
      base_dir="$(dirname "$srcpath")"
      resolve_manifest_target "$manifest" "$base_dir" "$target" "$depth" "$out_targets" || continue
      depth="$RESOLVED_DEPTH"
      if [[ "$RESOLVED_KIND" == "repo" ]]; then
        resolved="$RESOLVED_PATH"
        printf '%s\n' "$resolved" >>"$out_targets"
        hit="$(manifest_lookup "$manifest" "$resolved")"
        if [[ -n "$hit" ]]; then
          hit_mode="${hit%%$'\t'*}"
          hit_oid="${hit#*$'\t'}"
          if [[ "$hit_mode" == "120000" ]]; then
            printf '%d\t%s\t%s\t%s\n' "$((depth + 1))" "$hit_oid" "$vpath" "$resolved" >>"$next_queue"
          elif [[ "$hit_mode" == 100* && "$vpath" == *.md ]] &&
            [[ "$vpath" == .claude/rules/* || "$vpath" == */.claude/rules/* ]] &&
            ! is_fixture_path "$vpath"; then
            printf 'REPO:%s\t%s\t%s\n' "$resolved" "$hit_oid" "$vpath" >>"$raw_files"
          fi
        elif manifest_has_prefix "$manifest" "$resolved"; then
          local dir_prefix="$resolved" v_prefix="$vpath" rules_hit
          if [[ "$vpath" == ".claude" || "$vpath" == */.claude ]]; then
            dir_prefix="$resolved/rules"
            v_prefix="$vpath/rules"
            printf '%s\n' "$dir_prefix" >>"$out_targets"
            rules_hit="$(manifest_lookup "$manifest" "$dir_prefix")"
            if [[ -n "$rules_hit" ]]; then
              if [[ "${rules_hit%%$'\t'*}" == "120000" ]]; then
                printf '%d\t%s\t%s\t%s\n' "$((depth + 1))" "${rules_hit#*$'\t'}" "$v_prefix" "$dir_prefix" >>"$next_queue"
              fi
              continue
            fi
            manifest_has_prefix "$manifest" "$dir_prefix" || continue
          fi
          while IFS=$'\t' read -r emode eoid erel; do
            [[ -n "$erel" ]] || continue
            sub_vpath="$v_prefix/$erel"
            sub_src="$dir_prefix/$erel"
            is_fixture_path "$sub_vpath" && continue
            if [[ "$emode" == 100* && "$sub_vpath" == *.md ]]; then
              printf 'REPO:%s\t%s\t%s\n' "$sub_src" "$eoid" "$sub_vpath" >>"$raw_files"
            elif [[ "$emode" == "120000" ]]; then
              printf '%d\t%s\t%s\t%s\n' "$((depth + 1))" "$eoid" "$sub_vpath" "$sub_src" >>"$next_queue"
            fi
          done < <(manifest_list_prefix "$manifest" "$dir_prefix")
        fi
      else
        ext_path="$RESOLVED_PATH"
        if [[ -f "$ext_path" && "$vpath" == *.md ]] &&
          [[ "$vpath" == .claude/rules/* || "$vpath" == */.claude/rules/* ]]; then
          ext_real="$(resolve_fs_realpath "$ext_path")"
          printf 'EXT:%s\tEXT:%s\t%s\n' "$ext_real" "$ext_real" "$vpath" >>"$raw_files"
        elif [[ -d "$ext_path" ]]; then
          local ext_root="$ext_path" ext_v="$vpath" ext_f
          if [[ "$vpath" == ".claude" || "$vpath" == */.claude ]]; then
            ext_root="$ext_path/rules"
            ext_v="$vpath/rules"
          fi
          if [[ -d "$ext_root" ]]; then
            while IFS= read -r ext_f; do
              [[ -n "$ext_f" ]] || continue
              ext_real="$(resolve_fs_realpath "$ext_f")"
              printf 'EXT:%s\tEXT:%s\t%s\n' "$ext_real" "$ext_real" "$ext_v/${ext_f#"$ext_root"/}" >>"$raw_files"
            done < <(find -L "$ext_root" -type f -name '*.md' 2>/dev/null)
          fi
        fi
      fi
    done <"$queue"
    mv "$next_queue" "$queue"
  done

  if [[ -s "$raw_files" ]]; then
    LC_ALL=C awk -F'\t' '
      {
        canon = $1; oid = $2; vpath = $3
        tmp = vpath
        depth = gsub(/\//, "/", tmp)
        if (!(canon in best) || depth < bestdepth[canon] ||
            (depth == bestdepth[canon] && vpath < best[canon])) {
          best[canon] = vpath
          bestoid[canon] = oid
          bestdepth[canon] = depth
        }
      }
      END {
        for (c in best) printf "%s\t%s\n", bestoid[c], best[c]
      }
    ' "$raw_files" | LC_ALL=C sort -t $'\t' -k2,2 >"$out_files"
  fi
  rm -f "$raw_files" "$queue" "$next_queue"
}

materialize_rules() {
  local resolved_file="$1" dest="$2" filter_file="${3:-}"
  mkdir -p "$dest" || return 1
  local list="$resolved_file"
  if [[ -n "$filter_file" ]]; then
    list="$TMP/filtered-rules.$$"
    awk -F'\t' '
      pass == 1 { want[$2] = 1; next }
      ($2 in want) { print }
    ' pass=1 "$filter_file" pass=0 "$resolved_file" >"$list"
    [[ -s "$list" ]] || {
      rm -f "$list"
      return 1
    }
  fi

  local oid vpath count=0
  while IFS=$'\t' read -r oid vpath; do
    [[ -n "$oid" && -n "$vpath" ]] || continue
    mkdir -p "$dest/$(dirname "$vpath")" || return 1
    if [[ "$oid" == EXT:* ]]; then
      cp "${oid#EXT:}" "$dest/$vpath" || return 1
    else
      git -C "$ROOT" cat-file blob "$oid" >"$dest/$vpath" || return 1
    fi
    count=$((count + 1))
  done <"$list"
  [[ "$list" == "$resolved_file" ]] || rm -f "$list"
  ((count > 0))
}

collect_diff() {
  local out_paths="$1"
  local relevant=0 st f f2
  while IFS= read -r -d '' st && IFS= read -r -d '' f; do
    case "$st" in
      R* | C*) IFS= read -r -d '' f2 || break ;;
      *) f2="" ;;
    esac
    case "$st" in
      D* | R* | T*)
        relevant=1
        break
        ;;
      *) ;;
    esac
    if is_rule_path "$f" || { [[ -n "$f2" ]] && is_rule_path "$f2"; }; then
      relevant=1
      break
    fi
    printf '%s\n' "$f"
    [[ -z "$f2" ]] || printf '%s\n' "$f2"
  done >"$out_paths"
  ((relevant))
}

paths_hit_targets() {
  local changed="$1" targets="$2"
  [[ -s "$changed" && -s "$targets" ]] || return 1
  awk '
    pass == 1 { if ($0 != "") t[++n] = $0; next }
    {
      for (i = 1; i <= n; i++) {
        if ($0 == t[i] || index($0, t[i] "/") == 1) { found = 1; exit }
      }
    }
    END { exit !found }
  ' pass=1 "$targets" pass=0 "$changed"
}

run_glob_tools() {
  local rules_dir="$1" tracked_file="$2" out_file="$3" err_file="$4"
  local -a args=(rules --root "$rules_dir" --tracked-file "$tracked_file")
  [[ -z "$BREADTH_MAX" ]] || args+=(--breadth-max "$BREADTH_MAX")
  local rc=0
  "$BASH" "$GLOB_TOOLS" "${args[@]}" >"$out_file" 2>"$err_file" || rc=$?
  if ((rc != 0 && rc != 1)); then
    cat "$err_file" >&2
    printf 'check-rule-globs.sh: glob-tools.sh exited %s without a verdict\n' "$rc" >&2
    return 1
  fi
  return 0
}

scan_frontmatter() {
  local dir="$1" out="$2" rule rows
  if ! declare -F ip_frontmatter_findings >/dev/null; then
    [[ -f "$DISCOVER" ]] || {
      printf 'check-rule-globs.sh: discover.sh not found at %s\n' "$DISCOVER" >&2
      return 1
    }
    # shellcheck source=./lib/discover.sh
    . "$DISCOVER"
  fi
  while IFS= read -r rule; do
    [[ -n "$rule" ]] || continue
    rows="$(cd "$dir" && ip_frontmatter_findings "$rule")" || return 1
    [[ -n "$rows" ]] || continue
    awk -F'\t' -v src="$rule" '{ printf "FM\t%s\t%s\t%s\t%s\n", src, $1, $2, $3 }' <<<"$rows" >>"$out"
  done < <(cd "$dir" && ip_discover_rules .)
}

BASE_SHA=""
HEAD_SHA=""
CHANGED_PATHS="$TMP/changed-paths"
RELEVANT=0

case "$MODE" in
  range)
    HEAD_SHA="$(git -C "$ROOT" rev-parse --verify "${HEAD_REF}^{commit}" 2>/dev/null)" ||
      die "cannot resolve --head ref: $HEAD_REF"
    if [[ "$BASE_REF" == "$EMPTY_TREE" ]]; then
      BASE_SHA="$EMPTY_TREE"
    else
      BASE_SHA="$(git -C "$ROOT" merge-base "$BASE_REF" "$HEAD_SHA" 2>/dev/null)" ||
        die "cannot resolve merge-base of $BASE_REF and $HEAD_REF"
    fi
    if collect_diff "$CHANGED_PATHS" < <(
      git -C "$ROOT" -c core.quotePath=false diff --no-renames --name-status -z "$BASE_SHA" "$HEAD_SHA" --
    ); then
      RELEVANT=1
    fi
    ;;
  staged)
    if ! BASE_SHA="$(git -C "$ROOT" rev-parse --verify --quiet HEAD 2>/dev/null)"; then
      BASE_SHA="$EMPTY_TREE"
    fi
    if collect_diff "$CHANGED_PATHS" < <(
      git -C "$ROOT" -c core.quotePath=false diff --cached --no-renames --name-status -z "$BASE_SHA" --
    ); then
      RELEVANT=1
    fi
    ;;
  worktree)
    if ! BASE_SHA="$(git -C "$ROOT" rev-parse --verify --quiet HEAD 2>/dev/null)"; then
      BASE_SHA="$EMPTY_TREE"
    fi
    if collect_diff "$CHANGED_PATHS" < <(
      git -C "$ROOT" -c core.quotePath=false diff --no-renames --name-status -z "$BASE_SHA" --
    ); then
      RELEVANT=1
    fi
    if ((! RELEVANT)); then
      while IFS= read -r -d '' f; do
        printf '%s\n' "$f" >>"$CHANGED_PATHS"
        if is_rule_path "$f"; then
          RELEVANT=1
          break
        fi
      done < <(git -C "$ROOT" ls-files --others --exclude-standard -z)
    fi
    ;;
  *) die "unknown mode: $MODE" ;;
esac

HEAD_MANIFEST="$TMP/head-manifest"
HEAD_TRACKED="$TMP/head-tracked"
HEAD_RULES_LIST="$TMP/head-rules.resolved"
HEAD_LINK_TARGETS="$TMP/head-link-targets"
HEAD_RULES_DIR="$TMP/head-rules"
HEAD_OUT="$TMP/head.out"
HEAD_ERR="$TMP/head.err"
HEAD_INVALID="$TMP/head-invalid"

case "$MODE" in
  range)
    if ((! RELEVANT)); then
      [[ -s "$CHANGED_PATHS" ]] || exit 0
      write_commit_manifest "$HEAD_SHA" "$HEAD_MANIFEST"
      resolve_manifest_rules "$HEAD_MANIFEST" "$HEAD_RULES_LIST" "$HEAD_LINK_TARGETS"
      paths_hit_targets "$CHANGED_PATHS" "$HEAD_LINK_TARGETS" || exit 0
    else
      write_commit_manifest "$HEAD_SHA" "$HEAD_MANIFEST"
      resolve_manifest_rules "$HEAD_MANIFEST" "$HEAD_RULES_LIST" "$HEAD_LINK_TARGETS"
    fi
    [[ -s "$HEAD_RULES_LIST" ]] || exit 0
    cut -f3 "$HEAD_MANIFEST" >"$HEAD_TRACKED"
    materialize_rules "$HEAD_RULES_LIST" "$HEAD_RULES_DIR" || exit 0
    run_glob_tools "$HEAD_RULES_DIR" "$HEAD_TRACKED" "$HEAD_OUT" "$HEAD_ERR" || exit 1
    HEAD_SCAN_DIR="$HEAD_RULES_DIR"
    ;;
  staged)
    if ((! RELEVANT)); then
      [[ -s "$CHANGED_PATHS" ]] || exit 0
      write_staged_manifest "$HEAD_MANIFEST"
      resolve_manifest_rules "$HEAD_MANIFEST" "$HEAD_RULES_LIST" "$HEAD_LINK_TARGETS"
      paths_hit_targets "$CHANGED_PATHS" "$HEAD_LINK_TARGETS" || exit 0
    else
      write_staged_manifest "$HEAD_MANIFEST"
      resolve_manifest_rules "$HEAD_MANIFEST" "$HEAD_RULES_LIST" "$HEAD_LINK_TARGETS"
    fi
    [[ -s "$HEAD_RULES_LIST" ]] || exit 0
    cut -f3 "$HEAD_MANIFEST" >"$HEAD_TRACKED"
    materialize_rules "$HEAD_RULES_LIST" "$HEAD_RULES_DIR" || exit 0
    run_glob_tools "$HEAD_RULES_DIR" "$HEAD_TRACKED" "$HEAD_OUT" "$HEAD_ERR" || exit 1
    HEAD_SCAN_DIR="$HEAD_RULES_DIR"
    ;;
  worktree)
    if ((! RELEVANT)); then
      [[ -s "$CHANGED_PATHS" ]] || exit 0
      write_staged_manifest "$HEAD_MANIFEST"
      resolve_manifest_rules "$HEAD_MANIFEST" "$HEAD_RULES_LIST" "$HEAD_LINK_TARGETS"
      paths_hit_targets "$CHANGED_PATHS" "$HEAD_LINK_TARGETS" || exit 0
    fi
    git -C "$ROOT" ls-files -z | tr '\0' '\n' | LC_ALL=C sort >"$TMP/wt-ls"
    git -C "$ROOT" diff --no-renames --diff-filter=D --name-only -z | tr '\0' '\n' | LC_ALL=C sort >"$TMP/wt-del"
    LC_ALL=C comm -23 "$TMP/wt-ls" "$TMP/wt-del" >"$HEAD_TRACKED"
    run_glob_tools "$ROOT" "$HEAD_TRACKED" "$HEAD_OUT" "$HEAD_ERR" || exit 1
    HEAD_SCAN_DIR="$ROOT"
    ;;
  *) exit 2 ;;
esac

awk -F'\t' '$1 == "PATTERN" && ($6 == "zero-match" || $6 == "bad-bracket" || $6 == "over-budget")' \
  "$HEAD_OUT" >"$HEAD_INVALID"
scan_frontmatter "$HEAD_SCAN_DIR" "$HEAD_INVALID" || exit 1

[[ -s "$HEAD_INVALID" ]] || exit 0

BASE_OUT="$TMP/base.out"
: >"$BASE_OUT"

if [[ "$BASE_SHA" != "$EMPTY_TREE" ]]; then
  BASE_MANIFEST="$TMP/base-manifest"
  BASE_TRACKED="$TMP/base-tracked"
  BASE_RULES_LIST="$TMP/base-rules.resolved"
  BASE_LINK_TARGETS="$TMP/base-link-targets"
  BASE_RULES_DIR="$TMP/base-rules"
  BASE_ERR="$TMP/base.err"

  write_commit_manifest "$BASE_SHA" "$BASE_MANIFEST"
  resolve_manifest_rules "$BASE_MANIFEST" "$BASE_RULES_LIST" "$BASE_LINK_TARGETS"

  if [[ -s "$BASE_RULES_LIST" ]] && materialize_rules "$BASE_RULES_LIST" "$BASE_RULES_DIR" "$HEAD_INVALID"; then
    cut -f3 "$BASE_MANIFEST" >"$BASE_TRACKED"
    run_glob_tools "$BASE_RULES_DIR" "$BASE_TRACKED" "$BASE_OUT" "$BASE_ERR" || exit 1
    scan_frontmatter "$BASE_RULES_DIR" "$BASE_OUT" || exit 1
  fi
fi

awk -F'\t' -v q="'" '
  function fm_key(src, status, detail) {
    return src SUBSEP status SUBSEP (status == "ignored-key" ? detail : "")
  }
  pass == 1 {
    if ($1 == "PATTERN") base_status[$2 SUBSEP $3] = $6
    else if ($1 == "FM") base_fm[fm_key($2, $4, $5)] = 1
    next
  }
  $1 == "FM" {
    if (fm_key($2, $4, $5) in base_fm) next
    if ($4 == "ignored-key") {
      printf "%s:%s: front matter key %s%s%s is ignored by Claude Code, which scopes rules only by paths, so the rule loads in every session; scope it with paths or remove the key\n", $2, $3, q, $5, q
    } else {
      printf "%s:%s: front matter does not parse (%s), so Claude Code ignores it and loads the rule in every session; fix the YAML\n", $2, $3, $5
    }
    failed = 1
    next
  }
  {
    key = $2 SUBSEP $3
    bs = (key in base_status) ? base_status[key] : ""
    if (bs == "zero-match" || bs == "bad-bracket" || bs == "over-budget") next
    if (bs != "") {
      printf "%s:1: paths glob %s%s%s became %s (was %s); update or retire the rule\n", $2, q, $3, q, $6, bs
    } else {
      printf "%s:1: paths glob %s%s%s is %s; fix the glob or retire the rule\n", $2, q, $3, q, $6
    }
    failed = 1
  }
  END { exit(failed ? 1 : 0) }
' pass=1 "$BASE_OUT" pass=0 "$HEAD_INVALID" >&2
