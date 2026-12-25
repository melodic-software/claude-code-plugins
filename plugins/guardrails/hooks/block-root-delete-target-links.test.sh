#!/usr/bin/env bash

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=block-root-delete-target-fixtures.sh
source "$HOOK_DIR/block-root-delete-target-fixtures.sh"

RDT_HOMES=/home

while IFS='~' read -r rdt_want rdt_name rdt_cmd; do
  rdt_cmd="${rdt_cmd//@H/$RDT_HOMES}"
  rdt_cmd="${rdt_cmd//TREE/${RDT_TOP##*/}}"
  expect_both "same-command link: $rdt_name" "$rdt_want" "${RDT_CWD[@]}" --command "${rdt_cmd//HOMEDIR/\~}"
done <<'LIST'
2~the link with a trailing slash~ln -s @H/user /tmp/rdt-x; rm -rf /tmp/rdt-x/
2~a path below the link~ln -s @H/user /tmp/rdt-x; rm -rf /tmp/rdt-x/repo
2~a wildcard with a trailing slash that matches the link~ln -s @H/user /tmp/rdt-x-1; rm -rf /tmp/rdt-x-*/
2~a TMPDIR set before mktemp, then a climb~TMPDIR=@H/user; D=$(mktemp -d); rm -rf "$D/../repo"
2~an exported TMPDIR, then a climb~export TMPDIR=@H/user; D=$(mktemp -d); rm -rf "$D/../repo"
0~a climb inside the temp root~D=$(mktemp -d); rm -rf "$D/../rdt-other"
0~a system folder name below a known mktemp folder~D=$(mktemp -d); rm -rf "$D/etc"
0~a system folder name below an unknown name~rm -rf "$D/etc"
0~an unrelated link~ln -s a b; rm -rf /tmp/rdt-probe-1
0~the link itself~ln -s @H/user /tmp/rdt-x; rm -rf /tmp/rdt-x
0~a wildcard that removes only the link~ln -s @H/user /tmp/rdt-x-1; rm -rf /tmp/rdt-x-*
0~a folder that holds a link~D=$(mktemp -d); ln -s "$PWD/src" "$D/src"; rm -rf "$D"
0~a link into the working tree~ln -s "$PWD/rdt-none" /tmp/rdt-x; rm -rf /tmp/rdt-x/
2~a link to the working tree~ln -s "$PWD" /tmp/rdt-x; rm -rf /tmp/rdt-x/
0~a delete before the link is made~rm -rf /tmp/rdt-x/; ln -s @H/user /tmp/rdt-x
2~a delete that a loop runs again after the link~for i in 1 2; do rm -rf /tmp/rdt-x/; ln -s @H/user /tmp/rdt-x; done
2~a function called after the link~f() { rm -rf "$1"; }; ln -s @H/user /tmp/rdt-x; f /tmp/rdt-x/
2~everything below the link~ln -sfn @H/user /tmp/rdt-x && rm -rf /tmp/rdt-x/*
2~a chain of two links~ln -s @H/user /tmp/rdt-a; ln -s rdt-a /tmp/rdt-b; rm -rf /tmp/rdt-b/
0~a link to itself~ln -s /tmp/rdt-x /tmp/rdt-x; rm -rf /tmp/rdt-x/
2~a cd through the link~ln -s @H/user /tmp/rdt-x; cd /tmp/rdt-x && rm -rf repo
2~a climb behind the link~ln -s @H/user /tmp/rdt-x; rm -rf /tmp/rdt-x/../other
2~a link named from its folder~cd /tmp && ln -s @H/user rdt-x; rm -rf /tmp/rdt-x/
2~a link made in a named folder~ln -s @H/user /tmp/rdt-d/; rm -rf /tmp/rdt-d/user/
0~the folder of such a link~ln -s @H/user /tmp/rdt-d/; rm -rf /tmp/rdt-d/
2~-t with several targets~ln -s @H/user @H/b -t /tmp/rdt-d; rm -rf /tmp/rdt-d/b/
2~--target-directory~ln --symbolic --target-directory=/tmp/rdt-d @H/user; rm -rf /tmp/rdt-d/*/
2~a link without a name~ln -s /opt/rdt-user; rm -rf ./rdt-user/
2~-T~ln -sT @H/user /tmp/rdt-x; rm -rf /tmp/rdt-x/
2~-S with a suffix~ln -S .bak -s @H/user /tmp/rdt-x; rm -rf /tmp/rdt-x/
2~-r, read from the working directory~ln -sr ../rdt-other /tmp/rdt-x; rm -rf /tmp/rdt-x/
2~a relative target, read from the folder of the link~ln -s ..@H/user /tmp/rdt-x; rm -rf /tmp/rdt-x/
0~a hard link~ln @H/user /tmp/rdt-x; rm -rf /tmp/rdt-x/
2~a target from an unknown name~ln -s "$REPO" /tmp/rdt-x; rm -rf /tmp/rdt-x/
2~a link below an unknown name~ln -s @H/user "$D/x"; rm -rf "${D}/x/"
2~a link below a mktemp folder~D=$(mktemp -d); ln -s @H/user "$D/abc"; rm -rf "$D/abc/repo"
2~a link below a mktemp folder with a system folder name~D=$(mktemp -d); ln -s @H/user "$D/lib"; rm -rf "$D/lib/repo"
0~a link in a mktemp folder, then a wildcard there~D=$(mktemp -d); ln -s /usr/bin/git "$D"; rm -rf "$D"/out*
2~a target written with a tilde~ln -s HOMEDIR /tmp/rdt-x; rm -rf /tmp/rdt-x/
2~a brace word~ln -s {@H/user,/tmp/rdt-x}; rm -rf /tmp/rdt-x/
2~a loop over link names~for n in a b; do ln -s @H/$n /tmp/rdt-$n; done; rm -rf /tmp/rdt-b/
2~find through the link~ln -s @H/user /tmp/rdt-x; find /tmp/rdt-x/ -delete
2~python3 through the link~ln -s @H/user /tmp/rdt-x; python3 -c 'import shutil; shutil.rmtree("/tmp/rdt-x/repo")'
2~a nested shell~bash -c 'ln -s @H/user /tmp/rdt-x; rm -rf /tmp/rdt-x/'
2~sudo~sudo ln -s @H/user /tmp/rdt-x; rm -rf /tmp/rdt-x/
2~a link to the root~ln -s / /tmp/rdt-x; rm -rf /tmp/rdt-x/
2~the working tree linked into a named folder~ln -s "$PWD" /tmp/rdt-d/; rm -rf /tmp/rdt-d/TREE/
2~the braced working tree with a slash linked into a named folder~ln -s "${PWD}/" /tmp/rdt-d/; rm -rf /tmp/rdt-d/TREE/
2~the working tree linked into a mktemp folder~D=$(mktemp -d); ln -s "$PWD" "$D"; rm -rf "$D/TREE/"
0~another name beside the linked working tree~ln -s "$PWD" /tmp/rdt-d/; rm -rf /tmp/rdt-d/rdt-other/
0~a link in another mktemp folder~A=$(mktemp -d); B=$(mktemp -d); ln -s "$PWD" "$A/repo"; rm -rf "$B/repo/"
0~the folder form in another mktemp folder~A=$(mktemp -d); B="$(mktemp -d)"; ln -s "$PWD" "$A"; rm -rf "${B:?}/TREE/"
2~a link in the same one of two mktemp folders~A=$(mktemp -d); B=$(mktemp -d); ln -s "$PWD" "$A/repo"; rm -rf "${A}/repo/"
2~a second name for the mktemp folder~A=$(mktemp -d); B=$A; ln -s "$PWD" "$A/repo"; rm -rf "$B/repo/"
2~a mktemp name that is set again to the other folder~A=$(mktemp -d); B=$(mktemp -d); B=$A; ln -s "$PWD" "$A/repo"; rm -rf "$B/repo/"
2~a loop name for the mktemp folder~A=$(mktemp -d); B=$(mktemp -d); ln -s "$PWD" "$A/repo"; for B in "$A"; do rm -rf "$B/repo/"; done
2~a link from one mktemp folder to the other~A=$(mktemp -d); B=$(mktemp -d); ln -s "$PWD" "$A/repo"; ln -s "$A" "$B/a"; rm -rf "$B/a/repo/"
2~a wildcard over a mktemp folder inside the other~A=$(mktemp -d); B=$(mktemp -d "$A/rdt-XXXXXX"); ln -s "$PWD" "$B/repo"; rm -rf "$A"/*/repo/
2~a wildcard over all mktemp folders~A=$(mktemp -d /tmp/rdt-XXXXXX); ln -s "$PWD" "$A/repo"; rm -rf /tmp/rdt-*/repo/
LIST

guard_invoke "${RDT_CWD[@]}" --command "ln -s $RDT_HOMES/user /tmp/rdt-x; rm -rf /tmp/rdt-x/repo"
assert_contains "same-command link: the refusal names both paths" "$GUARD_ERR" "'$RDT_HOMES/user/repo' (the operand '/tmp/rdt-x/repo')"

rdt_finish
