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
exec sh "${src%/*}/../remote-entry.sh" pre-commit guardrails-remote-pre-commit-content "${src%/*}/../../plugins/guardrails/git-hooks/pre-commit-content.sh"
