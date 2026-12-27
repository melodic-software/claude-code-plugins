#!/bin/sh
# shellcheck shell=bash
case "$0" in
  */*) here="${0%/*}" ;;
  *) here=. ;;
esac
runner="$here/tool-format.sh"
test -f "$runner" || runner="$here/../lib/git-hooks/tool-format.sh"
# shellcheck source=lib/git-hooks/tool-format.sh
. "$runner"
