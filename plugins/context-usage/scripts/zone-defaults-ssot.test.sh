#!/usr/bin/env bash
# test-scope: lib/context-zone.sh lib/context-zone-reader.ts plugins/context-usage/hooks/*.ts*
# test-scope: plugins/session-flow/hooks/observer-*.ts plugins/session-flow/hooks/register.tsx
# test-scope: plugins/themes/hooks/bedroom/pieces/claude-tv.ts
set -uo pipefail

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../.." && pwd)"
SSOT="plugins/context-usage/hooks/zone-defaults.ts"
fails=0
pass() { printf 'ok   - %s\n' "$1"; }
fail() {
  printf 'FAIL - %s\n' "$1" >&2
  fails=$((fails + 1))
}

PATTERNS=(
  '(^|[^0-9_])(128|500|100|150)_?000([^0-9_]|$)'
  'DEFAULT_BANDS'
  'DEFAULT_TOKEN_BANDS'
  'DEFAULT_LIGHT_MAX'
  'ZONE_FROM'
  '\[50, ?75\]'
  "'50,75'"
  'STALENESS_SECONDS *= *600'
)

files=()
while IFS= read -r line; do
  [[ "$line" == '# test-scope:'* ]] || continue
  read -r -a globs <<<"${line#'# test-scope:'}"
  for glob in "${globs[@]}"; do
    mapfile -t matched < <(compgen -G "$REPO/$glob")
    ((${#matched[@]} > 0)) || fail "test-scope glob $glob matches no file"
    files+=("${matched[@]}")
  done
done <"${BASH_SOURCE[0]}"

scanned=0
if [[ -f "$REPO/$SSOT" ]]; then
  pass "$SSOT exists"
else
  fail "$SSOT is missing"
fi

for path in "${files[@]}"; do
  rel="${path#"$REPO"/}"
  [[ "$rel" == "$SSOT" || "$rel" == *.test.ts || "$rel" == *.test.tsx ]] && continue
  if [[ ! -f "$path" ]]; then
    fail "$rel: listed in the gate's file set but missing"
    continue
  fi
  scanned=$((scanned + 1))
  for pattern in "${PATTERNS[@]}"; do
    if hits="$(grep -n -E -- "$pattern" "$path")"; then
      while IFS= read -r hit; do
        fail "$rel:${hit%%:*}: shipped zone default /$pattern/ outside $SSOT: ${hit#*:}"
      done <<<"$hits"
    fi
  done
done

if ((scanned > 0)); then
  pass "scanned $scanned file(s) for shipped zone defaults"
else
  fail "no files scanned"
fi

self_check() {
  local sample="$1" want="$2" hit=0 pattern
  for pattern in "${PATTERNS[@]}"; do
    if printf '%s\n' "$sample" | grep -q -E -- "$pattern"; then hit=1; fi
  done
  if [[ "$hit" == "$want" ]]; then
    pass "pattern self-check: [$sample] -> $want"
  else
    fail "pattern self-check: [$sample] gave $hit, want $want"
  fi
}
self_check 'tokens: [[200_000, 100_000, 150_000]]' 1
self_check 'const x = 128000' 1
self_check 'moderate: 500_000,' 1
self_check 'const ZONE_FROM = [50, 75]' 1
self_check "observer_context_percents: '50,75'" 1
self_check 'STALENESS_SECONDS=600' 1
self_check 'window: 1_000_000' 0
self_check 'window: 1000000' 0
self_check 'timeoutMs: 10_000' 0

if ((fails > 0)); then
  printf '%d failure(s)\n' "$fails" >&2
  exit 1
fi
echo "all passed"
