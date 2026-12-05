#!/bin/sh
# shellcheck shell=sh
src=$0
while :; do
  case "$src" in
    *\\*) src="${src%%\\*}/${src#*\\}" ;;
    *) break ;;
  esac
done
case "$src" in
  */info/lefthook-remotes/*) ;;
  *) exit 0 ;;
esac
exec sh "${src%/*}/../remote-entry.sh" pre-commit actionlint-remote-lint "${src%/*}/../../plugins/actionlint/git-hooks/lint.sh"
