#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 1
trap 'rm -rf -- "$TEST_TMPDIR"' EXIT
export HOME="$TEST_TMPDIR" GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_COUNT=0
# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"
# shellcheck source=lib/worktree-facts.sh
source "$SCRIPT_DIR/lib/worktree-facts.sh"
# shellcheck source=lib/worktree-recovery.sh
source "$SCRIPT_DIR/lib/worktree-recovery.sh"
# shellcheck source=lib/worktree-recovery-unregistered.sh
source "$SCRIPT_DIR/lib/worktree-recovery-unregistered.sh"
with_timeout() {
  [[ "$1" == 120 && "$2" == gzip ]] || return 1
  shift 2
  gzip "$@"
}
old=1577836800
exists() { [[ -e "$1" || -L "$1" ]] && printf yes || printf no; }

unreg_dir="$TEST_TMPDIR/unreg-archives"
unreg_src="$TEST_TMPDIR/unreg-src"
mkdir -p "$unreg_src/folder/sub"
printf 'folder-payload\n' >"$unreg_src/folder/sub/note.txt"
printf 'file-payload\n' >"$unreg_src/loose.txt"
fp_file_before="$(recovery_unregistered_fingerprint "$unreg_src/loose.txt" file)"
fp_dir_before="$(recovery_unregistered_fingerprint "$unreg_src/folder" dir)"
recovery_write_unregistered "$unreg_src/loose.txt" file "$unreg_dir" "$old" 2 1
assert_exit "recovery_write_unregistered archives a loose file" 0 "$?"
unreg_file_arch="$RECOVERY_ARCHIVE"
assert_eq "unregistered file archive validates via recovery_unregistered_valid" yes \
  "$(recovery_unregistered_valid && printf yes || printf no)"
assert_eq "unregistered file archive preserves loose.txt contents" "file-payload" \
  "$(tar -xzOf "$unreg_file_arch" loose.txt 2>/dev/null)"
assert_contains "unregistered file archive MANIFEST.txt records kind file" \
  "$(tar -xzOf "$unreg_file_arch" MANIFEST.txt 2>/dev/null)" $'kind\tfile'
recovery_write_unregistered "$unreg_src/folder" dir "$unreg_dir" "$old" 2 1
assert_exit "recovery_write_unregistered archives a non-empty folder" 0 "$?"
unreg_dir_arch="$RECOVERY_ARCHIVE"
assert_eq "unregistered dir archive validates via recovery_unregistered_valid" yes \
  "$(recovery_unregistered_valid && printf yes || printf no)"
assert_eq "unregistered dir archive preserves nested sub/note.txt" "folder-payload" \
  "$(tar -xzOf "$unreg_dir_arch" sub/note.txt 2>/dev/null)"

mode_of() {
  python3 -I -c 'import os, stat, sys; print(oct(stat.S_IMODE(os.lstat(sys.argv[1]).st_mode))[2:])' "$1"
}

mkdir -p "$unreg_src/scratch-empty/empty-state/nested-empty" "$unreg_src/mixed-tree/private-dir/empty-leaf"
printf 'mixed-payload\n' >"$unreg_src/mixed-tree/private-dir/data.txt"
chmod 700 "$unreg_src/scratch-empty/empty-state" "$unreg_src/mixed-tree/private-dir"
chmod 750 "$unreg_src/mixed-tree/private-dir/empty-leaf"

recovery_write_unregistered "$unreg_src/scratch-empty" dir "$unreg_dir" "$((old + 10))" 2 1
assert_exit "recovery_write_unregistered archives folder containing only empty subdirs" 0 "$?"
empty_sub_arch="$RECOVERY_ARCHIVE"
assert_eq "empty-subdir archive lists MANIFEST.txt and both empty directories" \
  $'MANIFEST.txt\nempty-state/\nempty-state/nested-empty/' \
  "$(tar -tzf "$empty_sub_arch" 2>/dev/null)"
extract_empty="$TEST_TMPDIR/extract-empty"
mkdir -p "$extract_empty"
tar -xzpf "$empty_sub_arch" -C "$extract_empty"
assert_eq "extracted empty subdir exists with preserved 700 mode" "yes:700" \
  "$([[ -d "$extract_empty/empty-state/nested-empty" ]] && printf yes || printf no):$(mode_of "$extract_empty/empty-state")"

