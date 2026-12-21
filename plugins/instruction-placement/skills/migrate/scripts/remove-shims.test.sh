#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/remove-shims.sh"
REAL_SOURCES="$SCRIPT_DIR/../reference/sources.md"
VERSION_LIB="${SCRIPT_DIR%/*/*/*}/scripts/lib/version.sh"
CLAUDE_VERSION_FIXTURE="${SCRIPT_DIR%/*/*/*}/scripts/fixtures/claude-version.txt"

make_stub() {
  mkdir -p "$1/skills/migrate/scripts" "$1/skills/migrate/reference" "$1/scripts/lib"
  cp "$VERSION_LIB" "$1/scripts/lib/version.sh"
  printf '%s' "$1/skills/migrate"
}

# shellcheck source=plugins/instruction-placement/lib/migrate-test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/migrate-test-helpers.sh"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"; rm -f "${UNKNOWN_COMMANDS:-}"' EXIT
cd "$TMP" || exit 1

export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

make_repo() {
  unset GIT_DIR GIT_INDEX_FILE GIT_WORK_TREE GIT_COMMON_DIR GIT_CONFIG
  mkdir -p "$1"
  (cd "$1" && git init -q && git config user.email "t@example.com" &&
    git config user.name "t" && git config core.autocrlf false &&
    git commit -q --allow-empty -m init)
}

commit_all() { (cd "$1" && git add -A && git commit -q -m "${2:-fixture}"); }

{
  printf 'noise\001'
  printf 'Cs(ne,{isOnByDefault:()=>W});var W=!0;var B=()=>Gl("tengu_agents_md_mod",W);'
} >"$TMP/bundle-true"
cat >"$TMP/env-vars.md" <<'EOF'
# Environment variables

## Features that need feature-flag fetching

- Have Claude Code [read `AGENTS.md` files](/docs/en/memory#agents-md) as project instructions.
EOF

mkdir -p "$TMP/bin"
cat >"$TMP/bin/claude-met" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$TMP/claude-args.log"
case " \$* " in
*" --tools Write "*) echo hello >sub/canary.txt; cat AGENTS.md ;;
*) cat AGENTS.md ;;
esac
EOF
printf '#!/usr/bin/env bash\necho NONE\n' >"$TMP/bin/claude-unmet"
cat >"$TMP/bin/claude-loads" <<EOF
#!/usr/bin/env bash
case " \$* " in
*" --tools Write "*) echo hello >sub/canary.txt; cat AGENTS.md sub/AGENTS.md ;;
*) cat AGENTS.md ;;
esac
EOF
chmod +x "$TMP/bin/claude-met" "$TMP/bin/claude-unmet" "$TMP/bin/claude-loads"

cat >"$TMP/installed-current.json" <<'EOF'
{
  "version": 2,
  "plugins": {
    "instruction-placement@melodic-software": [{ "scope": "user", "version": "0.15.0" }],
    "harness-memory@melodic-software": [{ "scope": "user", "version": "0.12.9" }]
  }
}
EOF

cat >"$TMP/installed-stale.json" <<'EOF'
{
  "version": 2,
  "plugins": {
    "instruction-placement@melodic-software": [{ "scope": "user", "version": "0.15.0" }],
    "harness-memory@melodic-software": [{ "scope": "user", "version": "0.12.8" }]
  }
}
EOF

cat >"$TMP/installed-mixed.json" <<'EOF'
{
  "version": 2,
  "plugins": {
    "instruction-placement@melodic-software": [
      { "scope": "user", "version": "0.15.0" },
      { "scope": "project", "version": "0.13.11" }
    ],
    "harness-memory@melodic-software": [{ "scope": "user", "version": "0.12.9" }]
  }
}
EOF

cat >"$TMP/installed-malformed.json" <<'EOF'
{
  "version": 2,
  "plugins": {
    "instruction-placement@melodic-software": [
      { "scope": "user", "version": "0.15.0" },
      { "scope": "project", "version": "bad.0.0" }
    ],
    "harness-memory@melodic-software": [{ "scope": "user", "version": "0.12.9" }]
  }
}
EOF

cat >"$TMP/installed-0140.json" <<'EOF'
{
  "version": 2,
  "plugins": {
    "instruction-placement@melodic-software": [{ "scope": "user", "version": "0.14.0" }],
    "harness-memory@melodic-software": [{ "scope": "user", "version": "0.12.9" }]
  }
}
EOF

CHECK_ARGS=(
  --check-arg --sources --check-arg "$REAL_SOURCES"
  --check-arg --bundle --check-arg "$TMP/bundle-true"
  --check-arg --env-vars-file --check-arg "$TMP/env-vars.md"
  --check-arg --canary-home-root --check-arg "$TMP/canary-home"
  --check-arg --canary-alt-root --check-arg "$TMP/canary-alt"
  --check-arg --claude-bin --check-arg "$TMP/bin/claude-met"
)

