#!/usr/bin/env bash
set -uo pipefail

unset GIT_DIR GIT_WORK_TREE GIT_CONFIG
export GIT_CONFIG_GLOBAL="${GIT_CONFIG_GLOBAL:-/dev/null}" GIT_CONFIG_NOSYSTEM=1

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

case "${1:-}" in
  a) bps_or_shard=0 ;;
  b) bps_or_shard=1 ;;
  *)
    echo "usage: hook-bash-parse-oracle-run.sh a|b" >&2
    exit 2
    ;;
esac
bps_or_part=$1
bps_or_spec="${SUITE_SHARD:-1/1}"
unset SUITE_SHARD
if ! [[ "$bps_or_spec" =~ ^([1-9][0-9]*)/([1-9][0-9]*)$ ]] || ((BASH_REMATCH[1] > BASH_REMATCH[2])); then
  echo "SUITE_SHARD must be I/N with 1 <= I <= N; got '$bps_or_spec'" >&2
  exit 2
fi
bps_or_i=${BASH_REMATCH[1]} bps_or_of=${BASH_REMATCH[2]}

PASS=0
FAIL=0
fail() {
  echo "FAIL: $*" >&2
  FAIL=$((FAIL + 1))
}
ok() {
  echo "ok: $*"
  PASS=$((PASS + 1))
}

# shellcheck source=hook-bash-parse.sh
source "$HOOK_DIR/hook-bash-parse.sh"

WORK="$(mktemp -d)"
export TMPDIR="$WORK"
trap 'rm -rf "${WORK:?}"' EXIT