recovery_write_unregistered "$unreg_src/mixed-tree" dir "$unreg_dir" "$((old + 11))" 2 1
assert_exit "recovery_write_unregistered archives mixed tree without duplicating files" 0 "$?"
mixed_arch="$RECOVERY_ARCHIVE"
assert_eq "mixed archive preserves directory entries, empty leaf, and single file entry" \
  $'MANIFEST.txt\nprivate-dir/\nprivate-dir/data.txt\nprivate-dir/empty-leaf/' \
  "$(tar -tzf "$mixed_arch" 2>/dev/null)"
extract_mixed="$TEST_TMPDIR/extract-mixed"
mkdir -p "$extract_mixed"
tar -xzpf "$mixed_arch" -C "$extract_mixed"
assert_eq "extracted mixed tree preserves permissions and empty leaf dir" "mixed-payload:700:750" \
  "$(cat "$extract_mixed/private-dir/data.txt"):$(mode_of "$extract_mixed/private-dir"):$(mode_of "$extract_mixed/private-dir/empty-leaf")"
rm -f -- "$empty_sub_arch" "$mixed_arch"

mkdir -p "$unreg_src/bare-empty"
recovery_write_unregistered "$unreg_src/bare-empty" dir "$unreg_dir" "$((old + 12))" 2 1
assert_exit "recovery_write_unregistered archives a folder with no entries" 0 "$?"
assert_eq "no-entry archive lists only MANIFEST.txt" "MANIFEST.txt" "$(tar -tzf "$RECOVERY_ARCHIVE" 2>/dev/null)"
rm -f -- "$RECOVERY_ARCHIVE"

printf 'edited\n' >>"$unreg_src/loose.txt"
printf 'edited\n' >>"$unreg_src/folder/sub/note.txt"
assert_not_contains "unregistered file fingerprint detects post-archive edit" \
  "$(recovery_unregistered_fingerprint "$unreg_src/loose.txt" file)" "$fp_file_before"
assert_not_contains "unregistered dir fingerprint detects post-archive edit" \
  "$(recovery_unregistered_fingerprint "$unreg_src/folder" dir)" "$fp_dir_before"

if mkfifo "$unreg_src/folder/pipe" 2>/dev/null; then
  if recovery_write_unregistered "$unreg_src/folder" dir "$unreg_dir" "$((old + 1))" 2 1; then
    _fail_with "unregistered fifo" "archived a directory holding a FIFO"
  else
    pass "recovery_write_unregistered fails closed on special files (FIFO)"
  fi
  rm -f "$unreg_src/folder/pipe"
fi

unreg_big="$unreg_src/big.bin"
python3 -I -c 'import os, sys; open(sys.argv[1], "wb").write(os.urandom(1572864))' "$unreg_big"
if recovery_write_unregistered "$unreg_big" file "$unreg_dir" "$((old + 2))" 1 1; then
  _fail_with "unregistered size cap" "wrote an archive exceeding max_mib"
else
  assert_eq "unregistered archive over max_mib reports archive-too-large" "archive-too-large" "$RECOVERY_REASON"
fi

touch -d "@$old" "$unreg_file_arch" "$unreg_dir_arch"
printf 'keep-me\n' >"$unreg_dir/unrelated.tar.gz"
touch -d "@$old" "$unreg_dir/unrelated.tar.gz"
recovery_expire_unregistered "$unreg_dir" "$((old + 30 * 86400))"
assert_eq "unregistered archives survive exactly 30 days" "yes yes" \
  "$(exists "$unreg_file_arch") $(exists "$unreg_dir_arch")"
recovery_expire_unregistered "$unreg_dir" "$((old + 30 * 86400 + 1))"
assert_eq "unregistered archives expire after 30 days while unrelated file survives" "no no yes" \
  "$(exists "$unreg_file_arch") $(exists "$unreg_dir_arch") $(exists "$unreg_dir/unrelated.tar.gz")"

[[ $FAILED -eq 0 ]]
