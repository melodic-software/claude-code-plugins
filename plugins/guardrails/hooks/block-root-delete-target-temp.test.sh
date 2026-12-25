#!/usr/bin/env bash

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TEST_TMPDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$TEST_TMPDIR"' EXIT
# shellcheck source=block-root-delete-target-fixtures.sh
source "$HOOK_DIR/block-root-delete-target-fixtures.sh"

while IFS='|' read -r rdt_want rdt_name rdt_cmd; do
  [[ -n "$rdt_cmd" ]] || continue
  printf -v rdt_cmd '%b' "$rdt_cmd"
  expect_both "mktemp: $rdt_name" "$rdt_want" "${RDT_CWD[@]}" --command "$rdt_cmd"
done <<'EOF'
0|a quoted here-doc written into the folder|D=$(mktemp -d); cat > $D/scan.py <<'E'\nprint(1)\nE\nrm -r $D
0|a python3 here-doc before mktemp|python3 - <<'E'\nprint(1)\nE\nD=$(mktemp -d)\nrm -r "$D"
0|a cd on its own before mktemp|cd /some/dir; D=$(mktemp -d); rm -rf "$D"
0|a cd chained up to the delete|cd /some/dir && D=$(mktemp -d) && rm -rf "$D"
2|a cd that may skip mktemp|cd /some/dir && D=$(mktemp -d); rm -rf "$D"
2|a cd that may skip mktemp, delete on the next line|cd /some/dir && D=$(mktemp -d)\nrm -r "$D"
2|a delete after a semicolon on the line that opens a heredoc|cd /some/dir && D=$(mktemp -d) && cat > x <<'E'; rm -rf "$D"\nb\nE
2|a delete after an or on the line that opens a heredoc|cd /some/dir && D=$(mktemp -d) && cat > x <<'E' \0174\0174 rm -rf "$D"\nb\nE
0|a delete chained on the line that opens a heredoc|cd /some/dir && D=$(mktemp -d) && cat > x <<'E' && rm -rf "$D"\nb\nE
2|a delete that runs when the cd fails|cd /some/dir && D=$(mktemp -d) \0174\0174 rm -rf "$D"
2|a group a failed redirect skips|{ D=$(mktemp -d); } > /some/dir/x; rm -rf "$D"
2|a slash behind a name that may be empty|D=$(mktemp -d); rm -rf "$D/"
2|a glob behind a name that may be empty|D=$(mktemp -d); rm -rf "$D"/*
0|a path behind an unquoted name that may be empty|D=$(mktemp -d); rm -rf $D/x
2|a slash behind an unquoted name in braces|D=$(mktemp -d); rm -rf ${D}/
0|a slash behind a folder in a mktemp folder|D=$(mktemp -d); rm -rf "$D/rdt-none/"
0|a slash behind a name in a chain|D=$(mktemp -d) && rm -rf "$D/"
2|a glob behind a name beside a here-doc|D=$(mktemp -d); cat > $D/a <<'E'\nx\nE\nrm -rf "$D"/*
2|a relative template, then a cd|D=$(mktemp -d build.XXXXXX); cd /some/dir; rm -r "$D"
2|the name never set beside a here-doc|cat > x <<'E'\nx\nE\nrm -rf "$D"
2|set again after the here-doc|D=$(mktemp -d); cat > $D/a <<'E'\nx\nE\nD=/\nrm -r $D
2|set in a branch|x && D=$(mktemp -d); cat > a <<'E'\nx\nE\nrm -r $D
2|set in a subshell|(D=$(mktemp -d)); cat > a <<'E'\nx\nE\nrm -r $D
0|an unquoted here-doc with a substitution|D=$(mktemp -d); cat > $D/a <<E\n$(date)\nE\nrm -r $D
0|a subshell between mktemp and the delete|T=$(mktemp -d); (cd $T && ls); rm -rf $T
0|an if between mktemp and the delete|T=$(mktemp -d); if ls $T; then echo y; fi; rm -r $T
0|a template with a folder part|T=$(mktemp -d /var/tmp/x.XXXX); ls $T; rm -rf $T
0|an unrelated export before the delete|T=/var/tmp/x; export TMPDIR=/var/tmp; rm -rf $T
0|a delete inside a function that reads an outer name|d=/var/tmp/v-1; v() { rm -rf $d; mkdir $d; }; v
0|a path below a set name|T=/var/tmp/x; rm -rf "$T/a" "${T}/b"
2|a name that is never set|(cd /var/tmp && ls); rm -rf $T
2|a name set to the root|T=/; (cd /var/tmp && ls); rm -rf $T
2|a name set to the home folder|T=$HOME; if ls $T; then echo y; fi; rm -rf $T
2|a second value, the root|T=/var/tmp/x; T=/; rm -rf $T
2|a root value from only one branch|T=/var/tmp/x; if ls; then T=/; fi; rm -rf $T
2|a root value from a function|T=/var/tmp/x; f() { T=/; }; f; rm -rf $T
2|a value read from input|T=/var/tmp/x; read -r T; rm -rf $T
2|an outer name behind a local one|T=/; f() { local T=/var/tmp/x; }; f; rm -rf $T
2|a function argument that is the root|f() { rm -rf "$1"; }; f /var/tmp/x; f /
2|a copy that is a system folder when mktemp fails|T=$(mktemp -d); R=$T/etc; rm -rf "$R"
2|a copy that is the root when mktemp fails|T=$(mktemp -d); D="$T/"; rm -rf "$D"
2|an argument that is a system folder when mktemp fails|f() { rm -rf "$1"; }; T=$(mktemp -d); f "$T/etc"
2|a copy whose success hides a failed mktemp|B=$(mktemp -d); A=$B && rm -rf "$A/"
2|a mktemp before another substitution|A=$(mktemp -d) C=$(date) && rm -rf "$A/"
2|a value given only to one function call|T=/var/tmp/x; f() { rm -rf "$T"; }; T=/ f
2|a function defined again in a subshell|T=/var/tmp/x; f() { T=/; }; (f() { :; }); f; rm -rf $T
2|a function with a body per branch|T=/var/tmp/x; if c; then f() { T=/; }; else f() { T=/var/tmp/y; }; fi; f; rm -rf $T
2|a path that climbs out of a set name|T=/var/tmp/x; rm -rf "$T/../../.."
2|printf with -v held in a name|O=-v; S=/var/tmp/x; printf $O S /; rm -rf $S
2|printf with -v in dollar quotes|S=/var/tmp/x; printf $'-v' S /; rm -rf $S
2|printf with an unknown first word|S=/var/tmp/x; printf $O S /; rm -rf $S
0|printf of a known name|S=/var/tmp/x; printf "$S\\n"; rm -rf $S
2|a system glob behind a name that may be empty|D=$(mktemp -d); rm -rf "$D"/lib*
2|a system glob behind an unquoted name|D=$(mktemp -d); rm -rf $D/e*
2|a question mark behind a name that may be empty|D=$(mktemp -d); rm -rf "$D"/us?
2|a climb behind a name that may be empty|D=$(mktemp -d); rm -rf "$D"/x/../etc
2|functions called through a loop name|T=/var/tmp/x; a() { T=/; }; b() { :; }; for s in a b; do $s; done; rm -rf $T
2|a function called through a wrapper|T=/var/tmp/x; run() { "$@"; }; a() { T=/; }; run a; rm -rf $T
2|a deleting function called again through a loop name|T=/var/tmp/x; f() { rm -rf $T; }; g() { :; }; f; T=/; for s in f g; do $s; done
2|command -p read|T=/var/tmp/x; command -p read -r T; rm -rf $T
2|command -- read|T=/var/tmp/x; command -- read T; rm -rf $T
2|command -p eval|T=/var/tmp/x; command -p eval "$c"; rm -rf $T
2|command with an option held in a name|T=/var/tmp/x; o=-p; command $o read -r T; rm -rf $T
0|command -v of a tool|T=/var/tmp/x; command -v read; rm -rf $T
2|a function that calls itself up to the root|f() { rm -rf "$1"; f "$1/.."; }; f /var/tmp/a/b/c/d/e
2|an argument after a name that may be empty|f() { rm -rf "$2"; }; f $V /var/tmp/x /
2|an argument after a substitution|f() { rm -rf "$2"; }; f $(ls) /var/tmp/x /
2|an argument after a brace word|f() { rm -rf "$2"; }; f {a,/} /var/tmp/x
0|an argument after a quoted unknown name|f() { rm -rf "$2"; }; f "$V" /var/tmp/x
0|a function argument from mktemp|f() { rm -rf "$1"; }; D=$(mktemp -d); f $D
0|a printf format held in a name|F=%s; T=/var/tmp/x; printf $F T; rm -rf $T
0|a wildcard that matches no system folder when mktemp fails|D=$(mktemp -d); rm -rf "$D"/out*
0|a program called through a wrapper|T=/var/tmp/x; run() { "$@"; }; run ls -l; rm -rf $T
2|a read behind an empty name|T=/var/tmp/x; X=; $X read T; rm -rf $T
0|the second of two plain arguments|f() { rm -rf "$2"; }; f a /var/tmp/x
2|a name inside braces that is the root by then|T=/var/tmp/x; ls $T; T=/; rm -rf {$T,/var/tmp/y}
2|a path cut out of braces that is a system folder by then|T=/var/tmp; ls $T/etc; T=/; rm -rf $T/{etc,y}
0|names and braces below a set folder|T=/var/tmp/x; rm -rf $T/{a,b} "$T"/{c,d}
2|a dd target that is the root by then|T=/var/tmp/x; ls $T; T=/; dd if=a of=$T
2|a function from a sourced file|source ./lib.sh; T=/var/tmp/x; no_such_program_x; rm -rf $T
0|a program after a sourced file|source ./env.sh; T=/var/tmp/x; ls -l; rm -rf $T
2|an unknown command word after a sourced file|. ./lib.sh; T=/var/tmp/x; $GO; rm -rf $T
2|a lower-case name|typeset -l T; T=/VAR/TMP/x; rm -rf "$T"
2|an upper-case name|declare -u T; T=/var/tmp/x; rm -rf "$T"
0|a printed declaration|T=/var/tmp/x; declare -p T; rm -rf "$T"
2|a quoted let|T=/var/tmp/x; let 'T=7'; rm -rf "$T"
2|a function from eval|eval 'f() { T=/etc; }'; T=/var/tmp/x; f; rm -rf "$T"
2|a name reference made through command|command declare -n R=T; T=/var/tmp/x; R=/etc; rm -rf "$T"
2|a default set through another name|T=/var/tmp/x; r=T; : ${!r:=/etc}; rm -rf "$T"
2|a relative argument after a cd to the root|clean() { rm -rf "$1"; }; cd /; clean etc
0|a full path as argument after a cd|clean() { rm -rf "$1"; }; cd /; clean /var/tmp/x
2|a loop that moves to the parent folder|for d in a b; do rm -rf $d; cd ..; done
2|a value that arrives after many rounds|a=/var/tmp/x; b=$a; c=$a; d=$a; e=$a; f=$a; for i in 1 2 3 4 5 6 7 8; do rm -rf $f; f=$e; e=$d; d=$c; c=$b; b=$a; a=/; done
2|a trap that sets the name on a signal|T=/var/tmp/x; trap 'T=/' TERM; kill $$; rm -rf $T
0|a trap that cleans up on a signal|T=/var/tmp/x; trap 'rm -rf "$T"' EXIT INT TERM; rm -rf $T
2|a value set before a name that is empty|T=/var/tmp/x; T=/ $UNSET; rm -rf $T
2|a value set before a name set to nothing|X=; T=/var/tmp/x; T=/ $X; rm -rf $T
2|a value set before a substitution|T=/var/tmp/x; T=/ $(true); rm -rf $T
0|a value set for one program only|T=/var/tmp/x; T=/ ls; rm -rf $T
2|a group that a failed redirect of both streams skips|T=/; { T=/var/tmp/x; } >& /missing/f; rm -rf $T
0|a group whose errors join its output|{ T=/var/tmp/x; ls; } 2>&1; rm -rf $T
2|a function that a later round finds|T=/var/tmp/x; for i in 1 2; do f; rm -rf $T; f() { T=/; }; done
2|a trap that a later round finds|T=/var/tmp/x; for i in 1 2; do rm -rf "$T"; trap 'T=/' DEBUG; done
2|a separator that read sets|T=/var/tmp/x; read -r IFS <<< v; rm -rf $T
2|a separator that printf sets|T=/var/tmp/x; printf -v IFS v; rm -rf $T
2|a separator that a loop sets|T=/var/tmp/x; for IFS in v; do rm -rf $T; done
0|a separator for one read only|T=/var/tmp/x; while IFS= read -r l; do echo $l; done < f; rm -rf $T
2|a function that compgen runs|T=/var/tmp/x; f() { T=/; }; compgen -F f; rm -rf $T
2|a find target that find itself extends|T=/var/tmp/x; ls $T/; T=/; find -L $T -delete
2|a find target glued to its option|T=/var/tmp/x; ls $T; T=/; find -f$T -delete
2|a find target that feeds xargs|T=/var/tmp/x; find $T/ | cat; T=/; find -L $T | xargs rm -rf
0|a find target as written|T=/var/tmp/x; find $T -delete
2|a function that mapfile runs|T=/var/tmp/x; f() { T=/; }; mapfile -C f -c 1 a < b; rm -rf $T
0|lines read into a list|T=/var/tmp/x; mapfile -t a < b; rm -rf $T
2|a trap set by eval|eval 'trap "T=/" DEBUG'; T=/var/tmp/x; rm -rf $T
2|a separator set by eval|eval 'IFS=/'; T=/var/tmp/x; rm -rf $T
2|an older value behind a loop that may not run|T=/etc; A=$(mktemp -d); for T in $A; do :; done; rm -rf $T
0|a safe older value behind a loop that may not run|T=/var/tmp/x; A=$(mktemp -d); for T in $A; do :; done; rm -rf "$T"
0|a value behind a loop that runs|T=/etc; for T in /var/tmp/a /var/tmp/b; do :; done; rm -rf $T
2|an exported function in a nested shell|clean() { rm -rf "$1"; }; clean /var/tmp/x; export -f clean; bash -c 'clean /etc'
2|a function exported by declare|clean() { rm -rf "$1"; }; clean /var/tmp/x; declare -fx clean; echo /etc \0174 xargs bash -c 'clean "$1"' _
2|a function run as a coprocess|clean() { rm -rf "$1"; }; clean /var/tmp/x; coproc clean /etc
2|a function run by mapfile|clean() { rm -rf "$1"; }; clean /var/tmp/x; mapfile -C 'clean /etc' -c 1 a < b
0|a function that is only printed|clean() { rm -rf "$1"; }; declare -f clean; clean /var/tmp/x
2|a path below a value from another program|S=$(cat f); rm -rf $S/x
2|the temp folder of all sessions, named by the user number|T=/tmp/claude-$UID; rm -rf "$T"
0|a temp folder named by the process number|T=/tmp/probe-$$; mkdir $T; rm -rf "$T"
2|a home folder that the command sets|HOME=/etc; T=~/x; rm -rf "$T"
0|a temp folder variable set again later|rm -rf $TMPDIR/x; TMPDIR=/var/tmp/y make
2|a function named command|T=/var/tmp/x; command() { T=/; }; command ls; rm -rf $T
2|a negated group that a failed redirect skips|T=/; ! { T=/var/tmp/x; } > /missing/f && rm -rf $T
0|a here-doc for bash|D=$(mktemp -d); bash <<'E'\ntrue\nE\nrm -r $D
2|a here-doc run by eval|D=$(mktemp -d); eval "$(cat <<'E'\nD=/\nE\n)"\nrm -r $D
2|a here-doc run by source|D=$(mktemp -d); source /dev/stdin <<'E'\nD=/\nE\nrm -r $D
2|a here-doc body with a backticked delete|D=$(mktemp -d); cat > $D/a <<'E'\n`rm -rf /`\nE\nrm -r $D
2|a here-doc body with a delete in a substitution|D=$(mktemp -d); cat > $D/a <<'E'\n$(rm -rf /)\nE\nrm -r $D
2|a python3 here-doc that deletes the root|D=$(mktemp -d); python3 - <<'E'\nimport shutil\nshutil.rmtree('/')\nE\nrm -r $D
2|the name set to the root by a program in the here-doc|D=$(mktemp -d); python3 - <<'E'\nimport os\nos.system('D=/; rm -rf "$D"')\nE\nrm -r $D
2|a heredoc program deleting the name before it is bound here|python3 - <<'E'\nimport os\nos.system('rm -rf "$D"')\nE\nD=$(mktemp -d); rm -r $D
2|the name deleted by a program in the here-doc|D=$(mktemp -d); python3 - <<'E'\nimport os\nos.system('rm -rf "$D"')\nE
0|python3 unlinking its own temp file|python3 - <<'E'\nimport os, tempfile\nf = tempfile.NamedTemporaryFile(delete=False)\nos.unlink(f.name)\nE
0|python3 removing its own temp folder|python3 - <<'E'\nimport shutil, tempfile\nd = tempfile.mkdtemp()\nshutil.rmtree(d)\nE
EOF

while IFS='~' read -r rdt_want rdt_cmd; do
  expect_both "temp wildcard: $rdt_cmd" "$rdt_want" "${RDT_CWD[@]}" --command "$rdt_cmd"
done <<'EOF'
0~rm -rf /tmp/rdt-probe-none-*
0~rm -rf /var/tmp/rdt-probe-none-*
0~rm -rf /var/tmp/rdt-probe-none /var/tmp/rdt-probe-none-*
0~rm -rf /var/tmp/rdt-pro*none
0~rm -rf /var/tmp/rdt-probe-none.????
0~rm -rf /tmp/rdt-probe-none-[a-z]*
0~cd /tmp && rm -rf rdt-probe-none-*
2~rm -rf /var/tmp
2~rm -rf /var/tmp/*
2~rm -rf /tmp/?*
2~rm -rf /tmp/.*
2~rm -rf /tmp/.rdt-probe-none-*
2~rm -rf /tmp/[a-z]*
2~rm -rf /tmp/**
2~rm -rf "/tmp/a[b]"*
2~rm -rf /tmp/a"[b]"*
2~rm -rf '/tmp/a[b]'*
2~rm -rf '/tmp/a[b'*
2~rm -rf /tmp/a\[b\]*
2~rm -rf "/tmp/a[b]"*/
2~cd /tmp && rm -rf "a[b]"*
0~rm -rf /tmp/rdt-probe-none[b]*
0~rm -rf "/tmp/rdt-probe-none"*
0~rm -rf "/tmp"/rdt-probe-none-*
2~rm -rf /tmp/c*
2~rm -rf /tmp/claude-*
2~rm -rf /tmp/rdt-probe-none-* /tmp/*
2~rm -rf /tmp/rdt-probe-none-*/../../etc
2~rm -rf /tmp/x@(*)*
2~rm -rf /tmp/x#*
2~rm -rf /tm*
2~rm -rf /t*/rdt-probe-none-*
2~rm -rf /opt/rdt-probe-none-*
2~rm -rf ~/rdt-probe-none-*
2~git worktree remove --force /tmp/rdt-probe-none-*
EOF
RDT_TR="$TEST_TMPDIR/t/a/root"
mkdir -p "$RDT_TR/one-1" "$RDT_TR/one-2/sub" "$RDT_TR/clone-1/.git" "$RDT_TR/link-ok" "$RDT_TR/rec-1/.work/reaped" \
  "$RDT_TR/rec-1/.git" "$RDT_TR/pad"
