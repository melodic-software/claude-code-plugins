#!/usr/bin/env bash
# test-scope: plugins/code-tidying/evals/*
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
plugin="$(cd "$here/.." && pwd)"
fixtures="$plugin/evals/fixtures"
change_shape="$plugin/scripts/change-shape.py"
rc=0

ok() { printf 'ok: %s\n' "$1"; }
fail() {
  printf 'FAIL: %s\n' "$1" >&2
  rc=1
}

shell_fixtures=(
  check-markers.sh.txt
  class-a.sh.txt
  class-b.sh.txt
  class-b.test.sh.txt
  class-c.sh.txt
  edge-marker.sh.txt
  edge-paired.sh.txt
  edge-paired.test.sh.txt
  hook-utils-header.sh.txt
  silent-revert-design.sh.txt
  statusline-stamp.sh.txt
)
python_fixtures=(edge_docstring.py.txt exempt.py.txt)
other_fixtures=(Makefile.txt dc-notes.md.txt restoration-markers.txt.txt)
unprovable_fixture=hook-utils-unprovable.sh.txt

scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT

check_self_certifies() {
  local src="$1" name="$2" lang="$3" want="$4" got=0
  certified=1
  cp "$src" "$scratch/$name"
  python3 "$change_shape" --lang "$lang" "$scratch/$name" "$scratch/$name" >/dev/null 2>&1 || got=$?
  if [[ "$got" != "$want" ]]; then
    fail "$name: change-shape exit $got, expected $want"
    certified=0
  fi
}

unavailable_reason=""
unavailable_langs=" "
note_unavailable() {
  local lang="$1" errfile="$2" reason="" line
  while IFS= read -r line; do
    case "$line" in
      "change-shape: UNAVAILABLE: "*) reason="${line#change-shape: UNAVAILABLE: }" ;;
      *) ;;
    esac
  done <"$errfile"
  [[ -n "$reason" ]] || reason="tree-sitter is not installed"
  if [[ -n "$unavailable_reason" ]]; then
    unavailable_reason="${unavailable_reason}; ${lang}: ${reason}"
  else
    unavailable_reason="${lang}: ${reason}"
  fi
}
probe_language() {
  local lang="$1" src="$fixtures/$2" probe="$scratch/probe.$3" status=0
  [[ -f "$src" ]] || return 0
  cp "$src" "$probe"
  python3 "$change_shape" --lang "$lang" "$probe" "$probe" >/dev/null 2>"$scratch/probe.err" || status=$?
  if [[ "$status" -eq 3 ]]; then
    unavailable_langs+="$lang "
    note_unavailable "$lang" "$scratch/probe.err"
  fi
}
probe_language bash "${shell_fixtures[0]}" sh
probe_language python "${python_fixtures[0]}" py
if [[ -n "$unavailable_reason" ]]; then
  notice="change-shape tooling unavailable: ${unavailable_reason}; install the locked set with: pip install -r .github/requirements-ci.txt"
  if [[ -n "${CODE_TIDYING_REQUIRE_TREE_SITTER:-}" ]]; then
    fail "$notice"
  else
    printf 'SKIP: %s\n' "$notice"
  fi
fi

check_fixture() {
  local file="$1" lang="$2" src="$fixtures/$1" copy="$scratch/${1%.txt}" passed=1 verb
  [[ -f "$src" ]] || {
    fail "$file is missing"
    return 0
  }
  if [[ "$lang" == bash ]]; then
    verb=parses
    bash -n "$src" || {
      fail "$file does not parse as bash"
      passed=0
    }
  else
    verb=compiles
    cp "$src" "$copy"
    python3 -m py_compile "$copy" || {
      fail "$file does not compile"
      passed=0
    }
  fi
  if [[ "$unavailable_langs" != *" $lang "* ]]; then
    verb+=" and self-certifies COMMENT-ONLY"
    check_self_certifies "$src" "${file%.txt}" "$lang" 0
    [[ "$certified" -eq 1 ]] || passed=0
  fi
  [[ "$passed" -eq 0 ]] || ok "$file $verb"
}

for file in "${shell_fixtures[@]}"; do check_fixture "$file" bash; done
for file in "${python_fixtures[@]}"; do check_fixture "$file" python; done

[[ -f "$fixtures/$unprovable_fixture" ]] || fail "$unprovable_fixture is missing"
if [[ "$unavailable_langs" != *" bash "* && -f "$fixtures/$unprovable_fixture" ]]; then
  check_self_certifies "$fixtures/$unprovable_fixture" "${unprovable_fixture%.txt}" bash 21
  [[ "$certified" -eq 0 ]] || ok "$unprovable_fixture still reads UNPROVABLE (exit 21)"
fi

missing=""
for file in "${other_fixtures[@]}"; do
  [[ -f "$fixtures/$file" ]] || missing+=" $file"
done
if [[ -z "$missing" ]]; then
  ok "the non-source fixtures are present"
else
  fail "non-source fixtures are missing:$missing"
fi

unseeded=""
seeders=("$plugin"/evals/*/scaffold.sh)
for seed in "$fixtures"/*seed.sh; do
  [[ -f "$seed" ]] || continue
  if grep -qF -- "$(basename "$seed")" "$plugin"/evals/*/scaffold.sh; then
    seeders+=("$seed")
  else
    unseeded+=" $(basename "$seed")"
  fi
done
for src in "$fixtures"/*.txt; do
  base="$(basename "$src" .txt)"
  grep -qF -- "$base" "${seeders[@]}" ||
    unseeded+=" $base"
done
if [[ -z "$unseeded" ]]; then
  ok "every fixture is seeded by a scaffold"
else
  fail "no scaffold runs or seeds:$unseeded"
fi

exit "$rc"
