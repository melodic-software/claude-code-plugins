#!/usr/bin/env bash
set -uo pipefail
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCAN="$SCRIPT_DIR/audit-scan.sh"
FIX="$SCRIPT_DIR/../evals/fixtures"

PASS=0
FAIL=0
ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}

write_padded_md() {
  local i=0
  {
    printf '%s' "$2"
    while [[ $i -lt $3 ]]; do
      printf 'word '
      i=$((i + 1))
    done
    printf '\n'
  } >"$1"
}

assert_classify() {
  local out
  out="$(bash "$SCAN" "$3" 2>/dev/null)" || true
  case "$out" in
    *"$2"*) ok "$1" ;;
    *) fail "$1 (got: $out)" ;;
  esac
}

assert_classify "terse-agent classifies SKIP" '| SKIP |' "$FIX/terse-agent.md"
assert_classify "verbose fixture classifies COMPRESS" '| COMPRESS |' "$FIX/audit-fixture-dir/verbose.md"
assert_classify "lean fixture classifies SKIP" '| SKIP |' "$FIX/audit-fixture-dir/lean.md"

out_keep="$(bash "$SCAN" "$FIX/audit-fixture-dir/verbose.md" 2>/dev/null)" || true
case "$out_keep" in
  *'| COMPRESS |'*articles\ kept*) ok "the default reason keeps articles" ;;
  *) fail "the default reason should say articles are kept (got: $out_keep)" ;;
esac
case "$out_keep" in
  *hedging/articles*) fail "the default reason must not promise article cuts (got: $out_keep)" ;;
  *) ok "the default reason promises no article cuts" ;;
esac
assert_classify_args() {
  local label="$1" want="$2" out
  shift 2
  out="$(bash "$SCAN" "$@" 2>/dev/null)" || true
  case "$out" in
    *"$want"*) ok "$label" ;;
    *) fail "$label (got: $out)" ;;
  esac
}
assert_classify_args "--articles cut names article cuts" 'filler/hedging/articles' --articles cut "$FIX/audit-fixture-dir/verbose.md"
bash "$SCAN" --articles drop "$FIX/audit-fixture-dir/verbose.md" >/dev/null 2>&1
if [[ $? -eq 2 ]]; then ok "--articles with another value exits 2"; else fail "--articles drop should exit 2"; fi

SCRATCH="$(mktemp -d)"
trap 'rm -rf "$SCRATCH"' EXIT
RULES_REL="$SCRATCH/rules"
mkdir -p "$RULES_REL/.claude/rules"
printf '# rule\n\njust really basically actually simply perhaps somewhat very quite might note that keep in mind\n' >"$RULES_REL/.claude/rules/example.md"

QUOTED="$SCRATCH/quoted.md"
{
  printf '# Quoted sources\n\n'
  printf '> It is really just basically actually simply very quite important, as the author put it.\n\n'
  printf 'The book says "you really just basically actually simply want very quite small steps" here.\n\n'
  printf 'This page records each source with its page number, its claim and the decision it supports.\n'
} >"$QUOTED"
assert_classify "flavor tokens only in a blockquote and quotes classify SKIP" '| SKIP |' "$QUOTED"
out4="$(
  cd "$RULES_REL" || exit 1
  bash "$SCAN" .claude/rules/example.md 2>/dev/null
)" || true
case "$out4" in
  *'author-time-disciplined path (signal 1)'*) ok "repo-relative .claude/rules classifies as signal 1" ;;
  *) fail "repo-relative .claude/rules should be signal 1 (got: $out4)" ;;
esac

CHEZ="$SCRATCH/chezmoi"
mkdir -p "$CHEZ/dot_claude/rules" "$CHEZ/dot_claude/agents" "$CHEZ/dot_codex"
for rel in dot_claude/CLAUDE.md.tmpl dot_codex/AGENTS.md.tmpl dot_claude/rules/x.md dot_claude/agents/x.md; do
  printf '# doc\n\njust really basically actually simply perhaps somewhat very quite might note that keep in mind\n' >"$CHEZ/$rel"
  out_chez="$(
    cd "$CHEZ" || exit 1
    bash "$SCAN" "$rel" 2>/dev/null
  )" || true
  case "$out_chez" in
    *'| SKIP |'*'author-time-disciplined path (signal 1)'*) ok "chezmoi source $rel classifies as signal 1 SKIP" ;;
    *) fail "chezmoi source $rel should be signal 1 SKIP (got: $out_chez)" ;;
  esac
