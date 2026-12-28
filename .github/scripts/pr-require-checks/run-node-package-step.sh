#!/usr/bin/env bash
set -euo pipefail

dir=""
if [[ "${1:-}" == "--dir" ]]; then
  dir="${2:?missing --dir argument}"
  shift 2
fi

if [[ "${1:-}" == "--any" ]]; then
  shift
  candidates=()
  while (($#)) && [[ "$1" != "--" ]]; do
    candidates+=("${1:?missing package path}")
    shift
  done
  if ((${#candidates[@]} == 0 || $# == 0)); then
    echo "::error::expected --any PACKAGE... -- COMMAND..." >&2
    exit 2
  fi
else
  candidates=("${1:?missing package path}")
fi
shift
if [[ "$#" -eq 0 ]]; then
  echo "::error::run-node-package-step.sh requires a command" >&2
  exit 2
fi

pkg=""
for candidate in "${candidates[@]}"; do
  if [[ " ${PACKAGES:-} " == *" $candidate "* ]]; then
    pkg="$candidate"
    break
  fi
done
[[ -n "$pkg" ]] || exit 0

assembled_active=0
assembled_root=".dist/test-root"
if [[ "$pkg" == plugins/* && -f scripts/ensure-assembled-plugins.sh ]]; then
  assembled_rc=0
  bash scripts/ensure-assembled-plugins.sh --should-use || assembled_rc=$?
  case "$assembled_rc" in
    0)
      assembled_active=1
      assembled_root="$(bash scripts/ensure-assembled-plugins.sh --print-root)"
      if [[ ! -d "$assembled_root/$pkg" ]]; then
        bash scripts/ensure-assembled-plugins.sh --from-args "$pkg" >&2
      fi
      ;;
    1) assembled_active=0 ;;
    *) exit 2 ;;
  esac
fi

cmd=("$@")
if ((assembled_active)); then
  if [[ -n "$dir" && "$dir" == plugins/* ]]; then
    dir="$assembled_root/$dir"
    if [[ ! -d "$dir" ]]; then
      echo "::error::assembled package directory missing: $dir" >&2
      exit 1
    fi
  fi
  for i in "${!cmd[@]}"; do
    arg="${cmd[$i]}"
    if [[ "$arg" == plugins/* ]]; then
      if [[ ! -e "$assembled_root/$arg" ]]; then
        echo "::error::assembled command path missing: $assembled_root/$arg" >&2
        exit 1
      fi
      cmd[i]="$assembled_root/$arg"
    fi
  done
fi

if [[ -n "$dir" ]]; then
  cd "$dir"
fi
"${cmd[@]}"