touch "$RDT_TR/one-3" "$RDT_TR/one-4 x"
rdt_tr() {
  expect_both "temp root: $1" "$2" "${RDT_CWD[@]}" --command "$3" -- "TMPDIR=$RDT_TR"
}
rdt_tr 'a wildcard over plain entries allowed' 0 "rm -rf '$RDT_TR'/one-*"
rdt_tr 'a wildcard in the middle of the name allowed' 0 "rm -rf '$RDT_TR'/o*1"
rdt_tr 'a wildcard over plain folders with a trailing slash allowed' 0 "rm -rf '$RDT_TR'/one-*/"
rdt_tr 'a relative wildcard after a cd allowed' 0 "cd '$RDT_TR' && rm -rf one-*"
rdt_tr 'a wildcard matching a clone blocks' 2 "rm -rf '$RDT_TR'/clo*"
rdt_tr 'the clone written out blocks too' 2 "rm -rf '$RDT_TR/clone-1'"
rdt_tr 'a relative wildcard matching a clone blocks' 2 "cd '$RDT_TR' && rm -rf clo*"
rdt_tr 'a find started at a wildcard matching a clone blocks' 2 "find '$RDT_TR'/clo* -delete"
rdt_tr 'another case does not match a clone' 0 "rm -rf '$RDT_TR'/CLO*"
rdt_tr 'another case matches a clone under nocaseglob' 2 "shopt -s nocaseglob; rm -rf '$RDT_TR'/CLO*"
rdt_tr 'a wildcard matching a recovery store blocks' 2 "rm -rf '$RDT_TR'/rec*"
mkdir -p "$RDT_TR/q[b]1/.git" "$RDT_TR/qb1"
rdt_tr 'a quoted bracket beside a wildcard blocks' 2 "rm -rf '$RDT_TR/q[b]'*"
rdt_tr 'an unquoted bracket is a wildcard, allowed' 0 "rm -rf $RDT_TR/q[b]*"
rdt_tr 'the root glob blocks' 2 "rm -rf '$RDT_TR'/*"
rdt_tr "a wildcard reaching Claude Code's temp tree blocks" 2 "rm -rf '$RDT_TR'/clau*"
expect_both 'temp root: PS: a wildcard over plain entries allowed' 0 "${RDT_CWD[@]}" --tool PowerShell \
  --command "Remove-Item -Recurse -Force '$RDT_TR/one-*'" -- "TMPDIR=$RDT_TR"
