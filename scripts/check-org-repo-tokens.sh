#!/usr/bin/env bash
set -uo pipefail

ORG=melodic-software
OWN_REPO=claude-code-plugins
DEFAULT_ALLOW_DIR="scripts/org-repo-tokens-allow"
LEGACY_ALLOW_FILE="scripts/org-repo-tokens-allow.tsv"

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)" || exit 2
ROOT="${ORG_REPO_TOKENS_ROOT:-${CHECK_DATA_ROOT:-$SCRIPT_DIR/..}}"

MODE="check"
STRICT_STALE=0
usage() {
  echo "usage: check-org-repo-tokens.sh [--check [--strict-stale] | --tighten-baseline]" >&2
  exit 2
}

while (($# > 0)); do
  case "$1" in
    --check)
      [[ "$MODE" == "tighten" ]] && usage
      MODE="check"
      ;;
    --strict-stale)
      [[ "$MODE" == "tighten" ]] && usage
      STRICT_STALE=1
      ;;
    --tighten-baseline)
      [[ "$STRICT_STALE" -eq 1 ]] && usage
      MODE="tighten"
      ;;
    *) usage ;;
  esac
  shift
done

cd "$ROOT" || {
  echo "check-org-repo-tokens: cannot enter root: $ROOT" >&2
  exit 2
}
if ! command -v git >/dev/null 2>&1; then
  echo "check-org-repo-tokens: git not found; the tracked plugin files cannot be listed" >&2
  exit 2
fi
if ! git rev-parse --is-inside-work-tree >/dev/null 2>&1; then
  echo "check-org-repo-tokens: $ROOT is not inside a git work tree" >&2
  exit 2
fi

ALLOW_ENV="${ORG_REPO_TOKENS_ALLOW:-}"
if [[ -z "$ALLOW_ENV" && -e "$LEGACY_ALLOW_FILE" ]]; then
  echo "check-org-repo-tokens: legacy flat allow file $LEGACY_ALLOW_FILE exists alongside per-plugin $DEFAULT_ALLOW_DIR/; remove $LEGACY_ALLOW_FILE" >&2
  exit 2
fi

ALLOW="${ALLOW_ENV:-$DEFAULT_ALLOW_DIR}"
SINGLE_FILE=0
if [[ -f "$ALLOW" ]] || [[ ! -e "$ALLOW" && "$ALLOW" == *.tsv ]]; then
  SINGLE_FILE=1
  if [[ ! -r "$ALLOW" ]]; then
    echo "check-org-repo-tokens: allow file not readable: $ALLOW" >&2
    exit 2
  fi
else
  if [[ ! -d "$ALLOW" || ! -r "$ALLOW" ]]; then
    echo "check-org-repo-tokens: allow directory not readable: $ALLOW" >&2
    exit 2
  fi
fi

WORK_TMP="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORK_TMP"' EXIT
MANIFEST="$WORK_TMP/manifest.tsv"
: >"$MANIFEST"

if ((SINGLE_FILE)); then
  printf '\t%s\n' "$ALLOW" >>"$MANIFEST"
else
  for shard_file in "$ALLOW"/*.tsv; do
    [[ -f "$shard_file" ]] || continue
    base="${shard_file##*/}"
    shard="${base%.tsv}"
    printf '%s\t%s\n' "$shard" "$shard_file" >>"$MANIFEST"
  done
fi

hits=$(git grep -n -I -E "$ORG(/|\.github\.io/)[A-Za-z0-9._-]+" -- plugins/ \
  ':!plugins/*/CHANGELOG.md' ':!plugins/*/.claude-plugin/plugin.json' ':!*.test.*' \
  ':!*/evals/*' ':!*/tests/*' ':!*/test/*' ':!*/fixtures/*' ':!*/test_*.py')
rc=$?
if ((rc > 1)); then
  echo "check-org-repo-tokens: git grep failed (exit $rc)" >&2
  exit 2
fi

write_if_changed() {
  local target="$1" src="$2"
  if [[ ! -f "$target" ]] || ! cmp -s "$src" "$target"; then
    cp "$src" "$target" || exit 2
  fi
}

if [[ "$MODE" == "tighten" ]]; then
  TIGHTENED="$WORK_TMP/tightened.tsv"
  CHANGED_SHARDS="$WORK_TMP/changed-shards.txt"
  : >"$CHANGED_SHARDS"
  printf '%s\n' "$hits" | LC_ALL=C awk \
    -v org="$ORG" -v own="$OWN_REPO" -v manifest="$MANIFEST" \
    -v out_tsv="$TIGHTENED" -v changed_out="$CHANGED_SHARDS" '
