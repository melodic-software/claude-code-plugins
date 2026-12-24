#!/usr/bin/env bash
# Exit: 0 ok; 1 duplicate id, entry with no skill, or unknown id (nothing on stdout); 2 usage.
set -euo pipefail

block="" id="" file="" fleet_audit=0
while (($#)); do
  case $1 in
    --override | --notes)
      block=${1#--}
      id=${2-}
      shift 2 || break
      ;;
    --fleet-audit)
      fleet_audit=1
      shift
      ;;
    *)
      file=$1
      shift
      ;;
  esac
done
if [[ -z $file || ! -f $file || (-n $block && -z $id) || (-n $block && $fleet_audit -eq 1) ]]; then
  printf 'usage: catalog.sh [--override <id> | --notes <id> | --fleet-audit] <catalog-file>\n' >&2
  exit 2
fi

awk -v block="$block" -v want="$id" -v fleet_audit="$fleet_audit" -f "$(dirname "${BASH_SOURCE[0]}")/catalog.awk" -- "$file"