expect_both 'temp root: PS: a wildcard matching a clone in another case blocks' 2 "${RDT_CWD[@]}" --tool PowerShell \
  --command "Remove-Item -Recurse -Force '$RDT_TR/CLO*'" -- "TMPDIR=$RDT_TR"
expect_both 'temp root: that is the scratchpad keeps refusing a wildcard' 2 \
  --payload "$(rdt_pl "rm -rf '$RDT_TR'/one-*" "$RDT_TOP" "$RDT_TR")" -- "TMPDIR=$RDT_TR"
if MSYS=winsymlinks:lnk ln -s "$RDT_TOP" "$RDT_TR/link-top" 2>/dev/null && [[ -L "$RDT_TR/link-top" ]]; then
  ln -s /opt "$RDT_TR/out-1"
  rdt_tr 'a wildcard over an outward symlink removes the link, allowed' 0 "rm -rf '$RDT_TR'/out-*"
  rdt_tr 'a wildcard over an outward symlink with a trailing slash blocks' 2 "rm -rf '$RDT_TR'/out-*/"
  rdt_tr 'another case does not match an outward symlink with a trailing slash' 0 "rm -rf '$RDT_TR'/OUT-*/"
  rdt_tr 'another case matches an outward symlink under nocaseglob' 2 "shopt -s nocaseglob; rm -rf '$RDT_TR'/OUT-*/"
  rdt_tr 'another case matches a path through an outward symlink under nocaseglob' 2 "shopt -s nocaseglob; rm -rf '$RDT_TR'/OUT-*/x"
  expect_both 'temp root: PS: another case matches an outward symlink' 2 "${RDT_CWD[@]}" --tool PowerShell \
    --command "Remove-Item -Recurse '$RDT_TR/OUT-*/'" -- "TMPDIR=$RDT_TR"
  rdt_tr 'a wildcard over a symlink to the repository with a trailing slash blocks' 2 "rm -rf '$RDT_TR'/link-*/"