function shard_of(rel,    parts, n) {
  n = split(rel, parts, "/")
  if (n >= 3 && parts[1] == "plugins" && parts[2] != "") return parts[2]
  return "_global"
}
BEGIN {
  FS = "\t"
  while ((getline mline < manifest) > 0) {
    if (mline == "") continue
    tab = index(mline, "\t")
    expected_shard = substr(mline, 1, tab - 1)
    fpath = substr(mline, tab + 1)
    while ((getline line < fpath) > 0) {
      if (line ~ /^#/ || line == "") continue
      n = split(line, f, "\t")
      if (n < 4 || f[3] !~ /^[0-9]+$/ || f[4] == "") {
        printf "check-org-repo-tokens: %s: malformed entry (want path, token, count, reason): %s\n", fpath, line > "/dev/stderr"
        bad = 1
        continue
      }
      if (expected_shard != "") {
        actual_shard = shard_of(f[1])
        if (actual_shard != expected_shard) {
          printf "check-org-repo-tokens: %s: row for %s belongs in %s.tsv, not %s.tsv\n", fpath, f[1], actual_shard, expected_shard > "/dev/stderr"
          bad = 1
          continue
        }
      }
      k = f[1] SUBSEP f[2]
      if (k in allowed) {
        printf "check-org-repo-tokens: %s: duplicate entry for %s %s\n", fpath, f[1], f[2] > "/dev/stderr"
        bad = 1
        continue
      }
      allowed[k] = f[3] + 0
      reason[k] = f[4]
      for (idx = 5; idx <= n; idx++) reason[k] = reason[k] "\t" f[idx]
      order[++n_order] = k
    }
    close(fpath)
  }
  close(manifest)
  if (bad) exit 2
  own_link = "github\\.com/" org "/" own "/(blob|tree|issues|pull|discussions|releases|commit|compare)/"
  install = "marketplace add " org "/" own
  token = org "(/|\\.github\\.io/)[A-Za-z0-9._-]+"
}
$0 == "" { next }
{
  i = index($0, ":"); path = substr($0, 1, i - 1); rest = substr($0, i + 1)
  j = index(rest, ":"); text = substr(rest, j + 1)
  if (text ~ /Pointer:|Basis:|As of/) next
  gsub(own_link, "", text)
  gsub(install, "", text)
  while (match(text, token)) {
    t = substr(text, RSTART, RLENGTH)
    sub(/\.git$/, "", t)
    count[path SUBSEP t]++
    text = substr(text, RSTART + RLENGTH)
  }
}
END {
  if (bad) exit 2
  for (i = 1; i <= n_order; i++) {
    k = order[i]
    split(k, p, SUBSEP)
    s = shard_of(p[1])
    c = (k in count) ? count[k] : 0
    if (c <= 0) {
      dirty[s] = 1
      continue
    }
    next_val = (c < allowed[k]) ? c : allowed[k]
    if (next_val < allowed[k]) dirty[s] = 1
    printf "%s\t%s\t%s\t%d\t%s\n", s, p[1], p[2], next_val, reason[k] > out_tsv
  }
  for (s in dirty) print s > changed_out
  close(out_tsv)
  close(changed_out)
}' || exit $?

  if ((SINGLE_FILE)); then
    if [[ -s "$CHANGED_SHARDS" ]]; then
      STAGE="$WORK_TMP/single.tsv"
      {
        echo "# Counted exceptions for scripts/check-org-repo-tokens.sh: path, <org>/<repo> token, count, reason."
        echo "# Lower a count when an occurrence goes; never raise one without a reason."
        if [[ -s "$TIGHTENED" ]]; then
          LC_ALL=C sort -t$'\t' -k2,2 -k3,3 "$TIGHTENED" | cut -f2-
        fi
      } >"$STAGE"
      write_if_changed "$ALLOW" "$STAGE"
    fi
    row_count=0
    [[ -s "$TIGHTENED" ]] && row_count="$(wc -l <"$TIGHTENED" | tr -d ' ')"
    echo "check-org-repo-tokens: tightened allowlist to $row_count row(s) in $ALLOW"
    exit 0
  fi

  mkdir -p "$ALLOW" "$WORK_TMP/shards" || exit 2
  row_count=0
  if [[ -s "$TIGHTENED" ]]; then
    row_count="$(wc -l <"$TIGHTENED" | tr -d ' ')"
    LC_ALL=C sort -t$'\t' -k1,1 -k2,2 -k3,3 "$TIGHTENED" | while IFS=$'\t' read -r shard rel tok cnt rsn; do
      target_stage="$WORK_TMP/shards/$shard.tsv"
      if [[ ! -f "$target_stage" ]]; then
        {
          echo "# Counted org-repo-token exceptions for plugin \`$shard\` (scripts/check-org-repo-tokens.sh)."
          echo "# Format: <path><TAB><org>/<repo><TAB><count><TAB><reason>"
          echo "# Regenerate only to shrink (--tighten-baseline); never raise counts without a reason."
        } >"$target_stage"
      fi
      printf '%s\t%s\t%s\t%s\n' "$rel" "$tok" "$cnt" "$rsn" >>"$target_stage"
    done
  fi

  shard_count=0
  for stage_file in "$WORK_TMP/shards"/*.tsv; do
    [[ -f "$stage_file" ]] || continue
    base="${stage_file##*/}"
    shard_name="${base%.tsv}"
    if grep -qxF "$shard_name" "$CHANGED_SHARDS" || [[ ! -f "$ALLOW/$base" ]]; then
      write_if_changed "$ALLOW/$base" "$stage_file"
    fi
    shard_count=$((shard_count + 1))
  done

  for existing in "$ALLOW"/*.tsv; do
    [[ -f "$existing" ]] || continue
    base="${existing##*/}"
    if [[ ! -f "$WORK_TMP/shards/$base" ]]; then
      rm -f "$existing"
    fi
  done

  echo "check-org-repo-tokens: tightened allowlist to $row_count row(s) across $shard_count plugin file(s) in $ALLOW"
  exit 0
