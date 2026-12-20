#!/usr/bin/env bash
set -uo pipefail

SCRIPT_DIR="$(builtin cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# shellcheck source=test-helpers.sh
source "$SCRIPT_DIR/test-helpers.sh"
# shellcheck source=resolve-scopes.sh
source "$SCRIPT_DIR/resolve-scopes.sh"

cd() {
  if [[ "$*" == "-P -- /linked/to/a/share" || "$*" == "-P -- /c/junction" || "$*" == "-P -- /deep/link/to/top" ]]; then
    PWD="$SHARE"
    [[ "$*" != *junction ]] || PWD=/c/deep/a/b/c
    [[ "$*" != *top ]] || PWD=/top
    # shellcheck disable=SC2329
    pwd() { printf '%s' "$PWD"; }
  else
    builtin cd "$@" || return
  fi
}

judge() {
  local want="$1" path="$2" base="$3" got=local
  FORM=$((FORM + 1))
  scopes::network_path "$path" "$base" && got=network
  if [[ "$got" == "$want" ]]; then
    pass "$OSTYPE: form $FORM is $want"
  else
    fail "$OSTYPE: form $FORM is $want" "got [$got] for $path under $base"
  fi
}

BASE=/c/work/project
SHARE=//host/files/project
up=../
up3=$up$up$up
up4=$up3$up
up5=$up3$up$up

for OSTYPE in msys cygwin linux-gnu darwin24; do
  FORM=0
  case "$OSTYPE" in
    msys | cygwin) windows=network autofs=local darwin=local procroot=network ;;
    linux*) windows=local autofs=network darwin=local procroot=network ;;
    *) windows=local autofs=network darwin=network procroot=local ;;
  esac
  for path in "//host/files" "\\\\host\\files" "/\\host\\files" "///host/files" "\\\\?\\C:\\x"; do
    judge network "$path" "$BASE"
  done
  for path in ./mkt mkt ../mkt . ./ "" .. "${up3}mkt" ".\\mkt" "..\\mkt" /srv/mkt /srv//mkt "C:\\mkt" C:/mkt \
    node /process/x /proca a/proc/b ./proc /c/proc /dev/null "/a b/*/c" ".//host/files"; do
    judge local "$path" "$BASE"
  done
  for path in /proc/x /PROC/x "\\proc\\x" /proc//x /./proc/x /usr/../proc/x C:/../proc/x "${up3}proc/x" \
    "${up5}proc/x" "a\\..\\..\\..\\..\\proc\\x" "\\??\\UNC\\host/share" /dev/fd/../../x /DEV/FD/x; do
    judge "$windows" "$path" "$BASE"
  done
  judge "$windows" "${up3}proc/x" C:/work/project
  for path in /c/a/../../x/proc/y a/../proc/x "a\\..\\PROC" /c/a/../??/x /c/a/../dev/fd/x; do
    judge "$windows" "$path" "$BASE"
  done
  for path in a/../x proc/../x ../proc/x ../../proc/x a/../dev/x a/../process; do
    judge local "$path" "$BASE"
  done
  judge local ./a/../x /c/work/proc
  judge "$windows" proc/x /
  judge "$windows" proc/x ""
  judge local ./proc/x .
  [[ ! -d /proc/self/root ]] || judge "$procroot" ./x /proc/self/root
  judge "$windows" "${up3}other/x" /linked/to/a/share
  for path in ./mkt ../mkt ""; do
    judge local "$path" "$SHARE"
  done
  judge local ./mkt "\\\\host\\files\\project"
  judge network "$SHARE/mkt" "$SHARE"
  judge "$windows" ../../other/mkt "$SHARE"
  judge "$windows" ../../other/mkt "\\\\host\\files\\project"
  judge "$windows" "${up3}host2/files2" "$SHARE"
  for path in /net /net/host/x /net//host "${up3}net/host/x" "a/${up4}net/x" /c/a/../../net/x; do
    judge "$autofs" "$path" "$BASE"
  done
  for path in /NET/host/x /Network/Servers/host/x /network/servers/host "${up3}Network/Servers/host" "b/${up4}NET/x"; do
    judge "$darwin" "$path" "$BASE"
  done
  for path in /netx/y /Network/x /Network /usr/net/x a/net/b ./net/x "${up}net/x" net/x ../../net/x; do
    judge local "$path" "$BASE"
  done
  judge "$windows" ../../proc/x /c/junction
  judge "$autofs" ../../net/x /c/junction
  judge local ../proc/x /c/junction
  judge local ../net/x /c/junction
  judge "$autofs" ../net/x /deep/link/to/top
  judge "$windows" ../proc/x /deep/link/to/top
  judge local ./net/x /deep/link/to/top
  for path in /proc/self/root /proc/self/root/net/host /proc/1/cwd/x /proc//self/root "${up3}proc/self/root/x" "a/${up4}proc/1/root"; do
    judge "$procroot" "$path" "$BASE"
  done
  for path in /proc/self/status /proc/self/rootx /proc/root /proc/self/cwdir; do
    judge "$windows" "$path" "$BASE"
  done
  for path in proc/self/root ./proc/1/cwd; do
    judge local "$path" "$BASE"
  done
  for path in "/Volumes/Macintosh HD/net/host/x" /volumes/disk/NET /Volumes/disk/Network/Servers/host "${up3}Volumes/disk/net/host" \
    /Volumes/disk/dir/net /System/Volumes/Data/net/host /system/volumes/data/Network/Servers/host "${up3}System/Volumes/Data/net"; do
    judge "$darwin" "$path" "$BASE"
  done
  for path in /Volumes/net /Volumes/disk/netx /Volumes/disk/Network Volumes/disk/net ./Volumes/disk/net /System/Volumes/net /System/Volumes/Data/netx System/Volumes/Data/net; do
    judge local "$path" "$BASE"
  done
done

report_and_exit