else
  rdt_skip "ln -s makes no real symlink on this host (7 cases)"
fi
for ((rdt_i = 0; rdt_i < 257; rdt_i++)); do : >"$RDT_TR/pad/f$rdt_i"; done
expect_both 'temp root: a wildcard over more than 256 entries blocks' 2 "${RDT_CWD[@]}" \
  --command "rm -rf '$RDT_TR/pad'/f*" -- "TMPDIR=$RDT_TR/pad"
guard_invoke "${RDT_CWD[@]}" --command 'rm -rf /opt/rdt-probe-*'
assert_contains "a refused wildcard is named, not its folder" "$GUARD_ERR" "recursive delete of '/opt/rdt-probe-*' (the operand '/opt/rdt-probe-*')"
guard_invoke "${RDT_CWD[@]}" --command 'rm -rf /tmp/claude-*'
assert_contains "a wildcard reaching a protected tree is named with its folder" "$GUARD_ERR" "recursive delete of '/tmp/claude-*' (the operand '/tmp/claude-*'), entries of '/tmp', a directory holding"
guard_invoke "${RDT_CWD[@]}" --command "rm -rf '$RDT_TR'/clo*" -- "TMPDIR=$RDT_TR"
assert_contains "a refused match is named" "$GUARD_ERR" "/t/a/root/clone-1' (the operand"

