#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SCRIPT="$SCRIPT_DIR/wsl-profile.sh"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

# shellcheck source=plugins/harness-config/lib/test-helpers.sh
source "${SCRIPT_DIR%/*/*/*}/lib/test-helpers.sh"

if ! command -v jq >/dev/null 2>&1; then
  echo "SKIP: jq not installed" >&2
  exit 0
fi

mkdir -p "$T/mnt/x/Users/Public" "$T/mnt/x/Users/someone" "$T/home/me"
echo "Linux version 5.15 Microsoft standard WSL2" >"$T/procv-wsl"
echo "Linux version 6.1 generic" >"$T/procv-plain"

run() { env -u WSL_DISTRO_NAME HOME="$T/home/me" TMPDIR="$T/session-tmp" WSL_PROFILE_TMPDIR="$T/tmp" WSL_PROFILE_MNT_ROOT="$T/mnt" "$@"; }

rc=0
run WSL_DISTRO_NAME=Distro WSL_PROFILE_PROC_VERSION="$T/procv-plain" bash "$SCRIPT" detect || rc=$?
assert_eq "WSL_DISTRO_NAME marks a WSL host" "0" "$rc"
rc=0
run WSL_PROFILE_PROC_VERSION="$T/procv-wsl" bash "$SCRIPT" detect || rc=$?
assert_eq "/proc/version naming Microsoft marks a WSL host" "0" "$rc"
rc=0
run WSL_PROFILE_PROC_VERSION="$T/procv-plain" bash "$SCRIPT" detect || rc=$?
assert_eq "a plain Linux host is not WSL" "1" "$rc"
rc=0
out="$(run WSL_PROFILE_PROC_VERSION="$T/procv-plain" bash "$SCRIPT" print 2>&1)" || rc=$?
assert_eq "print on a non-WSL host exits 1" "1" "$rc"
assert_contains "non-WSL print says the profile does not apply" "$out" "does not apply"

run WSL_PROFILE_PROC_VERSION="$T/procv-wsl" bash "$SCRIPT" print >"$T/profile.json" 2>/dev/null
assert_eq "print emits valid JSON" "0" "$(jq empty "$T/profile.json" >/dev/null 2>&1 && echo 0 || echo 1)"
assert_eq "TMPDIR is pinned from the environment" "$T/tmp" "$(jq -r '.env.TMPDIR' "$T/profile.json")"
assert_eq "a Linux secret store is a // Read deny" "true" \
  "$(jq --arg r "Read(/$T/home/me/.ssh/id_*)" '.permissions.deny | index($r) != null' "$T/profile.json")"
assert_eq "the Windows host config is a // Edit deny, Public skipped" "true" \
  "$(jq --arg r "Edit(/$T/mnt/x/Users/someone/.claude/**)" '.permissions.deny | index($r) != null' "$T/profile.json")"
assert_eq "no rule names the Public profile" "0" "$(jq '[.permissions.deny[] | select(test("Public"))] | length' "$T/profile.json")"
assert_eq "the shipped profile has no Write rule" "0" "$(jq '[.permissions.deny[] | select(startswith("Write("))] | length' "$T/profile.json")"
rc=0
bash "$SCRIPT" lint "$T/profile.json" >/dev/null || rc=$?
assert_eq "lint passes on the printed profile" "0" "$rc"

before="$(find "$T/home" "$T/mnt" | sort | md5sum)"
run WSL_PROFILE_PROC_VERSION="$T/procv-wsl" bash "$SCRIPT" print >/dev/null 2>&1
assert_eq "print leaves the filesystem unchanged" "$before" "$(find "$T/home" "$T/mnt" | sort | md5sum)"

out="$(run WSL_PROFILE_MNT_ROOT="$T/empty" WSL_PROFILE_PROC_VERSION="$T/procv-wsl" bash "$SCRIPT" print 2>/dev/null)"
assert_contains "missing Windows home falls back to placeholders" "$out" "<windows-user>"

printf '%s' '{"permissions":{"deny":["Write(//a/b/**)"]}}' >"$T/bad-write.json"
printf '%s' '{"permissions":{"deny":["Edit(/a/b/**)"]}}' >"$T/bad-slash.json"
printf '%s' '{"permissions":{"deny":["Read(~/.ssh/id_*)"]}}' >"$T/bad-tilde.json"
printf '%s' '{"permissions":{"deny":["Read(//a/b/**)","Edit(//a/c)"]}}' >"$T/good.json"
for f in bad-write bad-slash bad-tilde; do
  rc=0
  bash "$SCRIPT" lint "$T/$f.json" >/dev/null 2>&1 || rc=$?
  assert_eq "lint fails on $f" "1" "$rc"
done
rc=0
bash "$SCRIPT" lint "$T/good.json" >/dev/null || rc=$?
assert_eq "lint passes on // Read and Edit rules" "0" "$rc"

report_and_exit
