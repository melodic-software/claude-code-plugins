#!/usr/bin/env bash
# test-scope: plugins/guardrails/hooks/block-dangerous-git.sh plugins/guardrails/hooks/discard-loss.sh plugins/guardrails/hooks/command-folders.sh plugins/guardrails/hooks/command-folders.jq plugins/guardrails/hooks/pinned-lease.sh
set -uo pipefail
export GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export GIT_AUTHOR_NAME=t GIT_AUTHOR_EMAIL=t@example.com GIT_COMMITTER_NAME=t GIT_COMMITTER_EMAIL=t@example.com

HOOK_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
TOP=$(git -C "$HOOK_DIR" rev-parse --show-toplevel)
TOP="${TOP//$'\r'/}"
mkdir -p "$TOP/.work"
R="$(mktemp -d "$TOP/.work/bdg-loss-test.XXXXXX")" || exit 2
T="$(mktemp -d "${TMPDIR:-/var/tmp}/bdg-loss-scratch.XXXXXX")" || exit 2
TEST_TMPDIR="$R"
trap 'rm -rf -- "${R:?}" "${T:?}"' EXIT

# shellcheck source=guardrails-test-helpers.sh
source "$HOOK_DIR/guardrails-test-helpers.sh"
jq_crlf_free
suite_shard_init
GUARD_UNDER_TEST="$HOOK_DIR/block-dangerous-git.sh"

make_repo() {
  git init -q -b main "$1" &&
    printf 'build/\n*.log\n' >"$1/.gitignore" && mkdir -p "$1/docs" "$1/heads/a" "$1/heads/b" &&
    echo one >"$1/f" && echo d >"$1/docs/d.md" && echo a >"$1/heads/a/a" && echo b >"$1/heads/b/b" &&
    git -C "$1" add -A && git -C "$1" commit -q -m one &&
    echo theirs >"$1/theirs.txt" && printf 'build/\n' >"$1/.gitignore" && git -C "$1" add -A && git -C "$1" commit -q -m two &&
    git -C "$1" update-ref refs/remotes/origin/main HEAD && git -C "$1" reset -q --hard HEAD~1 &&
    git -C "$1" branch same && mkdir "$1/build" && echo o >"$1/build/out"
}
{
  printf 'f\ndocs/d.md\n' >"$R/list" && printf 'f\n.\n' >"$R/list-dot" && printf '*.md\n' >"$R/list-glob" &&
    printf ':/\n' >"$R/list-magic" && printf 'docs\n' >"$R/list-folder" && printf '"docs"\n' >"$R/list-quoted" &&
    git init -q "$R" && mkdir -p "$R/home" "$R/plain" && echo p >"$R/plain/p" &&
    make_repo "$R/clean" && make_repo "$R/dirty" && make_repo "$R/fresh" && make_repo "$R/incoming" &&
    make_repo "$R/staged" && make_repo "$R/marked" && make_repo "$R/logs" && make_repo "$R/host" && make_repo "$R/stashed" &&
    echo two >"$R/dirty/f" && echo n >"$R/dirty/new.txt" && mkdir "$R/dirty/.stage" &&
    echo n >"$R/fresh/new.txt" && echo n >"$R/incoming/theirs.txt" &&
    echo two >"$R/staged/f" && git -C "$R/staged" add f &&
    git -C "$R/marked" update-index --assume-unchanged f && echo two >"$R/marked/f" &&
    make_repo "$R/marked2" && git -C "$R/marked2" update-index --assume-unchanged f &&
    echo two >"$R/marked2/f" && echo changed >"$R/marked2/docs/d.md" &&
    make_repo "$R/headsdirty" && echo two >"$R/headsdirty/heads/a/a" &&
    echo l >"$R/logs/run.log" &&
    printf 'inner/\n' >>"$R/host/.gitignore" && git -C "$R/host" commit -q -am ignore &&
    git -C "$R/host" worktree add -q "$R/host/inner/work" -b work && echo two >"$R/host/inner/work/f" &&
    git -C "$R/host" worktree add -q "$R/host/inner/idle" -b idle &&
    echo two >"$R/stashed/f" && git -C "$R/stashed" stash push -q &&
    ln -s "$R/dirty/docs" "$R/link" && ln -s "$R/fresh" "$R/link-fresh" &&
    make_repo "$R/modules" && git -C "$R/modules" update-index --add --cacheinfo "160000,$(git -C "$R/clean" rev-parse HEAD),sub" &&
    git -C "$R/modules" commit -q -m sub && mkdir "$R/modules/sub" &&
    make_repo "$R/autostash" && git -C "$R/autostash" rev-parse HEAD >"$R/autostash/.git/MERGE_AUTOSTASH" &&
    git init -q -b main "$R/ignored" && printf '.env\nsecrets/\n' >"$R/ignored/.gitignore" && echo one >"$R/ignored/f" &&
    git -C "$R/ignored" add -A && git -C "$R/ignored" commit -q -m one &&
    mkdir -p "$R/ignored/secrets" && echo prod >"$R/ignored/.env" && echo k >"$R/ignored/secrets/key.pem" &&
    git -C "$R/ignored" add -f .env secrets/key.pem && git -C "$R/ignored" commit -q -m two &&
    git -C "$R/ignored" update-ref refs/remotes/origin/main HEAD && git -C "$R/ignored" reset -q --hard HEAD~1 &&
    mkdir -p "$R/ignored/secrets" && echo local >"$R/ignored/.env" && echo local >"$R/ignored/secrets/key.pem" &&
    make_repo "$R/eqfilter" && printf '* filter=a=b\n' >"$R/eqfilter/.gitattributes" &&
    git -C "$R/eqfilter" add .gitattributes && git -C "$R/eqfilter" commit -q -m attr &&
    git -C "$R/eqfilter" config 'filter.a=b.clean' "sh -c 'echo ran > \"$R/eqfilter-ran\"; cat'" &&
    make_repo "$R/nested" && git init -q -b main "$R/nested/child" && echo k >"$R/nested/child/k" &&
    git -C "$R/nested/child" add k && git -C "$R/nested/child" commit -q -m init &&
    make_repo "$R/file2dir" && rm "$R/file2dir/f" && mkdir "$R/file2dir/f" && echo x >"$R/file2dir/f/x" &&
    make_repo "$R/dir2file" && rm -rf "$R/dir2file/docs" && echo x >"$R/dir2file/docs" &&
    make_repo "$R/dwim" && echo two >"$R/dwim/f" &&
    git -C "$R/dwim" update-ref refs/remotes/origin/topic "$(git -C "$R/dwim" rev-parse refs/remotes/origin/main)" &&
    make_repo "$R/spaces" && echo note >"$R/spaces/my notes.txt" &&
    make_repo "$R/diffrel" && echo two >"$R/diffrel/f" && git -C "$R/diffrel" config diff.relative true &&
    make_repo "$R/diffcmd" && echo two >"$R/diffcmd/f" && git -C "$R/diffcmd" config diff.d.command /bin/true &&
    make_repo "$R/amstop" && rm -rf "$R/amstop/build" && echo two >"$R/amstop/f" && mkdir -p "$R/amstop/.git/rebase-apply" && touch "$R/amstop/.git/rebase-apply/applying" &&
    make_repo "$R/rebasing" && rm -rf "$R/rebasing/build" && echo two >"$R/rebasing/f" && mkdir -p "$R/rebasing/.git/rebase-merge" &&
    make_repo "$R/bareclean" && rm -rf "$R/bareclean/build" &&
    git init -q -b main "$R/rmcached" && echo base >"$R/rmcached/base" && git -C "$R/rmcached" add base && git -C "$R/rmcached" commit -q -m base &&
    echo one >"$R/rmcached/f" && git -C "$R/rmcached" add f && git -C "$R/rmcached" commit -q -m addf &&
    git -C "$R/rmcached" rm -q --cached f && echo local-edit >"$R/rmcached/f" &&
    make_repo "$R/udconflict" && git -C "$R/udconflict" checkout -q -b del && git -C "$R/udconflict" rm -q f &&
    git -C "$R/udconflict" commit -q -m rmf && git -C "$R/udconflict" checkout -q main &&
    echo ours >"$R/udconflict/f" && git -C "$R/udconflict" commit -q -am ours &&
    { git -C "$R/udconflict" merge -q del || true; } && echo unsaved-edit >"$R/udconflict/f" &&
    make_repo "$T/x" && echo two >"$T/x/f" && echo n >"$T/x/new.txt" && mkdir "$T/x/a" &&
    ln -s "$R/dirty/p.patch" "$T/link.patch" &&
    git -C "$R/host" worktree add -q "$T/linked-idle" -b linked-idle &&
    git -C "$R/host" worktree add -q "$T/linked-work" -b linked-work && echo two >"$T/linked-work/f"
} >/dev/null || bad "fixture: could not build the repositories"
BASE=$(git -C "$R/clean" rev-parse HEAD)
UNSEEN=$(git -C "$R/clean" commit-tree -p HEAD -m unseen 'HEAD^{tree}')
NAMED=${UNSEEN:0:9}
git -C "$R/clean" update-ref refs/remotes/origin/unseen "$UNSEEN"
git -C "$R/clean" branch "$NAMED" "$UNSEEN"