rdt_left_by_mktemp() (
  SECONDS=0
  # shellcheck source=hook-bash-parse.sh
  source "$HOOK_DIR/hook-bash-parse.sh"
  # shellcheck source=block-root-delete-target-state.sh
  source "$HOOK_DIR/block-root-delete-target-state.sh"
  # shellcheck source=block-root-delete-target-operands.sh
  source "$HOOK_DIR/block-root-delete-target-operands.sh"
  # shellcheck disable=SC2329 # false-positive: called by rdt_check_known
  rdt_on_disk() { [[ "$1" == /app/src || "$1" == '/app/s*' ]]; }
  # shellcheck disable=SC2329 # false-positive: called by rdt_check_known
  rdt_check_reading() { :; }
  # shellcheck disable=SC2329 # false-positive: called by rdt_check_known
  rdt_block() { exit 2; }
  # shellcheck disable=SC2034 # false-positive: read by rdt_check_known
  SECONDS=0 TOOL_NAME=Bash RDT_T0=-1 COMMAND="D=\$(mktemp -d); rm -rf $1" rdt_depth=1 rdt_in_subst=0 RDT_SRC_WORDS=(rm -rf "$1")
  rdt_check_known "$1" 0 && exit 0
  exit 9
)
while read -r rdt_want rdt_word; do
  rdt_left_by_mktemp "$rdt_word"
  assert_eq "mktemp: $rdt_word when only /app/src exists" "$rdt_want" "$?"
done <<'EOF'
2 $D/app/src
2 $D/app/s*
2 $D/app/{lib,src}
0 $D/app/dist
0 $D/app/{lib,dist}
EOF

rdt_finish