fi

printf '%s\n' "$hits" | LC_ALL=C awk \
  -v org="$ORG" -v own="$OWN_REPO" -v allow="$ALLOW" \
  -v manifest="$MANIFEST" -v strict_stale="$STRICT_STALE" '
function shard_of(rel,    parts, n) {
  n = split(rel, parts, "/")
  if (n >= 3 && parts[1] == "plugins" && parts[2] != "") return parts[2]
  return "_global"
}
BEGIN {
  FS = "\t"
  while ((getline mline < manifest) > 0) {
    if (mline == "") continue
    tab = index(mline, "\t")
    expected_shard = substr(mline, 1, tab - 1)
    fpath = substr(mline, tab + 1)
    file_rows = 0
    while ((getline line < fpath) > 0) {
      if (line ~ /^#/ || line == "") continue
      n = split(line, f, "\t")
      if (n < 4 || f[3] !~ /^[0-9]+$/ || f[4] == "") {
        printf "check-org-repo-tokens: %s: malformed entry (want path, token, count, reason): %s\n", fpath, line > "/dev/stderr"
        bad = 1
        continue
      }
      if (expected_shard != "") {
        actual_shard = shard_of(f[1])
        if (actual_shard != expected_shard) {
          printf "check-org-repo-tokens: %s: row for %s belongs in %s.tsv, not %s.tsv\n", fpath, f[1], actual_shard, expected_shard > "/dev/stderr"
          bad = 1
          continue
        }
      }
      k = f[1] SUBSEP f[2]
      if (k in allowed) {
        printf "check-org-repo-tokens: %s: duplicate entry for %s %s\n", fpath, f[1], f[2] > "/dev/stderr"
        bad = 1
        continue
      }
      allowed[k] = f[3] + 0
      file_rows++
    }
    close(fpath)
    if (expected_shard != "" && file_rows == 0) {
      empty_files[++n_empty] = fpath
    }
  }
  close(manifest)
  if (bad) exit 2
  own_link = "github\\.com/" org "/" own "/(blob|tree|issues|pull|discussions|releases|commit|compare)/"
  install = "marketplace add " org "/" own
  token = org "(/|\\.github\\.io/)[A-Za-z0-9._-]+"
}
$0 == "" { next }
{
  i = index($0, ":"); path = substr($0, 1, i - 1); rest = substr($0, i + 1)
  j = index(rest, ":"); lineno = substr(rest, 1, j - 1); text = substr(rest, j + 1)
  if (text ~ /Pointer:|Basis:|As of/) next
  gsub(own_link, "", text)
  gsub(install, "", text)
  while (match(text, token)) {
    t = substr(text, RSTART, RLENGTH)
    sub(/\.git$/, "", t)
    k = path SUBSEP t
    count[k]++
    where[k] = where[k] " " lineno
    text = substr(text, RSTART + RLENGTH)
  }
}
END {
  if (bad) exit 2
  for (k in count) {
    split(k, p, SUBSEP)
    a = (k in allowed) ? allowed[k] : 0
    if (count[k] > a) {
      printf "%s: %d occurrence(s) of %s (allowed %d), line(s)%s\n", p[1], count[k], p[2], a, where[k] > "/dev/stderr"
      fail++
    }
  }
  for (k in allowed) {
    c = (k in count) ? count[k] : 0
    if (c < allowed[k]) {
      split(k, p, SUBSEP)
      if (strict_stale) {
        printf "%s allows %d of %s, now %d: lower or remove the entry (--tighten-baseline)\n", p[1], allowed[k], p[2], c > "/dev/stderr"
        stale_fail++
      } else {
        printf "notice: %s allows %d of %s, now %d: lower or remove the entry\n", p[1], allowed[k], p[2], c
      }
    }
  }
  for (i = 1; i <= n_empty; i++) {
    if (strict_stale) {
      printf "check-org-repo-tokens: %s: empty allow file (0 rows); run --tighten-baseline\n", empty_files[i] > "/dev/stderr"
      stale_fail++
    } else {
      printf "notice: %s: empty allow file (0 rows); run --tighten-baseline\n", empty_files[i]
    }
  }
  if (fail) {
    printf "check-org-repo-tokens: %d file/token pair(s) name a repository of this organization in shipped plugin content. Cite it for a reader (a Pointer: or Basis: line, or a link into this repository), make the value a setting, or add a counted entry with a reason to %s.\n", fail, allow > "/dev/stderr"
    exit 1
  }
  if (stale_fail) {
    printf "check-org-repo-tokens: %d stale allow entry/file(s) under %s; run --tighten-baseline.\n", stale_fail, allow > "/dev/stderr"
    exit 1
  }
  print "check-org-repo-tokens: no unexcused organization repository token in shipped plugin content"
}'
