#!/usr/bin/env bash
set -uo pipefail

N="${1:-50}"
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
RESOLVER="$HERE/resolve-config.sh"

W="$(mktemp -d)"
trap 'rm -rf "$W"' EXIT
export HOME="$W/home"
mkdir -p "$HOME"

BODY="paths:
  exclude:
    - 'vendor/**'
    - 'generated/**'
rules:
  test-weaken-block: error
extend:
  js-vitest:
    files:
      - '*.it.js'"

ARMS=(none yaml docs both)
for arm in "${ARMS[@]}"; do
  r="$W/$arm"
  mkdir -p "$r"
  git -C "$r" init -q
  if [[ $arm == yaml || $arm == both ]]; then
    mkdir -p "$r/docs/conventions"
    printf '%s\n' "$BODY" >"$r/docs/conventions/testing.yaml"
  fi
  if [[ $arm == docs || $arm == both ]]; then
    mkdir -p "$r/docs/conventions"
    # shellcheck disable=SC2016 # the fence is literal text
    printf '# Testing\n\nProse rules.\n\n```yaml config\n%s\n```\n' "$BODY" >"$r/docs/conventions/testing.md"
  fi
done

resolver_arm() { bash "$RESOLVER" --quick --root "$W/$1" >/dev/null 2>&1; }

us() {
  local t0=$EPOCHREALTIME
  "$@"
  local t1=$EPOCHREALTIME
  echo $((${t1/./} - ${t0/./}))
}

for arm in "${ARMS[@]}"; do
  out="$(bash "$RESOLVER" --quick --root "$W/$arm" 2>&1)"
  if [[ $arm == none && -n $out ]] || [[ $arm != none && $out != *$'paths.exclude\tvendor/**'* ]]; then
    echo "arm $arm did not resolve its config: ${out:0:300}" >&2
    exit 1
  fi
done

for ((i = 0; i < N; i++)); do
  for arm in "${ARMS[@]}"; do
    echo "$arm $(us resolver_arm "$arm")"
  done
done >"$W/samples"

printf '%-7s %9s %9s\n' config p50_ms p95_ms
for arm in "${ARMS[@]}"; do
  awk -v a="$arm" '$1 == a {print $2}' "$W/samples" | sort -n |
    awk -v a="$arm" '{v[NR]=$1} END {
      printf "%-7s %9.1f %9.1f\n", a, v[int((NR + 1) / 2)] / 1000, v[int(NR * 0.95 + 0.999999)] / 1000 }'
done
printf 'samples %d per row; load %s\n' "$N" "$(cut -d' ' -f1-3 /proc/loadavg)"
