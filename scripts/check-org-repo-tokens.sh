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
shipped=$(git grep -h -o -E "^ *\"name\": *\"@$ORG/[A-Za-z0-9._-]+" -- 'plugins/*/package.json' ':!*/evals/*' |
  sed 's/.*"@//' | LC_ALL=C sort -u | tr '\n' ' ')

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
    -v org="$ORG" -v own="$OWN_REPO" -v shipped="$shipped" -v manifest="$MANIFEST" \
    -v out_tsv="$TIGHTENED" -v changed_out="$CHANGED_SHARDS" \
    -f "$SCRIPT_DIR/lib/org-repo-tokens-count.awk" -f "$SCRIPT_DIR/lib/org-repo-tokens-tighten.awk" || exit $?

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
  -v org="$ORG" -v own="$OWN_REPO" -v shipped="$shipped" -v allow="$ALLOW" \
  -v manifest="$MANIFEST" -v strict_stale="$STRICT_STALE" \
  -f "$SCRIPT_DIR/lib/org-repo-tokens-count.awk" -f "$SCRIPT_DIR/lib/org-repo-tokens-check.awk"