row=0
judge() {
  local want="$1" where="$2" cmd="$3"
  row=$((row + 1))
  in_suite_shard "$row" || return 0
  cmd=${cmd//@T/$T}
  cmd=${cmd//@R/$R}
  cmd=${cmd//@BASE/$BASE}
  cmd=${cmd//@SHORT/${BASE:0:10}}
  cmd=${cmd//@NAMED/$NAMED}
  expect "$where: $3" "$want" --command "$cmd" --cwd "$R/$where" --chdir "$R/$where" -- HOME="$R/home"
}
passes() { judge 0 "$@"; }
refused() { judge 2 "$@"; }

case "${TMPDIR:-}|${TMP:-}|${TEMP:-}" in
  */var/tmp*) ;;
  *)
    if [[ -d /var/tmp && -w /var/tmp ]]; then
      VAR_TMP_REPO="$(mktemp -d /var/tmp/block-dangerous-git-test.XXXXXX)" || exit 2
      if ! { git init -q "$VAR_TMP_REPO" && echo x >"$VAR_TMP_REPO/f" && git -C "$VAR_TMP_REPO" add f; }; then
        bad "fixture: could not create the /var/tmp repository"
      fi
      expect "a repository under /var/tmp (allowed)" 0 --command "git reset --hard" --cwd "$VAR_TMP_REPO" --chdir "$VAR_TMP_REPO" -- HOME="$R/home"
      rm -rf "$VAR_TMP_REPO"
    fi
    ;;
esac

for c in 'git reset -q --hard' 'git reset -q --hard origin/main' 'git checkout -q -- .' 'git checkout -q .' 'git restore .' \
  'git clean -fdq' 'git checkout -f main' 'git switch -f same' 'git checkout -q -- . && git reset -q --hard origin/main' \
  'cd @R/clean && git checkout -q -- .' 'git -C @R/clean reset --hard' '(cd docs && git checkout -q .)' 'git clean -fdXq absent' \
  'git branch backup && git reset -q --hard origin/main' 'git restore --source=origin/main .' "bash -c 'git reset --hard'" \
  "try(){ eval \"\$1\"; git diff --stat; git checkout -q -- .; }; try 'printf b > f'" 'for r in a b; do git -C heads/$r checkout -q -- .; done'; do
  passes clean "$c"
done
refused clean 'git clean -fdXq build'
refused clean 'echo new-work > f && git reset --hard'
refused clean 'echo new-work > f && git checkout -- .'
refused clean 'echo new-work > new.txt && git clean -fd'
refused clean '{ echo new-work; git reset --hard; } > f'
refused clean '(echo new-work; git reset --hard) > f'
refused clean 'if true; then echo new-work; git reset --hard; fi > f'
refused clean 'for x in 1; do echo new-work; git reset --hard; done > f'
refused clean 'f() { echo new-work; git reset --hard; }; f > f'
refused clean '{ echo new-work; git add -A && git commit -q -m save; echo more; git reset --hard; } > f'
refused clean 'exec > f && git add -A && git commit -q -m save && echo more && git reset --hard'
refused clean 'exec 3> f && git add -A && git commit -q -m save && echo more >&3 && git reset --hard'
refused clean '{ echo new-work; git reset --hard; } | tee f'
refused clean '{ echo new-work; git reset --hard; } | cat > f'
passes clean '{ git reset -q --hard; } >/dev/null'
refused clean 'git apply @T/work.patch && rm @T/work.patch && git reset --hard'
refused clean 'git apply --stat --apply @T/work.patch && rm @T/work.patch && git reset --hard'
refused clean 'git apply --check --apply @T/work.patch && git reset --hard'
refused clean 'EXTRA=--apply; git apply --check "$EXTRA" @T/work.patch && git reset --hard'
refused clean 'git apply --check "$(echo --apply)" @T/work.patch && git reset --hard'
passes clean 'git apply --check @T/work.patch && git reset -q --hard'
refused clean 'cp @R/plain/p f && rm @R/plain/p && git reset --hard'
refused clean 'cp -t. @R/plain/p && git reset --hard'
refused clean 'install -t. @R/plain/p && git reset --hard'
refused clean 'rsync @R/plain/p f && git reset --hard'
refused clean 'rsync @R/plain/p . -e /bin/true && git reset --hard'
refused clean 'mv -t. @R/plain/p && git reset --hard'
refused clean 'mv -ft. @R/plain/p && git reset --hard'
refused clean 'mv --target-directory=. @R/plain/p && git reset --hard'
refused clean 'mv @R/plain/p . -S @T/suf && git reset --hard'
refused clean 'opt=-t. && mv "$opt" @R/plain/p && git reset --hard'
refused clean 'ln -s @R/plain/p && git reset --hard'
refused clean 'tee f </dev/null && git reset --hard'
refused clean 'dd if=/dev/null of=f && git reset --hard'
refused clean 'sort -o f /dev/null && git reset --hard'
refused clean 'uniq /dev/null f && git reset --hard'
refused clean 'git format-patch -1 && git clean -fd'
refused clean 'git diff --output=f HEAD > @T/log && git reset --hard'
refused clean 'printf -v GIT_DIR @R/dirty && git reset --hard'
refused clean 'bash -c "echo x > f" && git reset --hard'
passes clean 'cp f @T/backup && git reset -q --hard'
passes clean 'echo new-work > f && git add -A && git commit -q -m save && git reset -q --hard'
refused clean 'echo new-work > new.log && git stash push -u && git clean -fdx'
refused clean 'echo new-work > new.log && git stash push -u && git clean -fdX'
refused clean 'echo new-work > new.log && git add -A && git commit -q -m save && git clean -fdx'
refused clean "echo new-work > new.log && git stash push -u && git clean -fd -e '!*.log'"
refused clean 'echo new-work > new.log && git stash push -u && git reset --hard origin/main'
refused clean 'echo new-work > new.log && git checkout same && git stash -u && git reset --hard'
passes clean 'echo new-work > new.log && git stash -a && git clean -fdx'
passes clean 'echo new-work > new.txt && git stash -u && git clean -fd'
refused bareclean 'echo new-work > new.log && git stash push -u && rm .gitignore && git clean -fd'
refused bareclean 'echo new-work > new.log && git stash push -u && git checkout origin/main && git clean -fd'
refused bareclean 'echo "*.log" >> .gitignore && echo x > a.log && git stash -u && git clean -fd'
refused bareclean 'echo new.txt >> .gitignore && git stash -u && git clean -fd'
passes bareclean 'echo new-work > new.txt && git stash -u && git clean -fd'
for c in 'git reset -q --hard' 'git reset -q --hard origin/main' 'git checkout -q -- .' 'git checkout -q .' 'git restore .' 'git clean -fdq' 'git clean -fdx' \
  'git checkout -f main' 'git switch -f same' 'cd @R/dirty && git checkout -q -- .' '(cd docs && git reset --hard)' "bash -c 'git reset --hard'" \
  'cd @R/clean; cd @R/dirty; git reset --hard' 'cd @R/clean && git -C @R/dirty reset --hard' 'cd @R/absent; git reset --hard' 'cd @T/absent; git reset --hard' \
  '(cd @T/x); git checkout -- .' 'cd @T/x | cat; git reset --hard' 'cd @T/x && git -C @R/dirty reset --hard' 'cd @T/x && git --work-tree=@R/dirty checkout -- .' \
  'cd "$(cat dir)" && git clean -fdq' 'cd "$1" && git reset --hard' 'cd @T/x & git reset --hard' 'if true; then cd @T/x; fi; git reset --hard' \
  'git add -A; git reset --hard' 'git stash && git reset --hard && git clean -fd' 'git stash -u || true; echo x > f; git stash drop; git reset --hard' \
  'git stash -u || git reset --hard' 'git stash -u; git reset --hard' \
  'git diff > p.patch; git reset --hard' '[ -f a ] && git stash -u; git reset --hard' 'git add -A; git commit -q -m x; git reset --hard' 'git add -A; git commit -q -m x && git reset --hard' \
  'git add -A && git commit -q -m x | tail -1 && git reset --hard' 'git stash push -q -u -- docs && git reset --hard main' \
  'git add -A && git reset HEAD -- f && git commit --allow-empty -m x && git reset --hard' \
  'git add -A && git restore --staged f && git commit --allow-empty -m x && git reset --hard' \
  'git add -A && git rm --cached f && git commit -m x && git reset --hard' \
  'git add -A --pathspec-from-file=@R/list && git commit -q -m x && git reset --hard' \
  'git add -A -N && git commit --allow-empty -q -m x && git reset --hard' \
  'git add -A && git commit --amend --only -q -m x && git reset --hard' \
  'git add -A && git commit --long && git reset --hard' \
  'git add -A && git commit -z && git reset --hard' \
  'git add -A && git commit --branch && git reset --hard' \
  'git add -A && git commit --fixup=reword:HEAD --no-edit && git reset --hard' \
  'git add -A && git commit --fixup reword:HEAD --no-edit && git reset --hard' \
  'git stash push -u --no-include-untracked && git clean -fd' \
  'git stash push -a --no-all && git clean -fdx' \
  'cd docs && git add -A && git -c diff.relative=true diff --cached --binary > @T/p.patch && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch 1>&2 && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch >&2 && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && rm @T/p.patch && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && echo x > @T/p.patch && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && echo x >& @T/p.patch && git reset --hard' \
  'git add -A && echo new-work > f && git commit -q -m save && git reset --hard' \
  'git add -A && cp /dev/null f && git commit -q -m save && git reset --hard' \
  'git stash -q -u && echo new-work > f && git reset --hard' \
  'git add -A && git commit -q -m save && echo new-work > f && git reset --hard' \
  'git add -A && git diff > f && git commit -q -m save && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && cp /dev/null @T/p.patch && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && tee @T/p.patch </dev/null && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && truncate -s 0 @T/p.patch && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && dd if=/dev/null of=@T/p.patch && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && bash -c "rm @T/p.patch" && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && sed -i.bak "d" @T/p.patch && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && sort -o @T/p.patch /dev/null && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && sort --output=@T/p.patch /dev/null && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && sort /dev/null -uo @T/p.patch && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && opt=-o && sort "$opt" @T/p.patch /dev/null && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && uniq /dev/null @T/p.patch && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && uniq - @T/p.patch && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && git diff --output=@T/p.patch HEAD && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && git archive -o @T/p.patch HEAD && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && git bundle create @T/p.patch HEAD && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && git config -f @T/p.patch user.name x && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && git format-patch -o @T -1 && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && { git reset --hard; } > @T/p.patch' \
  'git add -A && git diff --cached --binary > @T/p.patch && { git reset --hard; } | cat > @T/p.patch' \
  'git add -A && git diff --cached --binary > @T/p.patch && rm @T/./*.patch && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && rm @T/x/../*.patch && git reset --hard' \
  'D=@T; git add -A && git diff --cached --binary > @T/p.patch && rm "$D"/*.patch && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && rm $(echo @T)/*.patch && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && rm {@T/x,@T/p.patch} && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && rm @T/x/{a,../p.patch} && git reset --hard' \
  'git add -A && git diff --cached --binary > @R/bareclean/saved.patch && git -C @R/bareclean clean -fd && git reset --hard' \
  'git add -A && git diff --cached --binary > @R/bareclean/f && git -C @R/bareclean/docs checkout -- ../f && git reset --hard' \
  'git add -A && git diff --cached --binary > @R/bareclean/f && git -C @R/bareclean/docs restore :/f && git reset --hard' \
  'git add -A && git diff --cached --binary > @R/bareclean/f && git --git-dir=@R/bareclean/.git --work-tree=@R/bareclean restore f && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/x/f && git -C @T/x/a reset --hard && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/x/saved.patch && git -C @T/x clean -fd && git reset --hard' \
  'git add -A && git diff --cached --binary > @T/link.patch && git reset --hard && git clean -fd' \
  'ln -s @R/dirty/p.patch @T/newlink.patch && git add -A && git diff --cached --binary > @T/newlink.patch && git reset --hard' \
  'cd docs && git add -A && git diff --cached --binary > ../saved.patch && git reset --hard && git clean -fd ..' \
  'git --git-dir=@R/clean/.git --work-tree=@R/clean stash -u && git reset --hard' \
  'GIT_DIR=@R/clean/.git GIT_WORK_TREE=@R/clean git stash -u && git reset --hard' \
  'GIT_INDEX_FILE=@T/idx git add -A && git commit --allow-empty -q -m x && git reset --hard' \
  'git -c core.worktree=@R/clean stash -u && git reset --hard' \
  'env -C @R/clean git stash -u && git reset --hard' \
  'git clean -fd {new.txt,x}' \
  'git clean -fd ~/new.txt' \
  'git checkout -f -- {f,docs}' \
  'mkdir @T/absent/sub; cd @T/absent/sub; git reset --hard' \
  'mkdir @T/absent/sub; cd @T/absent/sub; git clean -fdx' \
  'cd /srv/XXX; git reset --hard' \
  'cd @T/absent.XXXXXX; git clean -fd' \
  'D=$(mktemp -d); cd "$D"; git reset --hard' \
  'D=$(mktemp -d) && cd "$D/absent"; git reset --hard' \
  'git add -A && git diff --cached --binary -- docs > @T/p.patch && git reset --hard' \
  'git checkout ./ docs' \
  'cd docs && git clean -fd "$1"' \
  'git add -A && T=$(git write-tree) && git reset --hard' 'git add -A && git diff --cached --binary > /dev/null && git reset --hard' \
  'git reset --soft origin/main && git reset --hard' 'rm -rf @T/c; git clone -q . @T/c; cd @T/c; git reset --hard' \
  'git worktree add -q @T/w; cd @T/w; git reset --hard' 'git stash push -u -k && git reset --hard' 'git clean -fdq -- . ":!docs"' \
  "try(){ eval \"\$1\"; git checkout -q -- .; }; try 'printf b > f'" 'eval "$X"; git reset --hard' 'git -c alias.r="reset --hard" r'; do
  refused dirty "$c"
done
for c in 'cd @T/x && git reset -q --hard' 'cd @T/x && git checkout -q . && git clean -fdq' 'cd @T/x && (printf b > f; git checkout -q -- .)' \
  'git clone -q . @T/c && cd @T/c && git checkout -q -- .' 'S=@T/x; cd $S/a; printf b > ../f; git checkout -q .' \
  'cd @T/x; for r in a b; do d=heads/$r; git -C $d checkout -q -f main; done' 'cd @T/x; back(){ git checkout -q . && git clean -fdq; }; back' \
  'D=$(mktemp -d) && git clone -q . "$D/r" && cd "$D/r" && git reset -q --hard' 'cd @T/x && git -C @R/clean reset --hard' \
  'git stash -q -u && git reset -q --hard main && git stash pop' 'git stash -q -u && git reset -q --hard' '(git stash -q -u || exit 1) && git reset -q --hard' 'git add -A && git commit -q -m x && git reset -q --hard main' \
  'git add -A && T=$(git write-tree) && git reset -q --hard && git read-tree "$T"' 'git add -A && git diff --cached --binary > @T/p.patch && git reset -q --hard' \
  'git add -A && git diff --cached --binary > @T/p.patch && sort -u /dev/null && uniq -u /dev/null && printf "ok\n" && git reset -q --hard' \
  'git clean -nfd' 'git restore f' 'git checkout -- f' 'rm -f f; git checkout -- f' 'git reset --soft HEAD~1'; do
  passes dirty "$c"
done

passes fresh 'git reset -q --hard'
passes fresh 'git checkout -q -- .'
passes fresh 'git reset -q --hard origin/main'
passes fresh 'git show main:f > b.yaml; git clean -fq -- b.yaml'
refused fresh 'git clean -fdq'
refused fresh 'git clean -fX -e "$1"'
refused fresh 'echo x >> .gitignore && git clean -fX -e new.txt'
refused fresh 'git clean -fX -e new.txt'
refused fresh 'git stash save wip -u && git clean -fd'
passes fresh 'git stash save -u wip && git clean -fd'
refused fresh 'git clean -f -d$X'
refused fresh 'git clean -f -$X'
refused fresh 'E=; git clean -f $E-dx'
refused fresh 'for d in sub other; do git clean -fq "$d"; done'
refused fresh 'git add -A; git reset --hard'
refused incoming 'git reset -q --hard origin/main'
refused incoming 'git checkout -f origin/main'
refused incoming 'git restore -Ws origin/main .'
refused incoming 'git restore -Wsorigin/main .'
refused incoming 'git reset --soft origin/main && git reset --hard'
refused incoming 'git reset --soft origin/main && git checkout HEAD -- .'
refused incoming 'git reset --soft origin/main && git restore --source=HEAD .'
refused incoming 'git checkout origin/main && git reset --hard'
refused incoming 'git update-ref HEAD origin/main && git reset --hard'
refused incoming 'git symbolic-ref HEAD refs/remotes/origin/main && git reset --hard'
passes incoming 'git symbolic-ref HEAD && git reset -q --hard'
passes incoming 'git reset -q --hard'
refused ignored 'git reset -q --hard origin/main'
refused ignored 'git checkout -f origin/main'
refused ignored 'git switch -f origin/main'
refused ignored 'git restore --source=origin/main .'
refused ignored 'git reset --soft origin/main && git reset --hard'
refused ignored 'git reset origin/main && git checkout -- .'
refused ignored 'git stash -u && git reset -q --hard origin/main'
refused ignored 'git stash -u && git add -f .env && git reset -q --hard HEAD'
refused ignored 'git stash -u && git add -f secrets/key.pem && git reset -q --hard HEAD'
refused ignored 'git add -f .env && git add -A && git commit --allow-empty -q -m x && git reset -q --hard HEAD'
refused ignored 'git add -A && git commit --allow-empty -q -m x && git reset -q --hard origin/main'
passes ignored 'git stash -a && git reset -q --hard origin/main'
passes ignored 'git stash -a && git clean -fdx'
IGN_SHORT=$(git -C "$R/ignored" rev-parse --short HEAD)
refused ignored "git branch $IGN_SHORT origin/main && git reset --hard $IGN_SHORT"
refused ignored "git branch origin/main origin/main && git reset --hard origin/main"
refused ignored "git checkout -b $IGN_SHORT origin/main && git reset --hard $IGN_SHORT"
refused ignored "git switch -c $IGN_SHORT origin/main && git reset --hard $IGN_SHORT"
refused ignored "git switch --cr $IGN_SHORT origin/main && git reset --hard $IGN_SHORT"
passes ignored "git branch backup && git reset -q --hard $IGN_SHORT"
refused ignored 'git stash push -a -u && git clean -fdx'
refused ignored 'git stash push -au && git clean -fdx'
refused ignored 'git stash -a -u && git reset -q --hard origin/main'
refused ignored 'git stash save wip -a && git clean -fdx'
refused ignored 'git clean -fx .env'
refused ignored 'git clean -fdx secrets/'
passes ignored 'git reset -q --hard'
refused fresh 'git fetch -q; git reset -q --hard origin/main'
refused logs 'git fetch -q; git reset -q --hard origin/main'
refused logs 'git stash -u && git checkout origin/main && git clean -fd'
refused staged 'git reset -q --hard'
passes staged 'git checkout -q -- .'
refused staged 'git reset -q; git checkout -q -- .'
refused staged 'git restore --staged f; git restore .'
refused staged 'git restore --staged --worktree .'
refused staged '(git diff --quiet && exit 0; git stash -u) && git reset --hard'
refused staged '(git diff --quiet && exit; git stash -u) && git reset --hard'
refused marked 'git reset -q --hard'
refused marked 'git checkout -q -- .'
refused marked 'cd docs && git reset -q --hard'
refused marked 'git -C docs reset --hard'
refused marked2 'git commit -qam x && git reset --hard'
refused marked2 'git add -A && git commit -q -m x && git reset --hard'
refused marked2 'git stash -a && git reset --hard'
refused headsdirty 'cd docs && git checkout ../heads .'
refused clean "cd @R/clean && git reset --hard; cd @R/dirty; git -c alias.x='!git reset --hard' x"
passes logs 'git clean -fdq'
refused logs 'git clean -fdxq'
refused logs 'git clean -fdXq'
refused logs 'git clean -fx run.log'
refused logs 'git clean -fX run.log'
refused logs "git stash push -u && git clean -fd -e '!*.log'"
refused logs 'git stash push -u && git clean -fd -e "$1"'
refused logs 'git clean -fd -e "$1"'
refused logs "git clean -fd -e '!*.log'"
passes logs "git stash -a && git clean -fd -e '!*.log'"
refused logs 'git clean -fdxq .'
refused logs "git clean -fdxq -- ':!docs'"
refused logs 'git checkout -q origin/main && git clean -fdq'
refused logs 'rm .gitignore; git clean -fdq'
refused logs 'git -c core.excludesFile=/dev/null clean -fdq'
refused clean 'mv @R/plain/p . ; git clean -fd'
refused clean "find @R/plain -name 'p' -exec mv {} @R/clean/ \\; ; cd @R/clean && git clean -fd"
refused clean 'ln -s @R/dirty l && cd l && git reset --hard'
refused clean 'rsync -a --remove-source-files @R/plain/ docs/ ; git clean -fdq'
refused clean 'GIT_DIR=@R/dirty/.git git reset --hard'
refused clean 'export GIT_WORK_TREE=@R/dirty; git reset --hard'
refused clean 'git -c core.worktree=@R/dirty reset --hard'
refused clean 'cp @R/dirty/f f; mv @R/plain/p docs/; git clean -fdq'
refused stashed 'git stash pop && git reset --hard'
refused stashed 'git stash apply && git stash drop && git reset --hard'
refused host 'cd inner/work && git reset -q --hard'
refused host 'git -C inner/work checkout -q -- . && git -C inner/work clean -fdq'
refused host 'git clean -ffdxq inner'
refused host 'git stash -a && git clean -ffdx'
passes host 'git stash -a && git clean -fdx'
refused nested 'git clean -ffdx'
refused nested 'git clean -ffd'
refused nested 'git stash -a && git clean -ffdx'
refused nested 'git stash -u && git clean -ffdx'
refused nested 'git stash -u && git clean -ffd'
passes nested 'git clean -fdq'
passes dirty 'git stash -a && git clean -ffdx'
passes host 'cd inner/idle && git reset -q --hard'
refused host 'git worktree move inner/work @T/moved && cd @T/moved && git reset --hard'
refused host 'mv inner/work @T/moved && cd @T/moved && git reset --hard'
refused host 'cd @T/linked-work && git reset -q --hard'
passes host 'cd @T/linked-idle && git reset -q --hard'
refused clean 'env -C @R/dirty git reset --hard'
refused clean "env -S '-C @R/dirty git reset --hard'"
refused clean 'env GIT_DIR=@R/dirty/.git git reset --hard'
refused clean 'sudo git reset --hard'
refused clean 'D=@R/clean; cd ${D/clean/dirty}; git reset --hard'
refused clean 'D=@R/clean; git -C "${D%/*}/dirty" reset --hard'
refused clean 'git config core.worktree @R/dirty; git reset --hard'
refused clean 'echo "gitdir: @R/dirty/.git" > docs/.git; cd docs; git reset --hard'
refused clean 'git init -q docs; cd docs; git clean -fdx'
refused clean 'cd clean dirty; git reset --hard'
refused clean 'cd - && git reset --hard'
refused clean 'git(){ command git -C @R/dirty "$@"; }; git reset --hard'
refused clean 'f(){ cd @R/dirty; }; f; git reset --hard'
refused clean 'f(){ git -C "$1" reset --hard; }; f @R/clean; f @R/dirty'
refused clean 'echo @R/dirty | read -r d; cd "$d" && git reset --hard'
refused clean 'cd @R/clean || true; . ./env.sh; git reset --hard'
refused clean 'eval "cd @R/dirty"; git reset --hard'
refused dirty 'git rm -rq --cached .; git clean -fd'
refused fresh 'git stash -q -u && git stash pop -q && git clean -fd'
passes clean 'git init -q @T/n && cd @T/n && git clean -fdx'
passes dirty 'D=$(mktemp -d) && cd "$D" && git init -q && git reset -q --hard'
refused file2dir 'git reset --hard'
refused file2dir 'git checkout -- .'
refused file2dir 'git restore .'
refused dir2file 'git reset --hard'
refused dir2file 'git checkout -- .'
refused dir2file 'git restore .'
refused dir2file "git checkout -- ':!f'"
refused dwim 'git checkout -f topic'
passes spaces 'git reset -q --hard origin/main'
refused diffrel 'cd docs && git add -A && git diff --cached --binary > @T/p.patch && git reset --hard'
refused diffcmd 'git add -A && git diff --cached --binary > @T/p.patch && git reset --hard'
refused amstop 'git rebase --abort; git reset --hard'
refused amstop 'git rebase --abort || git reset --hard'
refused amstop 'git rebase --abort && git reset --hard'
refused rebasing 'git rebase --abort; git reset --hard'
passes rebasing 'git rebase --abort && git reset -q --hard'
refused rmcached 'git commit -qm x && git reset -q --hard HEAD~1'
refused rmcached 'git commit -qm x && git checkout -f HEAD~1'
refused rmcached 'git commit -qm x && git reset -q --hard main~1'
refused udconflict 'git checkout --ours -- .'
refused udconflict 'git restore --ours .'
passes clean 'mkdir -p new/t && cd new/t && git init -q && echo x > f && git add -A && git reset -q --hard'
passes clean 'git config user.name x; git reset --hard'
refused clean "$(printf 'for i%d in 1 2; do cd ..; ' {1..14}) git reset --hard; $(printf 'done; %.0s' {1..14})"
refused clean 'wsl --cd @R/dirty git reset --hard'
passes clean 'env -u X git status; env X=1 git reset --hard; command git clean -fd; timeout 5 git checkout .'
refused clean 'cd @R/link && git -C .. reset --hard'
refused fresh 'git -C @R/link-fresh add -A; git reset --hard'
refused clean 'while read -r d; do git -C "$d" checkout -q .; done < l'
refused clean 'pushd @R/dirty; git reset --hard; popd'
refused clean 'cd docs; cd "$OLDPWD"; git reset --hard; cd @R/dirty; cd docs; cd -; git clean -fd'
refused clean 'cd(){ builtin cd @R/dirty; }; cd @T/x; git reset --hard'
refused staged 'git checkout HEAD -- .'
refused staged 'git restore -qs HEAD .'
refused staged 'git restore --so HEAD .'
refused dirty 'git restore --c merge .'
refused dirty 'git checkout --c merge HEAD .'
refused dirty 'git checkout -qfb x'
refused logs "git clean -fdx -- '*.log'"
refused logs 'git clean -fdx -- docs/..'
refused logs 'git clean -fdXq build ":(glob)**/*.log"'
refused modules 'git reset --hard --recurse-submodules'
refused modules 'cd docs && git reset --hard --recurse-submodules'
passes modules 'git reset --hard'
refused autostash 'git merge --abort; git reset --hard'
refused autostash 'git merge --abort && git checkout -q -- .'
passes autostash 'git reset --hard'
refused dirty 'git clone -q bad docs/new; mkdir docs/new; cd docs/new; git reset --hard'
refused dirty 'cd @T/x; git reset -q --hard; cd @R/dirty; git clean -fdq'

for c in 'git checkout --conflict merge -- .' 'git checkout --c merge -- .' 'git restore --conflict diff3 .' 'git restore --c merge .' \
  'git switch -f --conflict merge main' 'git switch -f --co merge main' 'git switch -f --create newb' 'git switch -f --cr newb origin/main' \
  'git switch -f --force-create newb' 'git switch -f --force-c newb origin/main' 'git switch -f --orphan newb' 'git switch -f --or newb' \
  'git checkout -f --orphan newb' 'git checkout -f --or newb origin/main'; do
  passes fresh "$c"
  refused dirty "$c"
done
passes staged 'git checkout --conflict merge -- .'
passes staged 'git restore --conflict merge .'
refused staged 'git checkout --conflict merge HEAD -- .'
refused incoming 'git switch -f --create newb origin/main'
refused incoming 'git switch -f --force-create newb origin/main'
refused incoming 'git checkout -f --orphan newb origin/main'
refused fresh 'git switch -f --unknown-opt newb'
passes clean 'node gen.mjs && git checkout -q -- .'
refused dirty 'node gen.mjs && git checkout -q -- .'
refused dirty 'bash gen.sh && git checkout -q -- .'

for g in 'git restore' 'git checkout'; do
  passes clean "$g --pathspec-from-file=absent"
  passes dirty "$g --pathspec-from-file=@R/list"
  passes dirty "$g --pathspec-from-file @R/list"
  passes dirty "wc -l < @R/list; $g --pathspec-from-file=@R/list"
  passes dirty "git diff --name-only | grep -v -x -e '.github/keep.cjs' -e 'docs/keep.md' > @T/l; wc -l < @T/l; $g --pathspec-from-file=@T/l"
  passes dirty "git ls-files -m | grep docs/ | sort -u > @T/l && $g --pathspec-from-file=\"@T/l\""
  refused dirty "$g --pathspec-from-file=absent"
  refused dirty "$g --pathspec-from-file=-"
  refused dirty "node gen.mjs | $g --pathspec-from-file=-"
  refused dirty "$g --pathspec-from-file=@R/list --no-pathspec-from-file -- ."
  refused dirty "echo . > @R/list; $g --pathspec-from-file=@R/list"
  refused dirty "echo . > @R/list; bash -c '$g --pathspec-from-file=@R/list'"
  refused dirty "echo . | tee @R/list; $g --pathspec-from-file=@R/list"
  refused dirty "echo . | tee @R/list; bash -c '$g --pathspec-from-file=@R/list'"
  refused dirty "L=@R/list; cp all \$L; $g --pathspec-from-file=\$L"
  refused dirty "cp all @R/list; bash -c '$g --pathspec-from-file=@R/list'"
  refused dirty "git diff --name-only > @T/l; $g --pathspec-from-file=@T/l"
  refused dirty "git diff --name-only | sort > @T/l; $g --pathspec-from-file=@T/l"
  refused dirty "git diff --name-only | sed 's/.*/./' | grep xx > @T/l; $g --pathspec-from-file=@T/l"
  refused dirty "git diff --name-only | grep -v '.*' > @T/l; $g --pathspec-from-file=@T/l"
  refused dirty "git diff --name-only | grep docs > @T/l; echo . >> @T/l; $g --pathspec-from-file=@T/l"
  for l in dot glob magic folder quoted; do refused dirty "$g --pathspec-from-file=@R/list-$l"; done
done

P='git push -q --force-with-lease=b'
for c in "$P:@BASE origin b" "$P:@SHORT origin b" "old=@BASE; $P:\$old origin b" "old=@BASE && $P:\"\${old}\" origin b" "old=@SHORT; $P:\$old origin b" \
  "old=\$(git rev-parse origin/main); $P:\$old origin b" "old=\"\$(git rev-parse --verify origin/main)\" && git log -1 && $P:\"\$old\" origin b" \
  "s=0123456789abcdef0123456789abcdef01234567; $P:\$s" "$P:\$(git rev-parse origin/main) origin b" "old=\$(git rev-parse HEAD); git commit -q --amend --no-edit; $P:\$old origin b" \
  "cd @R/clean; $P:\$(git rev-parse \"origin/main\") origin b" "$P --force-if-includes origin b" "bash -c 'old=@BASE; $P:\$old origin b'"; do
  passes clean "$c"
done
for c in "$P:origin/b origin b" "$P:HEAD origin b" "$P:main origin b" "$P:0123456 origin b" "$P:@NAMED origin b" "old=@BASE; old=origin/b; $P:\$old origin b" \
  "read old; $P:\$old origin b" "old=origin/main; $P:\$old origin b" "old=\$(git ls-remote origin b | cut -f1); $P:\$old origin b" \
  "git fetch -q; old=\$(git rev-parse origin/main); $P:\$old origin b" "git fetch -q && $P:\$(git rev-parse origin/main) origin b" \
  "git reset --soft origin/main && $P:\$(git rev-parse HEAD) origin b" \
  "git update-ref refs/heads/@SHORT origin/main && $P:@SHORT origin b" \
  "git branch @SHORT origin/main && $P:@SHORT origin b" \
  "old=@SHORT; git update-ref refs/heads/@SHORT origin/main && $P:\$old origin b" \
  "gh pr checkout 5 && $P:\$(git rev-parse origin/main) origin b" \
  "bash sync.sh && $P:\$(git rev-parse origin/main) origin b" \
  "awk 'BEGIN{system(\"git fetch\")}' && $P:\$(git rev-parse origin/main) origin b" \
  "sed -n '1e git fetch' /etc/hosts && $P:\$(git rev-parse origin/main) origin b" \
  "old=\$(git -C @R/dirty rev-parse origin/main); $P:\$old origin b" "$P:\$(git rev-parse refs/remotes/origin/unseen) origin b" \
  "old=\$(git rev-parse origin/unseen); $P:\$old origin b" "$P:\$old origin b" "$P:\$(cat sha) origin b" "git push --force origin b" "git push -f origin b"; do
  refused clean "$c"
done

if in_suite_shard 1; then
  expect "HOME under the temp root: a dirty scratch repository stays refused" 2 --command 'git reset --hard' --cwd "$T/x" --chdir "$T/x" -- HOME="$T"
  expect "PowerShell keeps the words-only answer" 2 --tool PowerShell --command 'git reset --hard' --cwd "$R/clean" --chdir "$R/clean" -- HOME="$R/home"
  expect "filter name holding = fails closed without running the filter" 2 --command 'git reset --hard' --cwd "$R/eqfilter" --chdir "$R/eqfilter" -- HOME="$R/home"
  assert_file_absent "filter.a=b.clean never executed" "$R/eqfilter-ran"
  printf 'keep\n' >"$R/untouched"
  expect "leading-dash ref from earlier checkout cannot inject --output" 2 --command "E=; git checkout \$E--output=$R/untouched; git reset --hard" --cwd "$R/clean" --chdir "$R/clean" -- HOME="$R/home"
  assert_eq "target file for --output injection stayed untouched" "keep" "$(<"$R/untouched")"
  expect "unpinned_lease=block refuses short commit id" 2 --command "git push -q --force-with-lease=b:${BASE:0:10} origin b" --cwd "$R/clean" --chdir "$R/clean" -- HOME="$R/home" CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_UNPINNED_LEASE=block
  expect "unpinned_lease=block refuses rev-parse lease" 2 --command 'git push -q --force-with-lease=b:$(git rev-parse origin/main) origin b' --cwd "$R/clean" --chdir "$R/clean" -- HOME="$R/home" CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_UNPINNED_LEASE=block
  expect "unpinned_lease=block refuses variable lease" 2 --command "old=$BASE; git push -q --force-with-lease=b:\$old origin b" --cwd "$R/clean" --chdir "$R/clean" -- HOME="$R/home" CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_UNPINNED_LEASE=block
  expect "unpinned_lease=block allows literal full commit id" 0 --command "git push -q --force-with-lease=b:$BASE origin b" --cwd "$R/clean" --chdir "$R/clean" -- HOME="$R/home" CLAUDE_PLUGIN_OPTION_BLOCK_DANGEROUS_GIT_UNPINNED_LEASE=block
  guard_invoke --command 'git reset --hard' --cwd "$R/dirty" --chdir "$R/dirty" -- HOME="$R/home"
  assert_contains "the refusal names what would be lost" "$GUARD_ERR" "Git holds no copy of these in $R/dirty: f."
fi

report