AGENTS_LINE='Every change in this repository is reviewed before it is merged anywhere.'
NESTED_LINE='The service in this directory owns its own deployment and its own rollback.'

build_ready_repo() {
  local r="$1"
  make_repo "$r"
  mkdir -p "$r/svc"
  printf '# Conventions\n\n%s\n' "$AGENTS_LINE" >"$r/AGENTS.md"
  printf '@AGENTS.md\n' >"$r/CLAUDE.md"
  printf 'A repository fixture.\n' >"$r/README.md"
  printf '# Service\n\n%s\n' "$NESTED_LINE" >"$r/svc/AGENTS.md"
  printf '@AGENTS.md\n' >"$r/svc/CLAUDE.md"
  printf 'print("svc")\n' >"$r/svc/main.py"
  commit_all "$r"
}

rc=0
OUT=$(bash "$SCRIPT" --help) || rc=$?
assert_eq "--help exits 0" 0 "$rc"
assert_contains "--help prints usage" "$OUT" "Usage:"
assert_contains "--help says root and nested come out together" "$OUT" "together or not at all"
assert_contains "--help documents --effort" "$OUT" "--effort"
assert_contains "--help documents low default effort" "$OUT" "defaults to low"

rc=0
bash "$SCRIPT" --confirm >/dev/null 2>&1 || rc=$?
assert_eq "no --root exits 2" 2 "$rc"

rc=0
bash "$SCRIPT" --root "$TMP" --confirm >/dev/null 2>&1 || rc=$?
assert_eq "outside a git repository exits 2" 2 "$rc"

rc=0
bash "$SCRIPT" --root "$TMP" --bogus >/dev/null 2>&1 || rc=$?
assert_eq "an unknown argument exits 2" 2 "$rc"

rc=0
ERR=$(bash "$SCRIPT" --root "$TMP" --effort bogus 2>&1 >/dev/null) || rc=$?
assert_eq "an invalid --effort exits 2" 2 "$rc"
assert_contains "an invalid --effort prints a clear stderr error" "$ERR" "--effort"

rc=0
bash "$SCRIPT" --root "$TMP" --effort >/dev/null 2>&1 || rc=$?
assert_eq "a missing --effort value exits 2" 2 "$rc"

NOLIB="$TMP/nolib/skills/migrate/scripts"
mkdir -p "$NOLIB" "$TMP/nolib-repo"
git -C "$TMP/nolib-repo" init -q
cp "$SCRIPT" "$NOLIB/remove-shims.sh"
rc=0
OUT=$(bash "$NOLIB/remove-shims.sh" --root "$TMP/nolib-repo" --confirm 2>&1) || rc=$?
assert_eq "a missing scripts/lib/version.sh exits 2" 2 "$rc"
assert_not_contains "and prints no price" "$OUT" "=== remove-shims"

READY="$TMP/ready"
build_ready_repo "$READY"

rc=0
OUT=$(bash "$SCRIPT" --root "$READY" --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "no --confirm exits 1" 1 "$rc"
assert_contains "and prints what removal costs" "$OUT" "InstructionsLoaded"
assert_contains "and prints the record's pointer" "$OUT" "  - **Pointer**: "
assert_not_contains "and stops at the end of the pointer bullet" "$OUT" "**As of**"
assert_contains "and says it is not confirmed" "$OUT" "Not confirmed"
assert_eq "and the repository is untouched" "" "$(cd "$READY" && git status --porcelain)"

PRICE_STUB="$(make_stub "$TMP/price-stub")"
cp "$SCRIPT" "$PRICE_STUB/scripts/remove-shims.sh"
cat >"$PRICE_STUB/reference/sources.md" <<'EOF'
# Sources

## What shim removal costs

A lead-in the price leaves out.

The decision, first line,
and its second line.

- **Pointer**: for the topic, see <https://example.com/page#section>;
  a continuation line.
- **As of**: 2026-01-01
- **Recheck trigger**: an event.

## The next section

Text the price never reaches.
EOF
EXPECTED_PRICE="$(printf '%s\n' \
  "What removing the shims costs (reference/sources.md, 'What shim removal costs'):" \
  "  The decision, first line," \
  "  and its second line." \
  "" \
  "  - **Pointer**: for the topic, see <https://example.com/page#section>;" \
  "    a continuation line.")"
OUT=$(bash "$PRICE_STUB/scripts/remove-shims.sh" --root "$READY" --installed-plugins \
  "$TMP/installed-current.json" --claude-bin "$TMP/bin/claude-met")
GOT_PRICE="$(printf '%s\n' "$OUT" |
  awk '/^What removing the shims costs/ { f = 1 } /^  Nested AGENTS.md files/ || /^Not confirmed/ { exit } f')"