bps_or_tmp=$(mktemp -d)
bps_oracle() {
  local m out serr=0 w=0
  bps_or_hit=0 bps_or_wrote=0
  [[ "$1" == *hook-oracle-w* ]] && w=1
  for m in +O -O; do
    rm -f "$bps_or_tmp/hook-oracle-w"
    out=$(cd "$bps_or_tmp" && exec bash "$m" extglob -c "$1" 2>&1 >/dev/null </dev/null)
    [[ $'\n'"$out"$'\n' == *$'\nHIT\n'* ]] && bps_or_hit=1
    [[ -e "$bps_or_tmp/hook-oracle-w" ]] && bps_or_wrote=1
    [[ "$out" == *'syntax error'* ]] && serr=$((serr + 1))
    ((bps_or_hit && (bps_or_wrote || ! w))) && return 0
  done
  ((! bps_or_hit && ! bps_or_wrote && serr == 2)) && return 2
  return 0
}
# shellcheck disable=SC2016  # the substitutions are the command text under test
{
  bps_or_ipre=('$(' '$((' '$((' '((' '((' '<(' '`' 'a=(' '@(' '[[ x =~ k=(' '[[ x =~ (')
  bps_or_ipost=(')' '))' ') )' '))' ') )' ')' '`' ')' ')' ') ]]' ') ]]')
  bps_or_pre=('echo $(' 'echo $((' '((' '((' 'echo $((' 'cat <(' 'echo `' 'a=('
    'echo @(' '[[ x =~ k=(' '[[ x =~ ('
    'echo $(case x in ' $'echo $(case x in\n' 'echo $(case x in a|'
    'echo $(case x in a) :;; ' 'echo $(case x in a) :;& ' 'echo $(case x in a) :;;& '
    'echo $(case x in (' 'echo $(case x in ' 'echo $(case x in a) :;; '
    'echo $(case x in a) ' 'echo $(case x in a) '
    'echo $(case x in ' 'echo $(case x in a) :;; ')
  bps_or_post=(')' '))' '))' ') )' ') )' ')' '`' ')'
    ')' ') ]]' ') ]]'
    ') :;; esac)' ') :;; esac)' ') :;; esac)'
    ') :;; esac)' ') :;; esac)' ') :;; esac)'
    ') :;; esac)' ')' ')'
    ';; esac)' ' case y in y) :;; esac;; z) :;; esac)'
    '|esac) :;; esac)' '|esac) :;; esac)')
  bps_or_words=('case' 'esac' 'in' '\;;' '\)' '\`' '")"' '#' '<<E'
    ':>hook-oracle-w' 'a|b' 'x<y' $'<<E \\\n' $'<<E "a\nb"' $'<<E $(\n)')
  bps_or_before=('' ': ' '' '')
  bps_or_after=('' '' $'\n:' $'\necho HIT >&2\n')
  bps_or_leads=('' 'cat <<E; ')
  bps_or_tails=('#; echo HIT >&2' $'\necho HIT >&2' $'\nit\'s\nE\necho HIT >&2' $'\necho HIT >&2\nE'
    $'\nE\necho HIT >&2\nE')
}
bps_or_print() {
  printf 'S%s\1' "$*"
  local t
  for t in ${HOOK_SEG_REDIR_TARGET[@]+"${HOOK_SEG_REDIR_TARGET[@]}"}; do printf 'T%s\1' "$t"; done
}
bps_oracle_row() {
  local rc=0 s seen=0 out err
  bps_or_n=$((bps_or_n + 1))
  bps_oracle "$1" || rc=$?
  if ((rc == 2)); then
    bps_or_skip=$((bps_or_skip + 1))
    return 0
  fi
  ((bps_or_hit || bps_or_wrote)) || return 0
  bps_or_ran=$((bps_or_ran + bps_or_hit))
  bps_or_wrote_n=$((bps_or_wrote_n + bps_or_wrote))
  bps_all=()
  bps_or_tg=()
  rc=0
  out=$(hook::bash_parse_segments "$1" bps_or_print 2>"$bps_or_tmp/parse.err") || rc=$?
  err=$(<"$bps_or_tmp/parse.err")
  if ((rc == 2)) && [[ "$err" == BLOCKED:* ]]; then
    bps_or_refused=$((bps_or_refused + 1))
    return 0
  fi
  if ((rc != 0)); then
    bps_or_bad=$((bps_or_bad + 1))
    fail "bash_parse_segments oracle: the parse exited $rc (${err:0:200}): $(printf '%q' "$1")"
    return 0
  fi
  while [[ -n "$out" ]]; do
    s=${out%%$'\1'*}
    out=${out#*$'\1'}
    case "$s" in
      S*) bps_all+=("${s#S}") ;;
      T*) bps_or_tg+=("${s#T}") ;;
      *) ;;
    esac
  done
  if ((bps_or_hit)); then
    for s in ${bps_all[@]+"${bps_all[@]}"}; do
      [[ "$s" == 'echo HIT' ]] && seen=1
    done
    if ((! seen)); then
      bps_or_bad=$((bps_or_bad + 1))
      fail "bash_parse_segments oracle: bash runs HIT but the parser hides it: $(printf '%q' "$1")"
    fi
  fi
  if ((bps_or_wrote)); then
    seen=0
    for s in ${bps_or_tg[@]+"${bps_or_tg[@]}"}; do
      [[ "$s" == 'hook-oracle-w' ]] && seen=1
    done
    if ((! seen)); then
      bps_or_bad=$((bps_or_bad + 1))
      fail "bash_parse_segments oracle: bash writes hook-oracle-w but the parser reports no such redirect: $(printf '%q' "$1")"
    fi
  fi
}
bps_oracle_cell() {
  local p w t l
  for ((p = 0; p < ${#bps_or_before[@]}; p++)); do
    for w in "${bps_or_words[@]}"; do
      for t in "${bps_or_tails[@]}"; do
        for l in "${bps_or_leads[@]}"; do
          bps_or_all=$((bps_or_all + 1))
          (((bps_or_all * 40503) % 65536 < bps_or_keep)) || continue
          ((bps_or_all % 2 == bps_or_shard)) || continue
          bps_or_kept=$((bps_or_kept + 1))
          ((bps_or_kept % bps_or_of == bps_or_i % bps_or_of)) || continue
          bps_oracle_row "$l$1${bps_or_before[p]}$w${bps_or_after[p]}$2$t"
        done
      done
    done
  done
}
bps_or_n=0 bps_or_ran=0 bps_or_wrote_n=0 bps_or_skip=0 bps_or_bad=0 bps_or_all=0 bps_or_kept=0 bps_or_refused=0
bps_or_t0=$SECONDS
bps_or_keep1=65536 bps_or_keep2=2048
if [[ "${OSTYPE:-}" == msys* || "${OSTYPE:-}" == cygwin* ]]; then
  bps_or_keep1=6554 bps_or_keep2=512
fi
bps_or_keep=$bps_or_keep1
for ((bps_or_k = 0; bps_or_k < ${#bps_or_pre[@]}; bps_or_k++)); do
  bps_oracle_cell "${bps_or_pre[bps_or_k]}" "${bps_or_post[bps_or_k]}"
done
bps_or_n1=$bps_or_n bps_or_all1=$bps_or_all
bps_or_keep=$bps_or_keep2
for ((bps_or_k = 0; bps_or_k < ${#bps_or_pre[@]}; bps_or_k++)); do
  for ((bps_or_m = 0; bps_or_m < ${#bps_or_ipre[@]}; bps_or_m++)); do
    [[ "${bps_or_post[bps_or_k]}" == '`' && "${bps_or_ipost[bps_or_m]}" == '`' ]] && continue
    bps_oracle_cell "${bps_or_pre[bps_or_k]}${bps_or_ipre[bps_or_m]}" \
      "${bps_or_ipost[bps_or_m]}${bps_or_post[bps_or_k]}"
  done
done
rm -rf "${bps_or_tmp:?}"
if ((bps_or_ran == 0 || bps_or_wrote_n == 0)); then
  fail "bash_parse_segments oracle: bash ran HIT in $bps_or_ran rows and wrote the file in $bps_or_wrote_n, so the table checks too little"
elif ((bps_or_bad == 0)); then
  ok "bash_parse_segments oracle shard $bps_or_part, rows $bps_or_i/$bps_or_of: depth 1 $bps_or_n1 of $bps_or_all1 rows, depth 2 $((bps_or_n - bps_or_n1)) of $((bps_or_all - bps_or_all1)) sampled; $bps_or_ran run HIT and $bps_or_wrote_n write in bash, $bps_or_skip syntax errors skipped, $bps_or_refused refused by the reader, none hidden ($((SECONDS - bps_or_t0)) s)"
fi

echo
echo "PASS=$PASS FAIL=$FAIL"
[[ $FAIL -eq 0 ]]
