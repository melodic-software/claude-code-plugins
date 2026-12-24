#!/usr/bin/env bash
# test-scope: plugins/performance/skills/go-faster/reference/catalog/* plugins/performance/evals/fixtures/catalog-pages/*
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
readonly SCRIPT_DIR
PLUGIN="$(dirname "$SCRIPT_DIR")"
readonly PLUGIN
FETCH="$SCRIPT_DIR/fetch-catalog-pointer.sh"
SHARED="$PLUGIN/evals/fixtures/catalog-pages"
AREAS="$PLUGIN/skills/go-faster/reference/areas.md"

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"

T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT
mkdir -p "$T/bin"
printf '#!/usr/bin/env bash\nprintf "%%s\\n" "$*" >>"%s/curl.calls"\nexit 99\n' "$T" >"$T/bin/curl"
chmod +x "$T/bin/curl"
STUB_PATH="$T/bin:$PATH"

run_in() {
  local dir="$1"
  shift
  local -a vars=()
  while [[ "$1" != -- ]]; do
    vars+=("$1")
    shift
  done
  shift
  rm -rf "$T/curl.calls" "$dir/out"
  (cd "$dir" && env -u FETCH_DOCS_FIXTURE_DIR -u DOCS_CACHE_DIR \
    -u EVAL_FETCH_DOCS_FIXTURE_DIR -u EVAL_DOCS_CACHE_DIR PATH="$STUB_PATH" "${vars[@]}" \
    bash "$FETCH" "$@" >/dev/null 2>&1)
  RUN_RC=$?
}

page_field() { jq -r ".pages[0].$2" "$1/out/manifest.json" 2>/dev/null; }

mkdir -p "$T/one/fx/example-com/docs"
printf 'A fixture page.\n' >"$T/one/fx/example-com/docs/page.md"
run_in "$T/one" EVAL_FETCH_DOCS_FIXTURE_DIR=fx EVAL_DOCS_CACHE_DIR=cache -- \
  --cache --max-age 0 --profile generic --out out https://example.com/docs/page
assert_eq "relative EVAL_ dirs: the run exits 0" "0" "$RUN_RC"
assert_eq "relative EVAL_ dirs: the page is read" "read" "$(page_field "$T/one" state)"
assert_eq "relative EVAL_ dirs: the page comes from the fixture" "fixture" "$(page_field "$T/one" source)"
assert_eq "relative EVAL_ dirs: curl is never called" "no" "$([[ -e "$T/curl.calls" ]] && echo yes || echo no)"

mkdir -p "$T/unset"
run_in "$T/unset" -- --profile generic --out out https://example.com/docs/page
assert_eq "EVAL_ dirs unset: curl is called" "yes" "$([[ -s "$T/curl.calls" ]] && echo yes || echo no)"
assert_not_contains "EVAL_ dirs unset: the page is not a fixture read" "fixture" "$(page_field "$T/unset" source)"

mkdir -p "$T/all"
cp -R "$SHARED" "$T/all/fx"
rows="$(awk -F'|' '
  /^\| class \|/ { on = 1; next }
  !/^\|/ { on = 0 }
  on && !/^\|[-|: ]*$/ {
    remedy = $6; pointer = $11
    gsub(/^ +| +$/, "", remedy); gsub(/^ +| +$/, "", pointer)
    print pointer "\t" remedy
  }' "$PLUGIN"/skills/go-faster/reference/catalog/*.md)"
pointers="$(cut -f1 <<<"$rows" | sort -u)"
count=0 bad=0 called=0 read_pages=""
while IFS= read -r pointer; do
  count=$((count + 1))
  run_in "$T/all" EVAL_FETCH_DOCS_FIXTURE_DIR=fx EVAL_DOCS_CACHE_DIR=cache -- \
    --cache --max-age 0 --profile generic --out out "$pointer"
  [[ -e "$T/curl.calls" ]] && called=$((called + 1))
  fields="$(jq -r '.pages[0] | [.state, .source, .slug, .file] | join("\t")' "$T/all/out/manifest.json" 2>/dev/null)"
  IFS=$'\t' read -r state source slug file <<<"$fields"
  if [[ "$state/$source" != read/fixture ]]; then
    printf 'not read from the fixture: %s\n' "$pointer" >&2
    bad=$((bad + 1))
    continue
  fi
  read_pages+="evals/fixtures/catalog-pages/$slug.md"$'\n'
  [[ "$file" == /* ]] || file="$T/all/$file"
  while IFS=$'\t' read -r p remedy; do
    [[ "$p" == "$pointer" ]] || continue
    if ! grep -qF -- "$remedy" "$file"; then
      printf 'remedy missing from the page for %s: %s\n' "$pointer" "$remedy" >&2
      bad=$((bad + 1))
    fi
  done <<<"$rows"
done <<<"$pointers"
assert_eq "the catalog names pointers" "yes" "$([[ $count -gt 0 ]] && echo yes || echo no)"
assert_eq "every catalog pointer reads from the shared fixture with its remedies" "0" "$bad"
assert_eq "no catalog pointer run calls curl" "0" "$called"
assert_eq "the catalog pointers read every fixture page and no other" \
  "$(cd "$PLUGIN" && find evals/fixtures/catalog-pages -type f | LC_ALL=C sort)" \
  "$(LC_ALL=C sort -u <<<"${read_pages%$'\n'}")"
assert_eq "the fixture holds the 73 pinned pages" "73" \
  "$(find "$SHARED" -type f | wc -l | tr -d ' ')"

# shellcheck disable=SC2016 # the literal command text areas.md holds
assert_contains "areas.md fetches a catalog pointer through the script" \
  'bash "$ROOT/scripts/fetch-catalog-pointer.sh" --cache --max-age 0 --profile generic' "$(cat "$AREAS")"

[[ "${FAILED:-0}" -eq 0 ]] || exit 1
echo "OK: fetch-catalog-pointer fixture mode and catalog fixture"
exit 0