assert_eq "the price is exactly the decision and its pointer" "$EXPECTED_PRICE" "$GOT_PRICE"

cat >"$PRICE_STUB/reference/sources.md" <<'EOF'
# Sources

## What shim removal costs

The decision, first line,
and its second line.

- **Pointer**: for the topic, see <https://example.com/page#section>;
  a continuation line.

A note after the record the price never reaches.
EOF
OUT=$(bash "$PRICE_STUB/scripts/remove-shims.sh" --root "$READY" --installed-plugins \
  "$TMP/installed-current.json" --claude-bin "$TMP/bin/claude-met")
GOT_PRICE="$(printf '%s\n' "$OUT" |
  awk '/^What removing the shims costs/ { f = 1 } /^  Nested AGENTS.md files/ || /^Not confirmed/ { exit } f')"
assert_eq "an unstamped pointer record's price ends at the pointer bullet" "$EXPECTED_PRICE" "$GOT_PRICE"

assert_contains "a nested AGENTS.md prices the write-trigger loss" "$OUT" \
  "Nested AGENTS.md files: 1. The nested write probe says: not yet run"
assert_contains "and names the record behind it" "$OUT" "'The nested write trigger'"

rc=0
OUT=$(bash "$SCRIPT" --root "$READY" --confirm --installed-plugins "$TMP/installed-stale.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a stale plugin version exits 1" 1 "$rc"
assert_contains "and names the plugin and the floor" "$OUT" "installed harness-memory is 0.12.8 (the lowest copy across every scope), below"
assert_eq "and removes nothing" "" "$(cd "$READY" && git status --porcelain)"

rc=0
OUT=$(bash "$SCRIPT" --root "$READY" --confirm --installed-plugins "$TMP/nope.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "an unreadable manifest exits 1" 1 "$rc"
assert_contains "and says an unread version is not a version" "$OUT" "An unread version is not"

rc=0
OUT=$(bash "$SCRIPT" --root "$READY" --confirm --installed-plugins "$TMP/installed-mixed.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a stale copy in another scope is not hidden by a newer one" 1 "$rc"
assert_contains "and the lowest installed version is the one reported" "$OUT" \
  "installed instruction-placement is 0.13.11 (the lowest copy across every scope)"
assert_eq "and removes nothing" "" "$(cd "$READY" && git status --porcelain)"

rc=0
OUT=$(bash "$SCRIPT" --root "$READY" --confirm --installed-plugins "$TMP/installed-0140.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "instruction-placement 0.14.0 is below the floor" 1 "$rc"
assert_contains "and the floor is named" "$OUT" "below the corrected-doctrine release 0.15.0"

rc=0
OUT=$(bash "$SCRIPT" --root "$READY" --confirm --installed-plugins "$TMP/installed-malformed.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "an unreadable copy beside a valid one refuses" 1 "$rc"
assert_contains "and says an unread version is not a version" "$OUT" "An unread version is not"
assert_eq "and removes nothing" "" "$(cd "$READY" && git status --porcelain)"

BLOCKED="$TMP/blocked"
build_ready_repo "$BLOCKED"
mkdir -p "$BLOCKED/tools"
# shellcheck disable=SC2016 # the fixture line is literal text; $root must not expand here
printf 'if [[ -f "$root/CLAUDE.md" ]]; then echo found; fi\n' >"$BLOCKED/tools/find-root.sh"
commit_all "$BLOCKED" "an unacknowledged path detector"

rc=0
OUT=$(bash "$SCRIPT" --root "$BLOCKED" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "an unmet condition exits 1" 1 "$rc"
assert_contains "and says the check refused it" "$OUT" "cutover-check reported a condition that is not [MET]"
assert_contains "and the check's own evidence is shown" "$OUT" "UNACKNOWLEDGED tools/find-root.sh"
assert_eq "and the repository still has its shims" "" "$(cd "$BLOCKED" && git status --porcelain)"

UNFINISHED="$TMP/unfinished"
build_ready_repo "$UNFINISHED"
printf '@AGENTS.md\n\nPlus Claude-only extensions.\n' >"$UNFINISHED/CLAUDE.md"
commit_all "$UNFINISHED" "content still in CLAUDE.md"

rc=0
OUT=$(bash "$SCRIPT" --root "$UNFINISHED" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "an unfinished migration exits 1" 1 "$rc"
assert_contains "and names the state it found" "$OUT" "both-with-content"
assert_eq "and removes nothing" "" "$(cd "$UNFINISHED" && git status --porcelain)"

ZERO="$TMP/zerobyte"
build_ready_repo "$ZERO"
printf '' >"$ZERO/AGENTS.md"
commit_all "$ZERO" "a zero-byte root AGENTS.md"

rc=0
OUT=$(bash "$SCRIPT" --root "$ZERO" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a zero-byte AGENTS.md exits 1" 1 "$rc"
assert_contains "and says it cannot be canaried" "$OUT" "cannot be canaried"
assert_eq "and removes nothing" "" "$(cd "$ZERO" && git status --porcelain)"
assert_contains "and names the shim-over-empty state, not content-in-claude" "$OUT" "shim-empty-target"

for form in dotslash crlf; do
  NONCANON="$TMP/noncanonical-$form"
  build_ready_repo "$NONCANON"
  if [[ "$form" == "dotslash" ]]; then
    printf '@./AGENTS.md\n' >"$NONCANON/svc/CLAUDE.md"
  else
    printf '@AGENTS.md\r\n' >"$NONCANON/svc/CLAUDE.md"
  fi
  commit_all "$NONCANON" "a noncanonical nested shim ($form)"

  rc=0
  OUT=$(bash "$SCRIPT" --root "$NONCANON" --confirm --installed-plugins "$TMP/installed-current.json" \
    --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
  assert_eq "a noncanonical shim ($form) exits 1" 1 "$rc"
  assert_contains "and names it as not the target shape ($form)" "$OUT" "svc is 'shim-noncanonical'"
  assert_eq "and removes nothing ($form)" "" "$(cd "$NONCANON" && git status --porcelain)"
done

NOLINE="$TMP/noline"
build_ready_repo "$NOLINE"
printf '# Service\n\n- a bullet\n- another bullet\n' >"$NOLINE/svc/AGENTS.md"
commit_all "$NOLINE" "a nested AGENTS.md with no canaryable line"

SHARED="$TMP/sharedline"
build_ready_repo "$SHARED"
printf '# Service\n\n%s\n' "$AGENTS_LINE" >"$SHARED/svc/AGENTS.md"
commit_all "$SHARED" "the nested AGENTS.md repeats the root's only long line"

rc=0
OUT=$(bash "$SCRIPT" --root "$SHARED" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a line an ancestor also carries is refused" 1 "$rc"
assert_contains "and says why the ancestor would answer for it" "$OUT" \
  "answered by the ancestor"
assert_eq "and nothing was removed first" "" "$(cd "$SHARED" && git status --porcelain)"

rc=0
OUT=$(bash "$SCRIPT" --root "$NOLINE" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a directory with no distinctive line exits 1" 1 "$rc"
assert_contains "and says so" "$OUT" "no line that is both distinctive and unique"
assert_eq "and removes nothing, including the root shim" "" "$(cd "$NOLINE" && git status --porcelain)"

rc=0
: >"$TMP/claude-args.log"
OUT=$(bash "$SCRIPT" --root "$READY" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a ready repository exits 0" 0 "$rc"
assert_contains "with a nested AGENTS.md the write probe runs" "$(cat "$TMP/claude-args.log")" "--tools Write"
assert_contains "and its NO-LOAD is priced before removal" "$OUT" \
  "The nested write probe says: NO-LOAD"
assert_contains "under the post-probe heading" "$OUT" "The price, now that the probe has run:"
assert_contains "the root shim is removed" "$OUT" "removed CLAUDE.md"
assert_contains "the nested shim is removed in the same run" "$OUT" "removed svc/CLAUDE.md"
assert_contains "the root canary returns the AGENTS.md line" "$OUT" ".: the AGENTS.md line came back"
assert_contains "the nested canary returns its own line" "$OUT" "svc: the AGENTS.md line came back"
assert_eq "and both files are gone from the worktree" "" \
  "$(ls "$READY/CLAUDE.md" "$READY/svc/CLAUDE.md" 2>/dev/null)"
STATUS="$(cd "$READY" && git status --porcelain)"
assert_contains "git sees the root deletion" "$STATUS" " D CLAUDE.md"
assert_contains "git sees the nested deletion" "$STATUS" " D svc/CLAUDE.md"
assert_not_contains "and nothing else changed: no token was written" "$STATUS" "AGENTS.md"
assert_eq "the root AGENTS.md is byte-identical" "$(printf '# Conventions\n\n%s\n' "$AGENTS_LINE")" \
  "$(cat "$READY/AGENTS.md")"
assert_eq "the nested AGENTS.md is byte-identical" "$(printf '# Service\n\n%s\n' "$NESTED_LINE")" \
  "$(cat "$READY/svc/AGENTS.md")"

FLAT="$TMP/flat"
make_repo "$FLAT"
printf '# Conventions\n\n%s\n' "$AGENTS_LINE" >"$FLAT/AGENTS.md"
printf '@AGENTS.md\n' >"$FLAT/CLAUDE.md"
printf 'A repository fixture.\n' >"$FLAT/README.md"
commit_all "$FLAT"
rc=0
: >"$TMP/claude-args.log"
OUT=$(bash "$SCRIPT" --root "$FLAT" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a flat ready repository exits 0" 0 "$rc"
assert_not_contains "and spends no write-probe turn" "$(cat "$TMP/claude-args.log")" "--tools Write"
assert_contains "because the probe was skipped" "$OUT" "--skip-write-probe: the probe did not run"
assert_not_contains "and no nested loss is priced" "$OUT" "Nested AGENTS.md files"

LOADS_REPO="$TMP/loads"
build_ready_repo "$LOADS_REPO"
LOADS_ARGS=("${CHECK_ARGS[@]:0:${#CHECK_ARGS[@]}-1}" "$TMP/bin/claude-loads")
rc=0
OUT=$(bash "$SCRIPT" --root "$LOADS_REPO" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-loads" "${LOADS_ARGS[@]}") || rc=$?
assert_eq "a LOADS repository exits 0" 0 "$rc"
assert_contains "the probe reports LOADS" "$OUT" "(not graded): LOADS."
assert_not_contains "and the price is not repeated after it" "$OUT" "The price, now that the probe has run:"

VENDORED="$TMP/vendored"
make_repo "$VENDORED"
printf '# Conventions\n\n%s\n' "$AGENTS_LINE" >"$VENDORED/AGENTS.md"
printf '@AGENTS.md\n' >"$VENDORED/CLAUDE.md"
printf 'node_modules/\n' >"$VENDORED/.gitignore"
commit_all "$VENDORED"
mkdir -p "$VENDORED/node_modules/pkg"
printf 'Vendored instructions.\n' >"$VENDORED/node_modules/pkg/AGENTS.md"
OUT=$(bash "$SCRIPT" --root "$VENDORED" --installed-plugins "$TMP/installed-current.json" 2>&1)
assert_not_contains "a vendored AGENTS.md prices no nested loss" "$OUT" "Nested AGENTS.md files"

NOSHIM="$TMP/nested-noshim"
build_ready_repo "$NOSHIM"
(cd "$NOSHIM" && git rm -q svc/CLAUDE.md && git commit -q -m "the nested directory is already agents-only")
OUT=$(bash "$SCRIPT" --root "$NOSHIM" --installed-plugins "$TMP/installed-current.json" 2>&1)
assert_not_contains "a nested AGENTS.md without a shim prices no nested loss" "$OUT" "Nested AGENTS.md files"

MISSING="$TMP/missing"
build_ready_repo "$MISSING"

rc=0
OUT=$(bash "$SCRIPT" --root "$MISSING" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-unmet" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a canary miss exits 1" 1 "$rc"
assert_contains "and says the AGENTS.md did not load" "$OUT" "clean NONE"
assert_contains "and says it restored the shims" "$OUT" "restored CLAUDE.md"
assert_contains "including the nested one" "$OUT" "restored svc/CLAUDE.md"
assert_eq "and the worktree is back where it started" "" "$(cd "$MISSING" && git status --porcelain)"
assert_eq "the root shim is one line again" "@AGENTS.md" "$(cat "$MISSING/CLAUDE.md")"
assert_eq "and so is the nested one" "@AGENTS.md" "$(cat "$MISSING/svc/CLAUDE.md")"

printf '#!/usr/bin/env bash\necho "fake CLI failure" >&2\nexit 7\n' >"$TMP/bin/claude-unreach"
chmod +x "$TMP/bin/claude-unreach"
UNREACHABLE="$TMP/unreachable"
build_ready_repo "$UNREACHABLE"

rc=0
OUT=$(bash "$SCRIPT" --root "$UNREACHABLE" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-unreach" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "an unmeasurable canary exits 1" 1 "$rc"
assert_contains "and reports UNREACH with the exit code" "$OUT" "UNREACH, the CLI exited 7"
assert_contains "and the cause the CLI printed" "$OUT" "UNREACH, the CLI exited 7: fake CLI failure"
assert_contains "and restores the shims" "$OUT" "restored CLAUDE.md"
assert_eq "leaving the worktree as it was" "" "$(cd "$UNREACHABLE" && git status --porcelain)"

HALF="$TMP/halfrestore"
build_ready_repo "$HALF"
# shellcheck disable=SC2016 # the fixture script's own text; it must expand when IT runs, not here
printf '#!/usr/bin/env bash\nrm -rf "$(git rev-parse --show-toplevel)/svc"\necho NONE\n' \
  >"$TMP/bin/claude-eats-svc"
chmod +x "$TMP/bin/claude-eats-svc"

rc=0
OUT=$(bash "$SCRIPT" --root "$HALF" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-eats-svc" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a restore that did not land still exits non-zero" 1 "$rc"
assert_contains "and names the file it could not put back" "$OUT" "COULD NOT RESTORE svc/CLAUDE.md"
assert_not_contains "and does not claim that one was restored" "$OUT" "  restored svc/CLAUDE.md"
assert_contains "and says so in the refusal" "$OUT" "shim(s) could NOT be put back"
assert_contains "while the shim it could restore is back" "$OUT" "restored CLAUDE.md"
assert_eq "and that one is byte-exact" "@AGENTS.md" "$(cat "$HALF/CLAUDE.md")"

ESCAPED="$TMP/escaped"
build_ready_repo "$ESCAPED"
TRICKY='Install to C:\tools\new\bin and run .*+?[x] before the first deploy of the day.' # portability-ok: a Windows path inside fixture text, not a GNU grep word boundary
printf '# Conventions\n\n%s\n' "$TRICKY" >"$ESCAPED/AGENTS.md"
printf '# Service\n\n%s\n' "$TRICKY" >"$ESCAPED/svc/AGENTS.md"
commit_all "$ESCAPED" "root and nested share a line full of escapes"

rc=0
OUT=$(bash "$SCRIPT" --root "$ESCAPED" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a shared line carrying backslashes is still rejected" 1 "$rc"
assert_contains "and says the ancestor would answer for it" "$OUT" "answered by the ancestor"
assert_eq "and nothing was removed" "" "$(cd "$ESCAPED" && git status --porcelain)"

UNTRACKED="$TMP/untracked"
build_ready_repo "$UNTRACKED"
mkdir -p "$UNTRACKED/mid/svc"
SHARED_LINE='The middle tier owns its own migrations and its own rollback windows.'
printf '# Mid\n\n%s\n' "$SHARED_LINE" >"$UNTRACKED/mid/AGENTS.md"
printf '# Mid service\n\n%s\n' "$SHARED_LINE" >"$UNTRACKED/mid/svc/AGENTS.md"
printf '@AGENTS.md\n' >"$UNTRACKED/mid/svc/CLAUDE.md"
printf 'mid/AGENTS.md\n' >"$UNTRACKED/.gitignore"
(cd "$UNTRACKED" && git add -A && git commit -q -m "an untracked intermediate AGENTS.md")

rc=0
OUT=$(bash "$SCRIPT" --root "$UNTRACKED" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "an untracked ancestor still blocks a shared line" 1 "$rc"
assert_contains "and says the ancestor would answer for it" "$OUT" "answered by the ancestor"
assert_eq "and nothing was removed" "" "$(cd "$UNTRACKED" && git status --porcelain --untracked-files=no)"

SYMLINKED="$TMP/symlinked"
build_ready_repo "$SYMLINKED"
mkdir -p "$SYMLINKED/mid"
SYM_LINE='The middle tier owns its own migrations and its own rollback windows.'
printf '# Mid\n\n%s\n' "$SYM_LINE" >"$SYMLINKED/mid/real-agents.md"
printf '# Service\n\n%s\n' "$SYM_LINE" >"$SYMLINKED/svc/AGENTS.md"
if ln -s real-agents.md "$SYMLINKED/mid/AGENTS.md" 2>/dev/null && [[ -f "$SYMLINKED/mid/AGENTS.md" ]]; then
  commit_all "$SYMLINKED" "a symlinked AGENTS.md shares the nested line"
  rc=0
  OUT=$(bash "$SCRIPT" --root "$SYMLINKED" --confirm --installed-plugins "$TMP/installed-current.json" \
    --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
  assert_eq "a symlinked AGENTS.md still blocks a shared line" 1 "$rc"
  assert_contains "and says the ancestor would answer for it" "$OUT" "answered by the ancestor"
else
  printf 'SKIP: symlink creation unavailable on this host (the case runs on Linux CI)\n'
fi

FAKEBIN="$TMP/fakefind"
mkdir -p "$FAKEBIN"
printf '#!/usr/bin/env bash\nexit 2\n' >"$FAKEBIN/find"
chmod +x "$FAKEBIN/find"
FINDFAIL="$TMP/findfail"
build_ready_repo "$FINDFAIL"
rc=0
OUT=$(PATH="$FAKEBIN:$PATH" bash "$SCRIPT" --root "$FINDFAIL" --confirm \
  --installed-plugins "$TMP/installed-current.json" --claude-bin "$TMP/bin/claude-met" \
  "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a failed walk is a refusal" 1 "$rc"
assert_contains "and says the walk failed" "$OUT" "the AGENTS.md walk failed"
assert_eq "and nothing was removed" "" "$(cd "$FINDFAIL" && git status --porcelain)"

printf '#!/usr/bin/env bash\nexit 0\n' >"$FAKEBIN/find"
chmod +x "$FAKEBIN/find"
EMPTYIDX="$TMP/emptyindex"
build_ready_repo "$EMPTYIDX"
rc=0
OUT=$(PATH="$FAKEBIN:$PATH" bash "$SCRIPT" --root "$EMPTYIDX" --confirm \
  --installed-plugins "$TMP/installed-current.json" --claude-bin "$TMP/bin/claude-met" \
  "${CHECK_ARGS[@]}") || rc=$?
assert_eq "an empty index is a refusal, not a clean sweep" 1 "$rc"
assert_contains "and names the file the index never saw" "$OUT" "is not in the canary index"
assert_eq "and nothing was removed either" "" "$(cd "$EMPTYIDX" && git status --porcelain)"
rm -rf "$FAKEBIN"

NODIR="$TMP/nodir"
build_ready_repo "$NODIR"
NODIR_STUB="$(make_stub "$TMP/nodir-stub")"
cp "$SCRIPT" "$NODIR_STUB/scripts/remove-shims.sh"
cp "$SCRIPT_DIR/cutover-check.sh" "$NODIR_STUB/scripts/cutover-check.sh"
cp "$REAL_SOURCES" "$NODIR_STUB/reference/sources.md"
printf '#!/usr/bin/env bash\nprintf "PATHDET\\tNONE\\nACTION\\tNONE\\n"\n' \
  >"$NODIR_STUB/scripts/plan-migration.sh"
chmod +x "$NODIR_STUB/scripts/plan-migration.sh"
rc=0
OUT=$(bash "$NODIR_STUB/scripts/remove-shims.sh" --root "$NODIR" --confirm \
  --installed-plugins "$TMP/installed-current.json" --claude-bin "$TMP/bin/claude-met" \
  "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a plan with no DIR row is a refusal, not success" 1 "$rc"
assert_contains "and says discovery did not report" "$OUT" "carries no DIR row"

PIPED="$TMP/piped"
build_ready_repo "$PIPED"
{ grep -q 'removed svc/CLAUDE.md'; } < <(bash "$SCRIPT" --root "$PIPED" --confirm \
  --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-unmet" "${CHECK_ARGS[@]}" 2>/dev/null)
wait "$!"
assert_eq "a reader that closes after a removal still leaves the shims in place" "" \
  "$(cd "$PIPED" && git status --porcelain)"
assert_eq "and the root shim is the import line again" "@AGENTS.md" "$(cat "$PIPED/CLAUDE.md")"
assert_eq "and so is the nested one" "@AGENTS.md" "$(cat "$PIPED/svc/CLAUDE.md")"

STAGED="$TMP/staged"
build_ready_repo "$STAGED"
printf '@AGENTS.md\n\nsomething staged\n' >"$STAGED/CLAUDE.md"
(cd "$STAGED" && git add CLAUDE.md)
rc=0
OUT=$(bash "$SCRIPT" --root "$STAGED" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-unmet" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a repository whose shim carries staged content is refused" 1 "$rc"
assert_contains "and named as not the target shape" "$OUT" "both-with-content"

rc=0
OUT=$(bash "$SCRIPT" --root "$READY" --confirm --installed-plugins "$TMP/installed-current.json" \
  --claude-bin "$TMP/bin/claude-met" "${CHECK_ARGS[@]}") || rc=$?
assert_eq "a de-shimmed repository exits 0" 0 "$rc"
assert_contains "and says there is nothing to remove" "$OUT" "Nothing to remove"

cat >"$TMP/bin/claude-ver" <<EOF
#!/usr/bin/env bash
if [[ "\${1:-}" == "--version" ]]; then
  printf 'version\n' >>"$TMP/ver-calls.log"
  if [[ "\${STUB_VERSION_RC:-0}" -ne 0 ]]; then
    exit "\$STUB_VERSION_RC"
  fi
  cat "$CLAUDE_VERSION_FIXTURE"
  exit 0
fi
printf '%s\n' "\$*" >>"$TMP/effort-args.log"
case " \$* " in
*" --tools Write "*) echo hello >sub/canary.txt; cat AGENTS.md ;;
*) cat AGENTS.md ;;
esac
EOF
chmod +x "$TMP/bin/claude-ver"

VER_CHECK_ARGS=("${CHECK_ARGS[@]:0:${#CHECK_ARGS[@]}-1}" "$TMP/bin/claude-ver")

EFF_DEFAULT="$TMP/eff-default"
build_ready_repo "$EFF_DEFAULT"
: >"$TMP/effort-args.log"
: >"$TMP/ver-calls.log"
rc=0
OUT=$(
  unset CLAUDE_CODE_EFFORT_LEVEL
  bash "$SCRIPT" --root "$EFF_DEFAULT" --confirm \
    --installed-plugins "$TMP/installed-current.json" --claude-bin "$TMP/bin/claude-ver" \
    "${VER_CHECK_ARGS[@]}"
) || rc=$?
assert_eq "default invocation without --effort exits 0" 0 "$rc"
assert_eq "default invocation invokes all 5 claude -p calls (3 cutover + 2 canary)" "5" \
  "$(wc -l <"$TMP/effort-args.log" | tr -d ' ')"
assert_eq "every default claude -p call receives --effort low" "0" \
  "$(grep -cv -- '--effort low' "$TMP/effort-args.log" || true)"
assert_contains "default invocation logs effort=low and cli_version" "$OUT" \
  "effort=low cli_version=2.1.353"
assert_eq "claude --version is captured once by cutover-check and once by remove-shims" "2" \
  "$(wc -l <"$TMP/ver-calls.log" | tr -d ' ')"

EFF_ENV="$TMP/eff-env"
build_ready_repo "$EFF_ENV"
: >"$TMP/effort-args.log"
rc=0
OUT=$(CLAUDE_CODE_EFFORT_LEVEL=medium bash "$SCRIPT" --root "$EFF_ENV" --confirm \
  --installed-plugins "$TMP/installed-current.json" --claude-bin "$TMP/bin/claude-ver" \
  "${VER_CHECK_ARGS[@]}") || rc=$?
assert_eq "env effort invocation exits 0" 0 "$rc"
assert_eq "env effort invocation invokes all 5 claude -p calls" "5" \
  "$(wc -l <"$TMP/effort-args.log" | tr -d ' ')"
assert_not_contains "env effort invocation does not force --effort on claude -p argv" \
  "$(cat "$TMP/effort-args.log")" "--effort"
assert_contains "env effort logs resolved CLAUDE_CODE_EFFORT_LEVEL" "$OUT" \
  "effort=medium cli_version=2.1.353"

EFF_HIGH="$TMP/eff-high"
build_ready_repo "$EFF_HIGH"
: >"$TMP/effort-args.log"
rc=0
OUT=$(
  unset CLAUDE_CODE_EFFORT_LEVEL
  bash "$SCRIPT" --root "$EFF_HIGH" --confirm --effort high \
    --installed-plugins "$TMP/installed-current.json" --claude-bin "$TMP/bin/claude-ver" \
    "${VER_CHECK_ARGS[@]}"
) || rc=$?
assert_eq "explicit --effort high override exits 0" 0 "$rc"
assert_eq "explicit --effort high invokes all 5 claude -p calls" "5" \
  "$(wc -l <"$TMP/effort-args.log" | tr -d ' ')"
assert_eq "every claude -p call receives --effort high" "0" \
  "$(grep -cv -- '--effort high' "$TMP/effort-args.log" || true)"
assert_not_contains "explicit --effort high does not pass --effort low" \
  "$(cat "$TMP/effort-args.log")" "--effort low"
assert_contains "explicit --effort high logs effort=high" "$OUT" \
  "effort=high cli_version=2.1.353"

EFF_MED="$TMP/eff-med"
build_ready_repo "$EFF_MED"
: >"$TMP/effort-args.log"
: >"$TMP/ver-calls.log"
rc=0
OUT=$(CLAUDE_CODE_EFFORT_LEVEL=high bash "$SCRIPT" --root "$EFF_MED" --confirm --effort medium \
  --installed-plugins "$TMP/installed-current.json" --claude-bin "$TMP/bin/claude-ver" \
  "${VER_CHECK_ARGS[@]}") || rc=$?
assert_eq "--effort medium override with env set exits 0" 0 "$rc"
assert_eq "--effort medium override invokes all 5 claude -p calls" "5" \
  "$(wc -l <"$TMP/effort-args.log" | tr -d ' ')"
assert_eq "every claude -p call receives --effort medium" "0" \
  "$(grep -cv -- '--effort medium' "$TMP/effort-args.log" || true)"
assert_contains "--effort medium logs effort=medium over env" "$OUT" \
  "effort=medium cli_version=2.1.353"

EFF_NOVER="$TMP/eff-nover"
build_ready_repo "$EFF_NOVER"
rc=0
OUT=$(
  unset CLAUDE_CODE_EFFORT_LEVEL
  STUB_VERSION_RC=1 bash "$SCRIPT" --root "$EFF_NOVER" \
    --confirm --installed-plugins "$TMP/installed-current.json" --claude-bin "$TMP/bin/claude-ver" \
    "${VER_CHECK_ARGS[@]}"
) || rc=$?
assert_eq "failing --version still exits 0" 0 "$rc"
assert_contains "failing --version falls back to cli_version=unknown with default effort=low" "$OUT" \
  "effort=low cli_version=unknown"

[[ -s "$UNKNOWN_COMMANDS" ]] && FAILED=$((FAILED + $(wc -l <"$UNKNOWN_COMMANDS")))

echo
if ((FAILED == 0)); then
  echo "All $CASE_NUM checks passed"
  exit 0
fi
echo "$FAILED/$CASE_NUM checks failed"
exit 1