done

OCC="$SCRATCH/occ"
mkdir -p "$OCC"
write_padded_md "$OCC/occ.md" \
  'see docs/a.md and docs/b.md and docs/c.md and docs/d.md and docs/e.md. just really basically ' 480
out_occ="$(bash "$SCAN" "$OCC/occ.md" 2>/dev/null)" || true
case "$out_occ" in
  *'| UNCERTAIN |'*'cross-ref density'*) ok "one-line path refs classify UNCERTAIN by occurrence density" ;;
  *) fail "one-line path refs should classify UNCERTAIN (got: $out_occ)" ;;
esac

AT="$SCRATCH/at"
mkdir -p "$AT"
write_padded_md "$AT/at.md" 'see @docs/a.md on one line. just really ' 200
out_at="$(bash "$SCAN" "$AT/at.md" 2>/dev/null)" || true
case "$out_at" in
  *'| COMPRESS |'*) ok "@-prefixed path ref counts as one occurrence (COMPRESS)" ;;
  *) fail "@-prefixed path ref should classify COMPRESS, not double-count (got: $out_at)" ;;
esac

EXCL_COMP="$SCRATCH/exclude-compress"
mkdir -p "$EXCL_COMP/docs/conventions" "$EXCL_COMP/vendor/deep" "$EXCL_COMP/guides"
(cd "$EXCL_COMP" && git init -q)
cat >"$EXCL_COMP/docs/conventions/docs-hygiene.yaml" <<'EOF'
exclude_paths:
  - "vendor/**"
  - "**/*.generated.md"
  - "ROOT-EXCL.md"
EOF
cp "$FIX/audit-fixture-dir/verbose.md" "$EXCL_COMP/vendor/deep/v.md"
cp "$FIX/audit-fixture-dir/verbose.md" "$EXCL_COMP/guides/g.generated.md"
cp "$FIX/audit-fixture-dir/verbose.md" "$EXCL_COMP/ROOT-EXCL.md"
cp "$FIX/audit-fixture-dir/verbose.md" "$EXCL_COMP/guides/keep.md"
out_excl="$(
  cd "$EXCL_COMP" || exit 1
  bash "$SCAN" vendor/deep/v.md guides/g.generated.md ROOT-EXCL.md guides/keep.md 2>/dev/null
)" || true
case "$out_excl" in
  *'vendor/deep/v.md'* | *'guides/g.generated.md'* | *'ROOT-EXCL.md'*)
    fail "exclude_paths should drop excluded files from audit-scan.sh (got: $out_excl)"
    ;;
  *'guides/keep.md'*'Total: 0 skips, 1 compress-recommended, 0 uncertain'*)
    ok "exclude_paths drops vendor/**, **/*.generated.md, and root file from audit-scan.sh"
    ;;
  *)
    fail "exclude_paths should keep guides/keep.md with count 1 (got: $out_excl)"
    ;;
esac

out_excl_sub="$(
  cd "$EXCL_COMP/guides" || exit 1
  bash "$SCAN" ../vendor/deep/v.md keep.md 2>/dev/null
)" || true
case "$out_excl_sub" in
  *'vendor/deep/v.md'*)
    fail "exclude_paths should drop ../vendor/deep/v.md from subdirectory invocation (got: $out_excl_sub)"
    ;;
  *'keep.md'*'Total: 0 skips, 1 compress-recommended, 0 uncertain'*)
    ok "exclude_paths drops ../vendor/deep/v.md when audit-scan.sh is invoked from a subdirectory"
    ;;
  *)
    fail "subdirectory invocation should keep keep.md with count 1 (got: $out_excl_sub)"
    ;;
esac

if [[ $FAIL -ne 0 ]]; then
  echo "$FAIL check(s) failed." >&2
  exit 1
fi
echo "OK: audit-scan.sh tests passed ($PASS checks)"
