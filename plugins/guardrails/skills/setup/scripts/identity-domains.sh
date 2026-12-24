#!/usr/bin/env bash
# Exit: 0 ok, 1 refused (nothing written), 2 usage or missing tool.
set -uo pipefail

die() {
  echo "identity-domains.sh: $1" >&2
  exit "${2:-2}"
}

command -v jq >/dev/null 2>&1 || die "jq is required"
jq() { command jq "$@" | tr -d '\r'; }

PROGRAM="$(dirname "${BASH_SOURCE[0]}")/identity-domains.jq"
[[ -r "$PROGRAM" ]] || die "cannot read $PROGRAM; reinstall the guardrails plugin"

PROFILE="" DATA_DIR="" CONFIRM=0 REPLACE=0
EXTRA=()
add_extra() {
  [[ "$2" == ?*=* ]] || die "--$1 takes NAME=VALUE"
  EXTRA+=(":$1" ":${2%%=*}" ":${2#*=}")
}
while [[ $# -gt 0 ]]; do
  case "$1" in
    --profile | --data-dir | --owner | --marker | --az-config-dir | --shared-exception | --owner-root)
      [[ $# -ge 2 ]] || die "$1 needs a value"
      case "$1" in
        --profile) PROFILE="$2" ;;
        --data-dir) DATA_DIR="$2" ;;
        --owner | --marker | --az-config-dir | --shared-exception) add_extra "${1#--}" "$2" ;;
        --owner-root) add_extra owner-root "root=$2" ;;
        *) ;;
      esac
      shift 2
      ;;
    --confirm)
      CONFIRM=1
      shift
      ;;
    --replace)
      REPLACE=1
      shift
      ;;
    --help | -h)
      cat <<'EOF'
Build block-cross-domain's identity-domain map from a machine profile.

Usage: identity-domains.sh --profile FILE|- [options]
  --profile FILE|-                        machine profile JSON ("-" reads stdin)
  --data-dir DIR                          compare with, or write, DIR/identity-domains.json
  --confirm                               write the map (with --data-dir)
  --replace                               replace a different existing map (with --data-dir)
  --owner NAME=OWNER                      add an owner to domain NAME (repeatable)
  --marker NAME=TEXT                      add an identity marker to domain NAME (repeatable)
  --az-config-dir NAME=DIR                set domain NAME's az config directory
  --owner-root DIR                        add an owner root (repeatable)
  --shared-exception FROM[,FROM...]:TO=PATH  open PATH of domain TO to the FROM domains

Exit: 0 ok, 1 refused (nothing written), 2 usage or missing tool.
EOF
      exit 0
      ;;
    *) die "unknown argument $1 (see --help)" ;;
  esac
done

[[ -n "$PROFILE" ]] || die "--profile is required"
[[ "$DATA_DIR" != *'${'* ]] || die "--data-dir is unresolved; pass the plugin data directory"
((CONFIRM == 0)) || [[ -n "$DATA_DIR" ]] || die "--confirm needs --data-dir"

[[ "$PROFILE" == "-" || -r "$PROFILE" ]] || die "cannot read $PROFILE"
RAW="$(cat -- "$PROFILE")"

OUT="$(MSYS_NO_PATHCONV=1 jq -c -R -s --arg home "${HOME:-}" "$(<"$PROGRAM")" --args ${EXTRA[@]+"${EXTRA[@]}"} <<<"$RAW")" || die "jq could not build the map" 1
jq -r '(.notes // [])[] | "note: \(.)"' <<<"$OUT" >&2
REFUSED="$(jq -r '(.refused // [])[]' <<<"$OUT")"
if [[ -n "$REFUSED" ]]; then
  printf 'identity-domains.sh: refused, nothing written:\n  %s\n' "${REFUSED//$'\n'/$'\n'  }" >&2
  exit 1
fi
MAP="$(jq '.map' <<<"$OUT")"
printf '%s\n' "$MAP"

[[ -n "$DATA_DIR" ]] || exit 0
TARGET="${DATA_DIR%/}/identity-domains.json"
[[ ! -d "$TARGET" ]] || die "refused: $TARGET is a directory" 1
if [[ -e "$TARGET" ]]; then
  if [[ "$(jq -S -c . 2>/dev/null <"$TARGET")" == "$(jq -S -c . <<<"$MAP")" ]]; then
    echo "unchanged: $TARGET already holds this map" >&2
    exit 0
  fi
  ((REPLACE)) || die "refused: $TARGET holds a different map; re-run with --replace to overwrite it" 1
fi
if ((CONFIRM == 0)); then
  echo "dry run, nothing written. Re-run with --confirm to write $TARGET" >&2
  exit 0
fi
mkdir -p -- "$DATA_DIR" || die "cannot create $DATA_DIR" 1
TMP="$TARGET.tmp.$$"
if ! printf '%s\n' "$MAP" >"$TMP" || ! mv -f -- "$TMP" "$TARGET"; then
  rm -f -- "$TMP"
  die "could not write $TARGET" 1
fi
echo "wrote $TARGET" >&2
