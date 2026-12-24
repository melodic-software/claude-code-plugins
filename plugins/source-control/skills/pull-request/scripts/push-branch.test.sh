#!/usr/bin/env bash
unset GIT_DIR GIT_WORK_TREE GIT_CONFIG

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
RESOLVER="${SCRIPT_DIR}/resolve-remote.sh"

for s in "${SCRIPT_DIR}/push-branch.sh" "$RESOLVER"; do
  if [[ ! -x "$s" ]]; then
    echo "FAIL: missing or not executable: $s" >&2
    exit 1
  fi
done

PASS=0
FAIL=0
WORKDIR="$(mktemp -d)" || exit 2
trap 'rm -rf "$WORKDIR"' EXIT
export RUNNER_TEMP="${RUNNER_TEMP:-${TMPDIR:-/tmp}}"
unset GHX_BIN
printf '[user]\n\tname = Test\n\temail = test@example.com\n' >"$WORKDIR/gitconfig-global"
export GIT_CONFIG_GLOBAL="$WORKDIR/gitconfig-global" GIT_CONFIG_NOSYSTEM=1

BRANCH="feat/x"

REAL_GIT="$(type -P git)"
SHIM="$WORKDIR/shim"
LOG="$WORKDIR/log"
mkdir -p "$SHIM" "$LOG"
cat >"$SHIM/gh" <<'EOF'
#!/usr/bin/env bash
case "$1 $2" in
  "api --hostname")
    if [[ $4 == repos/* ]]; then
      printf '%s\nmain\n\n\n' "${4#repos/}"
      exit 0
    fi
    [[ -z ${PB_LOGIN_FAIL:-} ]] || exit 1
    echo "${PB_LOGIN:-example-user}"
    ;;
  "repo view") echo "example-org/app" ;;
  "pr view")
    if [[ " $* " == *" baseRefName,url "* ]]; then
      echo base-read >>"$PB_GH_LOG"
      [[ -z ${PB_GH_HINT:-} ]] || printf 'hint: if you need to wait for this pull request to be reviewed, use this instead of polling:\n    gh event listen --resource x\n' >&2
      [[ -n ${PB_PR_BASE:-} ]] || {
        echo "no pull requests found for branch \"$3\"" >&2
        exit 1
      }
      echo "$PB_PR_BASE ${PB_PR_BASE_REPO:-example-org/app}"
    elif [[ " $* " == *" -R "* ]]; then
      printf '%s\n' "${PB_PR_HEAD_REPO:-example-org/app}" feat/b
    else
      echo "feat/b ${PB_PR_HEAD_REPO:-example-org/app}"
    fi
    ;;
  *) exit 99 ;;
esac
EOF
cat >"$SHIM/git" <<EOF
#!/usr/bin/env bash
for a in "\$@"; do
  [[ \$a != fetch ]] || printf '%s\n' "\$*" >>"$LOG/fetch.log"
  [[ \$a != ls-remote ]] || printf '%s\n' "\$*" >>"$LOG/ls-remote.log"
  if [[ \$a == push && -n \${PB_RECORD_PUSH:-} ]]; then
    printf '%s\n' "\$@" >"$LOG/push.argv"
    pwd -P >"$LOG/push.cwd"
    exit 0
  fi
  if [[ (\$a == push || \$a == ls-remote || \$a == fetch) && -n \${PB_GITHUB_ROOT:-} ]]; then
    exec "$REAL_GIT" -c "url.\$PB_GITHUB_ROOT/.insteadOf=https://github.com/" \
      -c "url.\$PB_GITHUB_ROOT/.insteadOf=ssh://git@github.com/" \
      -c "url.\$PB_GITHUB_ROOT/.insteadOf=git@github.com:" "\$@"
  fi
done
exec "$REAL_GIT" "\$@"
EOF
chmod +x "$SHIM/gh" "$SHIM/git"
export PB_GH_LOG="$LOG/gh.log"
export PATH="$SHIM:$PATH"

PLUGIN="$WORKDIR/plugin"
mkdir -p "$PLUGIN/skills/pull-request/scripts" "$PLUGIN/skills/babysit-prs/scripts" "$PLUGIN/scripts" "$PLUGIN/lib"
cp -p "${SCRIPT_DIR}/push-branch.sh" "$RESOLVER" "$PLUGIN/skills/pull-request/scripts/"
cp -p "${SCRIPT_DIR%/*/*/*}/lib/convention-key.sh" "${SCRIPT_DIR%/*/*/*}/lib/yaml-subset.awk" "${SCRIPT_DIR%/*/*/*}/lib/github-remote.sh" "${SCRIPT_DIR%/*/*/*}/lib/gh.sh" "$PLUGIN/lib/"
cp -p "${SCRIPT_DIR%/*/*/*}/scripts/lane-push.sh" "${SCRIPT_DIR%/*/*/*}/scripts/stale-base-overlap.sh" "$PLUGIN/scripts/"
cat >"$PLUGIN/skills/babysit-prs/scripts/babysit-postmerge.sh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$@" >"$LOG/preflight.argv"
if [[ -n \${PB_IDENTITY:-} ]]; then
  printf '{\n  "ok": true,\n  "identity": "%s"\n}\n' "\$PB_IDENTITY"
  exit 0
fi
printf '{\n  "ok": false,\n  "error": "agent-identity-unconfigured"\n}\n'
exit 2
EOF
chmod +x "$PLUGIN/skills/babysit-prs/scripts/babysit-postmerge.sh"
PUSH_BRANCH="$PLUGIN/skills/pull-request/scripts/push-branch.sh"

make_clone() {
  local name="$1"
  shift
  local base="$WORKDIR/$name"
  mkdir -p "$base"
  git init -q --bare "$base/origin.git"
  git clone -q "$base/origin.git" "$base/wc" 2>/dev/null
  git -C "$base/wc" commit -q --allow-empty -m init
  git -C "$base/wc" checkout -q -b "$BRANCH"
  for extra in "$@"; do
    git init -q --bare "$base/$extra.git"
    git -C "$base/wc" remote add "$extra" "$base/$extra.git"
  done
  for bare in "$base"/*.git; do
    git -C "$base/wc" push -q "$bare" "HEAD:refs/heads/trunk" 2>/dev/null
    git -C "$bare" symbolic-ref HEAD refs/heads/trunk
  done
  echo "$base/wc"
}

check() {
  local desc="$1" got="$2" want="$3"
  if [[ "$got" == "$want" ]]; then
    echo "PASS: $desc"
    PASS=$((PASS + 1))
  else
    echo "FAIL: $desc"
    echo "       got    '$got'"
    echo "       wanted '$want'"
    FAIL=$((FAIL + 1))
  fi
}

nonzero() { [[ $RC != 0 ]] && echo nonzero || echo zero; }

has_ref() {
  if git -C "$1" rev-parse --verify --quiet "refs/heads/$2" >/dev/null 2>&1; then echo yes; else echo no; fi
}
has_branch() { has_ref "$1.git" "$BRANCH"; }

login_stub() {
  mkdir -p "$1"
  # shellcheck disable=SC2016 # the stub body expands when it runs, not here.
  printf '#!/usr/bin/env bash\n[[ "$1" == api ]] && echo example-user && exit 0\n%s\n' "$2" >"$1/gh"
  chmod +x "$1/gh"
}

branch_config() {
  git -C "$1" config "branch.${BRANCH}.$2" 2>/dev/null || echo UNSET
}

wc=$(make_clone bootstrap)
(cd "$wc" && bash "$PUSH_BRANCH") >/dev/null 2>&1
check "bootstrap: -u fired, branch.remote set to origin" "$(branch_config "$wc" remote)" "origin"
check "bootstrap: origin received the branch" "$(has_branch "$WORKDIR/bootstrap/origin")" "yes"

wc=$(make_clone dir-bootstrap)
bash "$PUSH_BRANCH" --dir "$wc" >/dev/null 2>&1
check "dir-bootstrap: -u fired, branch.remote set to origin" "$(branch_config "$wc" remote)" "origin"
check "dir-bootstrap: merge ref names the pushed branch" "$(branch_config "$wc" merge)" "refs/heads/$BRANCH"
check "dir-bootstrap: origin received the branch" "$(has_branch "$WORKDIR/dir-bootstrap/origin")" "yes"

wc=$(make_clone dir-nontri)
git -C "$wc" config "branch.${BRANCH}.remote" origin
git -C "$wc" config "branch.${BRANCH}.merge" refs/heads/main
bash "$PUSH_BRANCH" --dir "$wc" >/dev/null 2>&1
check "dir-nontri: merge ref preserved (not rewritten by -u)" "$(branch_config "$wc" merge)" "refs/heads/main"
check "dir-nontri: origin received the branch" "$(has_branch "$WORKDIR/dir-nontri/origin")" "yes"

wc=$(make_clone dir-tri-pushdefault fork)
git -C "$wc" config remote.pushDefault fork
bash "$PUSH_BRANCH" --dir "$wc" >/dev/null 2>&1
check "dir pushDefault-tri: branch.remote NOT clobbered (stays unset)" "$(branch_config "$wc" remote)" "UNSET"
check "dir pushDefault-tri: fork received the branch" "$(has_branch "$WORKDIR/dir-tri-pushdefault/fork")" "yes"

wc=$(make_clone nontri)
git -C "$wc" config "branch.${BRANCH}.remote" origin
git -C "$wc" config "branch.${BRANCH}.merge" refs/heads/main
(cd "$wc" && bash "$PUSH_BRANCH") >/dev/null 2>&1
check "non-triangular: branch.remote stays origin" "$(branch_config "$wc" remote)" "origin"
check "non-triangular: merge ref preserved (not rewritten by -u)" "$(branch_config "$wc" merge)" "refs/heads/main"
check "non-triangular: origin received the branch" "$(has_branch "$WORKDIR/nontri/origin")" "yes"

wc=$(make_clone tri-pushremote upstream fork)
git -C "$wc" config "branch.${BRANCH}.remote" upstream
git -C "$wc" config "branch.${BRANCH}.pushRemote" fork
(cd "$wc" && bash "$PUSH_BRANCH") >/dev/null 2>&1
check "pushRemote-tri: fetch remote preserved (upstream)" "$(branch_config "$wc" remote)" "upstream"
check "pushRemote-tri: fork received the branch" "$(has_branch "$WORKDIR/tri-pushremote/fork")" "yes"
check "pushRemote-tri: origin did NOT receive the branch" "$(has_branch "$WORKDIR/tri-pushremote/origin")" "no"

wc=$(make_clone tri-pushdefault fork)
git -C "$wc" config remote.pushDefault fork
(cd "$wc" && bash "$PUSH_BRANCH") >/dev/null 2>&1
check "pushDefault-tri: branch.remote NOT clobbered (stays unset)" "$(branch_config "$wc" remote)" "UNSET"
check "pushDefault-tri: next fetch still resolves origin" "$(cd "$wc" && bash "$RESOLVER")" "origin"
check "pushDefault-tri: fork received the branch" "$(has_branch "$WORKDIR/tri-pushdefault/fork")" "yes"
check "pushDefault-tri: origin did NOT receive the branch" "$(has_branch "$WORKDIR/tri-pushdefault/origin")" "no"

wc=$(make_clone ambiguous fork upstream)
git -C "$wc" remote remove origin
git -C "$wc" config remote.pushDefault fork
(cd "$wc" && bash "$PUSH_BRANCH") >/dev/null 2>&1
push_exit=$?
check "fetch-ambiguous: push-branch.sh did not abort" "$push_exit" "0"
check "fetch-ambiguous: branch.remote not written" "$(branch_config "$wc" remote)" "UNSET"
check "fetch-ambiguous: fork received the branch" "$(has_branch "$WORKDIR/ambiguous/fork")" "yes"

wc=$(make_clone dot-upstream)
git -C "$wc" config "branch.${BRANCH}.remote" .
git -C "$wc" config "branch.${BRANCH}.merge" refs/heads/main
(cd "$wc" && bash "$PUSH_BRANCH") >/dev/null 2>&1
check "dot-upstream: branch.remote stays '.' (local-only preserved)" "$(branch_config "$wc" remote)" "."
check "dot-upstream: merge ref preserved (not rewritten by -u)" "$(branch_config "$wc" merge)" "refs/heads/main"
check "dot-upstream: origin received the branch" "$(has_branch "$WORKDIR/dot-upstream/origin")" "yes"

wc=$(make_clone merge-only)
git -C "$wc" config "branch.${BRANCH}.merge" refs/heads/main
(cd "$wc" && bash "$PUSH_BRANCH") >/dev/null 2>&1
check "merge-only: branch.remote not written (stays unset)" "$(branch_config "$wc" remote)" "UNSET"
check "merge-only: merge ref preserved (not rewritten by -u)" "$(branch_config "$wc" merge)" "refs/heads/main"
check "merge-only: origin received the branch" "$(has_branch "$WORKDIR/merge-only/origin")" "yes"

wc=$(make_clone pr-worktree)
git -C "$wc" push -q -u origin "$BRANCH" 2>/dev/null
git -C "$wc" remote set-url origin https://github.com/pr-worktree/origin.git
export PB_GITHUB_ROOT="$WORKDIR"
wt_b="$WORKDIR/pr-worktree/wt-b"
git -C "$wc" worktree add -q -b feat/b "$wt_b" 2>/dev/null
git -C "$wt_b" commit -q --allow-empty -m "merge base into b"
stub="$WORKDIR/pr-worktree/bin"
mkdir -p "$stub"
cat >"$stub/gh" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == api ]] && echo example-user && exit 0
[[ "$*" == *" 42 "* ]] && echo "feat/b pr-worktree/origin" && exit 0
[[ "$*" == *" 43 "* ]] && echo "feat/missing pr-worktree/origin" && exit 0
[[ "$*" == *" 44 "* ]] && echo "feat/b someone/fork" && exit 0
[[ "$*" == *" 45 "* ]] && echo "--mirror pr-worktree/origin" && exit 0
[[ "$*" == "pr view  "* ]] && echo "feat/x pr-worktree/origin" && exit 0
exit 1
STUB
chmod +x "$stub/gh"
stub_run() {
  ERR=$(cd "$wc" && PATH="$stub:$PATH" bash "$PUSH_BRANCH" "$@" 2>&1 >/dev/null)
  RC=$?
}
feat_b() { git -C "$1" rev-parse --verify --quiet refs/heads/feat/b; }
stub_run --pr 42
check "pr-worktree: --pr 42 exits 0" "$RC" "0"
check "pr-worktree: origin holds B's head commit" \
  "$(feat_b "$WORKDIR/pr-worktree/origin.git")" \
  "$(git -C "$wt_b" rev-parse HEAD)"
stub_run --pr 43
check "pr-worktree: head branch with no local branch exits non-zero" "$(nonzero)" "nonzero"
stub_run --pr ""
check "pr-worktree: --pr with no number exits non-zero" "$(nonzero)" "nonzero"
stub_run --pr 44
check "pr-worktree: head repository other than the push remote exits non-zero" "$(nonzero)" "nonzero"
git -C "$wc" update-ref refs/heads/--mirror HEAD
stub_run --pr 45
check "pr-worktree: head branch starting with '-' exits non-zero" "$(nonzero)" "nonzero"
wt_d="$WORKDIR/pr-worktree/wt-d"
git -C "$wc" worktree add -q --detach "$wt_d" feat/b 2>/dev/null
git -C "$wt_d" commit -q --allow-empty -m "fix on a detached head"
stub_run --dir "$wt_d" --pr 42
check "pr-worktree: --dir --pr exits 0" "$RC" "0"
check "pr-worktree: --dir pushed that checkout's detached HEAD to the PR head branch" \
  "$(feat_b "$WORKDIR/pr-worktree/origin.git")" \
  "$(git -C "$wt_d" rev-parse HEAD)"
git -C "$wt_d" commit -q --allow-empty -m "second fix on a detached head"
stub_run --pr 42 --dir "$wt_d"
check "pr-worktree: --pr --dir exits 0" "$RC" "0"
check "pr-worktree: --pr --dir pushed that checkout's HEAD to the PR head branch" \
  "$(feat_b "$WORKDIR/pr-worktree/origin.git")" \
  "$(git -C "$wt_d" rev-parse HEAD)"
for args in "--pr 42 extra" "--pr 42 --bogus" "feat/b extra" "--pr 42 feat/b" "--pr 42 --pr 43" "--dir"; do
  # shellcheck disable=SC2086 # word-split on purpose: each entry is an argv.
  stub_run $args
  check "pr-worktree: '$args' exits non-zero" "$(nonzero)" "nonzero"
  check "pr-worktree: '$args' is refused before any push" \
    "$([[ $ERR == *"push-branch.sh: "*"; not pushing"* ]] && echo refused || echo "$ERR")" "refused"
done
git init -q --bare "$WORKDIR/pr-worktree/other.git"
git -C "$wc" remote set-url --push origin https://github.com/pr-worktree/other.git
stub_run --pr 42
check "pr-worktree: push URL other than the PR head repository exits non-zero" "$(nonzero)" "nonzero"
check "pr-worktree: the other push URL did not receive the branch" \
  "$(feat_b "$WORKDIR/pr-worktree/other.git" || echo none)" "none"
git init -q --bare "$WORKDIR/elsewhere/pr-worktree/origin.git"
for url in "$WORKDIR/elsewhere/pr-worktree/origin.git" \
  https://github.com/elsewhere/pr-worktree/origin.git \
  git@github-work:pr-worktree/origin.git; do
  git -C "$wc" remote set-url --push origin "$url"
  stub_run --pr 42
  check "pr-worktree: push URL $url, not the github.com head repository, exits non-zero" \
    "$(nonzero)" "nonzero"
  check "pr-worktree: push URL $url is refused by the head-repository check" \
    "$([[ $ERR == *"not PR '42' head repository"* ]] && echo refused || echo "$ERR")" "refused"
  check "pr-worktree: push URL $url did not receive the branch" \
    "$(feat_b "$WORKDIR/elsewhere/pr-worktree/origin.git" || echo none)" "none"
done
for url in ssh://git@github.com/pr-worktree/origin.git git@github.com:pr-worktree/origin.git; do
  git -C "$wt_d" commit -q --allow-empty -m "push over $url"
  git -C "$wc" remote set-url --push origin "$url"
  stub_run --dir "$wt_d" --pr 42
  check "pr-worktree: push URL $url exits 0" "$RC" "0"
  check "pr-worktree: push URL $url pushed the PR head branch" \
    "$(feat_b "$WORKDIR/pr-worktree/origin.git")" \
    "$(git -C "$wt_d" rev-parse HEAD)"
done
unset PB_GITHUB_ROOT

LANE="example-lane[bot]"
lane_run() {
  rm -f "${LOG:?}"/*
  (cd "$1" && shift && PB_LOGIN="$LANE" PB_RECORD_PUSH=1 bash "$PUSH_BRANCH" "$@") >/dev/null 2>&1
  RC=$?
}
lane_dest() {
  if [[ -f "$LOG/push.argv" ]]; then tail -2 "$LOG/push.argv" | paste -sd' '; else echo NONE; fi
}
wc=$(make_clone lane)
git -C "$wc" remote set-url origin git@github.com:example-org/app.git
PB_IDENTITY="$LANE" lane_run "$wc"
check "lane: exit 0" "$RC" "0"
check "lane: the identity preflight ran for the base repository" \
  "$(paste -sd' ' "$LOG/preflight.argv" 2>/dev/null)" "--repo example-org/app --preflight"
check "lane: pushed through lane-push.sh (helper reset first)" \
  "$(head -2 "$LOG/push.argv" 2>/dev/null | paste -sd' ')" "-c credential.helper="
check "lane: pushed to the constructed https URL" "$(lane_dest)" \
  "https://github.com/example-org/app.git HEAD:refs/heads/$BRANCH"
check "lane: no upstream written" "$(branch_config "$wc" remote)" "UNSET"

PB_IDENTITY="other-lane[bot]" lane_run "$wc"
check "lane, acting login not the configured identity: exits non-zero" "$(nonzero)" "nonzero"
check "lane, acting login not the configured identity: nothing pushed" "$(lane_dest)" "NONE"

lane_run "$wc"
check "lane, preflight refused: exits non-zero" "$(nonzero)" "nonzero"
check "lane, preflight refused: nothing pushed" "$(lane_dest)" "NONE"

wt_l="$WORKDIR/lane/wt-b"
git -C "$wc" worktree add -q -b feat/b "$wt_l" 2>/dev/null
PB_IDENTITY="$LANE" lane_run "$wc" --pr 46
check "lane --pr: pushes the PR's head branch" "$(lane_dest)" \
  "https://github.com/example-org/app.git HEAD:refs/heads/feat/b"
check "lane --pr: pushes from the PR worktree" "$(cat "$LOG/push.cwd" 2>/dev/null)" "$(cd "$wt_l" && pwd -P)"

git -C "$wc" remote set-url --push origin https://github.com/other-org/app.git
PB_IDENTITY="$LANE" lane_run "$wc" --pr 46
check "lane --pr, push URL elsewhere: pushes to the PR's head repository" "$(lane_dest)" \
  "https://github.com/example-org/app.git HEAD:refs/heads/feat/b"

wt_ld="$WORKDIR/lane/wt-d"
git -C "$wc" worktree add -q --detach "$wt_ld" feat/b 2>/dev/null
PB_IDENTITY="$LANE" lane_run "$wc" --dir "$wt_ld" --pr 46
check "lane --dir: exit 0" "$RC" "0"
check "lane --dir: pushes from that checkout" "$(cat "$LOG/push.cwd" 2>/dev/null)" "$(cd "$wt_ld" && pwd -P)"
check "lane --dir: pushes the PR's head branch" "$(lane_dest)" \
  "https://github.com/example-org/app.git HEAD:refs/heads/feat/b"

PB_PR_HEAD_REPO=someone/fork PB_IDENTITY="$LANE" lane_run "$wc" --pr 46
check "lane --pr, fork head without --dir: exits non-zero" "$(nonzero)" "nonzero"
check "lane --pr, fork head without --dir: nothing pushed" "$(lane_dest)" "NONE"
PB_PR_HEAD_REPO=someone/fork PB_IDENTITY="$LANE" lane_run "$wc" --dir "$wt_ld" --pr 46
check "lane --dir --pr, fork head: exit 0" "$RC" "0"
check "lane --dir --pr, fork head: pushes to the fork's head" "$(lane_dest)" \
  "https://github.com/someone/fork.git HEAD:refs/heads/feat/b"

wc=$(make_clone lane-idle)
git -C "$wc" remote set-url origin https://github.com/example-org/app.git
git -C "$wc" branch -q feat/idle
PB_IDENTITY="$LANE" lane_run "$wc" feat/idle
check "lane, idle branch: exits non-zero" "$(nonzero)" "nonzero"
check "lane, idle branch: nothing pushed" "$(lane_dest)" "NONE"

wc=$(make_clone operator)
rm -f "${LOG:?}"/*
(cd "$wc" && PB_LOGIN=operator-example bash "$PUSH_BRANCH") >/dev/null 2>&1
check "operator: the remote received the branch by plain git" "$(has_branch "$WORKDIR/operator/origin")" "yes"
check "operator: no identity preflight" "$([[ -f $LOG/preflight.argv ]] && echo ran || echo none)" "none"

wc=$(make_clone login-fail)
rm -f "${LOG:?}"/*
(cd "$wc" && PB_LOGIN_FAIL=1 bash "$PUSH_BRANCH") >/dev/null 2>&1
check "login read failed: exit 0 on the operator path" "$?" "0"
check "login read failed: the remote received the branch by plain git" "$(has_branch "$WORKDIR/login-fail/origin")" "yes"
check "login read failed: no identity preflight" "$([[ -f $LOG/preflight.argv ]] && echo ran || echo none)" "none"

refuse_case() {
  local desc="$1" bare="$2" ref="$3" want_msg="$4" cwd="$5"
  shift 5
  local rc=0 err
  err=$(cd "$cwd" && PATH="${STUB:+$STUB:}$PATH" bash "$PUSH_BRANCH" "$@" 2>&1 >/dev/null) || rc=$?
  check "$desc: exits non-zero" "$([[ $rc != 0 ]] && echo nonzero || echo zero)" "nonzero"
  check "$desc: names why" "$([[ $err == *"$want_msg"*"; not pushing"* ]] && echo refused || echo "$err")" "refused"
  [[ -z $ref ]] || check "$desc: the remote did not receive '$ref'" "$(has_ref "$bare" "$ref")" "no"
}
ALWAYS="(main and master are always refused)"
STUB=""

wc=$(make_clone always)
bare="$WORKDIR/always/origin.git"
git -C "$wc" branch -q -f main
git -C "$wc" branch -q -f master
refuse_case "always, main named" "$bare" main "'main' is refused $ALWAYS" "$wc" main
refuse_case "always, master named" "$bare" master "'master' is refused $ALWAYS" "$wc" master
git -C "$wc" checkout -q main
refuse_case "always, main current" "$bare" main "'main' is refused $ALWAYS" "$wc"
refuse_case "always, --dir on main" "$bare" main "'main' is refused $ALWAYS" "$WORKDIR" --dir "$wc"

wc=$(make_clone remote-trunk)
bare="$WORKDIR/remote-trunk/origin.git"
git -C "$wc" branch -q trunk
git -C "$wc" branch -q -f main
git -C "$wc" branch -q -f master
remote_trunk=$(git -C "$bare" rev-parse refs/heads/trunk)
git -C "$wc" commit -q --allow-empty -m "local trunk ahead"
git -C "$wc" branch -q -f trunk HEAD
refuse_case "remote trunk, local HEAD unset" "$bare" "" \
  "'trunk' is the default branch of origin" "$wc" trunk
git -C "$wc" symbolic-ref refs/remotes/origin/HEAD refs/remotes/origin/main
refuse_case "remote trunk, local HEAD stale at main" "$bare" "" \
  "'trunk' is the default branch of origin" "$wc" trunk
check "remote trunk: the remote's trunk did not move" "$(git -C "$bare" rev-parse refs/heads/trunk)" "$remote_trunk"
refuse_case "remote trunk, main" "$bare" main "'main' is refused $ALWAYS" "$wc" main
refuse_case "remote trunk, master" "$bare" master "'master' is refused $ALWAYS" "$wc" master
(cd "$wc" && bash "$PUSH_BRANCH" "$BRANCH") >/dev/null 2>&1
check "remote trunk, control: a feature branch pushes" "$(has_ref "$bare" "$BRANCH")" "yes"

wc=$(make_clone lsremote-fail)
bare="$WORKDIR/lsremote-fail/origin.git"
git -C "$wc" remote set-url origin "$WORKDIR/lsremote-fail/missing.git"
git -C "$wc" remote set-url --push origin "$bare"
refuse_case "ls-remote failed" "$bare" "$BRANCH" \
  "the default branch of origin could not be read" "$wc" "$BRANCH"

wc=$(make_clone no-head)
bare="$WORKDIR/no-head/origin.git"
git -C "$bare" symbolic-ref HEAD refs/heads/absent
refuse_case "remote advertises no HEAD" "$bare" "$BRANCH" \
  "the default branch of origin could not be read" "$wc" "$BRANCH"

wc=$(make_clone check-mode)
bare="$WORKDIR/check-mode/origin.git"
git -C "$wc" branch -q -f main
refuse_case "--check main" "$bare" main "'main' is refused $ALWAYS" "$WORKDIR" --check --dir "$wc" main
(cd "$WORKDIR" && bash "$PUSH_BRANCH" --check --dir "$wc") >/dev/null 2>&1
check "--check, feature branch: exits 0" "$?" "0"
check "--check, feature branch: nothing pushed" "$(has_ref "$bare" "$BRANCH")" "no"

wc=$(make_clone default-pr)
git -C "$wc" branch -q -f main
git -C "$wc" remote set-url origin https://github.com/default-pr/origin.git
STUB="$WORKDIR/default-pr/bin"
mkdir -p "$STUB"
cat >"$STUB/gh" <<'STUB'
#!/usr/bin/env bash
[[ "$1" == api ]] && echo example-user && exit 0
[[ "$*" == *" 47 "* ]] && echo "main default-pr/origin default-pr/origin" && exit 0
[[ "$*" == *" 48 "* ]] && echo "main default-pr/origin base-org/app" && exit 0
exit 1
STUB
chmod +x "$STUB/gh"
export PB_GITHUB_ROOT="$WORKDIR"
refuse_case "--pr head main in the base repository" "$WORKDIR/default-pr/origin.git" main \
  "PR '47' head 'main' is refused $ALWAYS" "$wc" --pr 47
(cd "$wc" && PATH="$STUB:$PATH" bash "$PUSH_BRANCH" --pr 48) >/dev/null 2>&1
check "--pr fork head main: exits 0" "$?" "0"
check "--pr fork head main: the fork received main" "$(has_ref "$WORKDIR/default-pr/origin.git" main)" "yes"
STUB=""
unset PB_GITHUB_ROOT

enable_sync() {
  mkdir -p "$1/docs/conventions"
  echo 'sync_stale_base: true' >"$1/docs/conventions/source-control.yaml"
}
sync_clone() {
  local wc
  wc=$(make_clone "$1")
  printf '%s\n' 1 2 3 4 5 6 7 8 9 10 >"$wc/c.txt"
  [[ $2 != yes ]] || enable_sync "$wc"
  git -C "$wc" add -A
  git -C "$wc" commit -q -m shared
  git -C "$wc" push -q origin HEAD:refs/heads/trunk 2>/dev/null
  echo "$wc"
}
set_line() {
  awk -v n="$3" -v t="$4" 'NR == n { $0 = t } { print }' "$1/$2" >"$1/$2.new" && mv "$1/$2.new" "$1/$2"
  git -C "$1" add -A
  git -C "$1" commit -q -m "edit $2"
}
advance_base() {
  local o="$WORKDIR/$1/other"
  [[ -d $o ]] || git clone -q -b trunk "$WORKDIR/$1/origin.git" "$o" 2>/dev/null
  [[ -f $o/$2 ]] || : >"$o/$2"
  set_line "$o" "$2" "$3" "$4"
  git -C "$o" push -q origin trunk 2>/dev/null
}
diverge() {
  set_line "$1" c.txt 1 branch-one
  advance_base "$2" c.txt 10 base-ten
}
sync_run() {
  local wc="$1"
  shift
  rm -f "${LOG:?}"/*
  OLD_TIP=$(git -C "$wc" rev-parse HEAD)
  (cd "$wc" && bash "$PUSH_BRANCH" "$@") >/dev/null 2>"$LOG/err"
  RC=$?
}
parents() { git -C "$1" rev-list --parents -n 1 HEAD | wc -w | tr -d ' '; }
pushed() { git -C "$WORKDIR/$1/origin.git" rev-parse --verify --quiet "refs/heads/$BRANCH" || echo none; }
fetched() { [[ -s $LOG/fetch.log ]] && echo fetched || echo none; }
trunk_tip() { git -C "$WORKDIR/$1/origin.git" rev-parse refs/heads/trunk; }

wc=$(sync_clone sync-current yes)
set_line "$wc" c.txt 1 branch-one
sync_run "$wc"
check "sync, current base: exit 0" "$RC" "0"
check "sync, current base: the base was fetched" "$(fetched)" "fetched"
check "sync, current base: HEAD unchanged" "$(git -C "$wc" rev-parse HEAD)" "$OLD_TIP"
check "sync, current base: the remote received HEAD" "$(pushed sync-current)" "$OLD_TIP"

wc=$(sync_clone sync-disjoint yes)
set_line "$wc" c.txt 1 branch-one
advance_base sync-disjoint other.txt 1 base-only
sync_run "$wc"
check "sync, stale no overlap: exit 0" "$RC" "0"
check "sync, stale no overlap: HEAD unchanged" "$(git -C "$wc" rev-parse HEAD)" "$OLD_TIP"
check "sync, stale no overlap: the remote received HEAD" "$(pushed sync-disjoint)" "$OLD_TIP"

wc=$(sync_clone sync-overlap yes)
diverge "$wc" sync-overlap
sync_run "$wc"
check "sync, overlap: exit 0" "$RC" "0"
check "sync, overlap: HEAD is a merge commit" "$(parents "$wc")" "3"
check "sync, overlap: first parent is the old tip (history kept)" "$(git -C "$wc" rev-parse HEAD^1)" "$OLD_TIP"
check "sync, overlap: second parent is the base tip" "$(git -C "$wc" rev-parse HEAD^2)" "$(trunk_tip sync-overlap)"
check "sync, overlap: both edits are in the tree" "$(sed -n '1p;10p' "$wc/c.txt" | paste -sd' ')" "branch-one base-ten"
check "sync, overlap: unsigned repository, unsigned merge" \
  "$(git -C "$wc" cat-file commit HEAD | grep -c '^gpgsig')" "0"
check "sync, overlap: the remote received the merge" "$(pushed sync-overlap)" "$(git -C "$wc" rev-parse HEAD)"

ssh-keygen -q -t ed25519 -N '' -f "$WORKDIR/signkey" >/dev/null
sign_cfg() {
  git -C "$1" config gpg.format ssh
  git -C "$1" config user.signingkey "$WORKDIR/signkey"
}
wc=$(sync_clone sync-gpgsign yes)
sign_cfg "$wc"
git -C "$wc" config commit.gpgsign true
diverge "$wc" sync-gpgsign
sync_run "$wc"
check "sync, commit.gpgsign: exit 0" "$RC" "0"
check "sync, commit.gpgsign: HEAD is a merge commit" "$(parents "$wc")" "3"
check "sync, commit.gpgsign: the merge is signed" \
  "$(git -C "$wc" cat-file commit HEAD | grep -c '^gpgsig')" "1"
wc=$(sync_clone sync-signedtip yes)
sign_cfg "$wc"
printf 'branch-one\n' >"$wc/tip.txt"
awk 'NR == 1 { $0 = "branch-one" } { print }' "$wc/c.txt" >"$wc/c.new" && mv "$wc/c.new" "$wc/c.txt"
git -C "$wc" add -A
git -C "$wc" commit -q -S -m "signed tip"
advance_base sync-signedtip c.txt 10 base-ten
sync_run "$wc"
check "sync, signed tip: exit 0" "$RC" "0"
check "sync, signed tip: the merge is signed" \
  "$(git -C "$wc" cat-file commit HEAD | grep -c '^gpgsig')" "1"
check "sync, signed tip: HEAD is a merge commit" "$(parents "$wc")" "3"

wc=$(sync_clone sync-conflict yes)
set_line "$wc" c.txt 1 branch-one
advance_base sync-conflict c.txt 1 base-one
sync_run "$wc"
check "sync, conflict: exit 4" "$RC" "4"
check "sync, conflict: names the conflict" "$(grep -c 'conflicted; merge aborted; not pushing' "$LOG/err")" "1"
check "sync, conflict: no merge in progress" \
  "$(git -C "$wc" rev-parse -q --verify MERGE_HEAD >/dev/null && echo merging || echo clean)" "clean"
check "sync, conflict: HEAD unchanged" "$(git -C "$wc" rev-parse HEAD)" "$OLD_TIP"
check "sync, conflict: the remote did not receive the branch" "$(pushed sync-conflict)" "none"

wc=$(sync_clone sync-off no)
diverge "$wc" sync-off
sync_run "$wc"
check "sync, no config: exit 0" "$RC" "0"
check "sync, no config: nothing fetched" "$(fetched)" "none"
check "sync, no config: HEAD unchanged" "$(git -C "$wc" rev-parse HEAD)" "$OLD_TIP"
wc=$(sync_clone sync-flag-off yes)
diverge "$wc" sync-flag-off
sync_run "$wc" --no-sync-stale-base
check "sync, --no-sync-stale-base: exit 0" "$RC" "0"
check "sync, --no-sync-stale-base: nothing fetched" "$(fetched)" "none"
check "sync, --no-sync-stale-base: HEAD unchanged" "$(git -C "$wc" rev-parse HEAD)" "$OLD_TIP"
check "sync, --no-sync-stale-base: the remote received HEAD" "$(pushed sync-flag-off)" "$OLD_TIP"
sync_run "$wc" --check
check "sync, --check: nothing fetched" "$(fetched)" "none"

wc=$(sync_clone sync-flag-on no)
diverge "$wc" sync-flag-on
sync_run "$wc" --sync-stale-base
check "sync, --sync-stale-base: exit 0" "$RC" "0"
check "sync, --sync-stale-base: HEAD is a merge commit" "$(parents "$wc")" "3"
for args in "--sync-stale-base --no-sync-stale-base" "--sync-stale-base --sync-stale-base"; do
  # shellcheck disable=SC2086 # word-split on purpose: each entry is an argv.
  sync_run "$wc" $args
  check "sync, '$args': refused" "$RC" "1"
done

wc=$(sync_clone sync-stacked yes)
git -C "$wc" push -q origin HEAD:refs/heads/stack 2>/dev/null
git -C "$wc" remote set-url origin https://github.com/sync-stacked/origin.git
diverge "$wc" sync-stacked
PB_GITHUB_ROOT="$WORKDIR" PB_PR_BASE=stack PB_PR_BASE_REPO=sync-stacked/origin sync_run "$wc"
check "sync, stacked PR: exit 0" "$RC" "0"
check "sync, stacked PR: fetched its base" "$(grep -c 'origin +refs/heads/stack:' "$LOG/fetch.log")" "1"
check "sync, stacked PR: HEAD unchanged" "$(git -C "$wc" rev-parse HEAD)" "$OLD_TIP"
PB_GH_HINT=1 PB_GITHUB_ROOT="$WORKDIR" PB_PR_BASE=stack PB_PR_BASE_REPO=sync-stacked/origin sync_run "$wc"
check "sync, gh hint on stderr: still fetched the PR's base" "$(grep -c 'origin +refs/heads/stack:' "$LOG/fetch.log")" "1"
check "sync, gh hint on stderr: no skip" "$(grep -c 'sync-stale-base skipped' "$LOG/err")" "0"
PB_GITHUB_ROOT="$WORKDIR" PB_PR_BASE=stack PB_PR_BASE_REPO=elsewhere/app sync_run "$wc"
check "sync, base repository with no remote: exit 0" "$RC" "0"
check "sync, base repository with no remote: says why" "$(grep -c 'no remote fetches the base repository elsewhere/app' "$LOG/err")" "1"
check "sync, base repository with no remote: nothing fetched" "$(fetched)" "none"
check "sync, base repository with no remote: pushed" "$(pushed sync-stacked)" "$OLD_TIP"

wc=$(sync_clone sync-fork yes)
git init -q --bare "$WORKDIR/sync-fork/upstream.git"
git -C "$wc" push -q "$WORKDIR/sync-fork/upstream.git" HEAD:refs/heads/trunk 2>/dev/null
git -C "$WORKDIR/sync-fork/upstream.git" symbolic-ref HEAD refs/heads/trunk
git -C "$wc" remote add upstream https://github.com/sync-fork/upstream.git
git -C "$wc" remote set-url origin https://github.com/sync-fork/origin.git
PB_GITHUB_ROOT="$WORKDIR" git -C "$wc" fetch -q upstream
set_line "$wc" c.txt 1 branch-one
up="$WORKDIR/sync-fork/up"
git clone -q -b trunk "$WORKDIR/sync-fork/upstream.git" "$up" 2>/dev/null
set_line "$up" c.txt 10 upstream-ten
git -C "$up" push -q origin trunk 2>/dev/null
fork_stub="$WORKDIR/sync-fork/bin"
login_stub "$fork_stub" "echo '$BRANCH sync-fork/origin sync-fork/upstream trunk'"
PATH="$fork_stub:$PATH" PB_GITHUB_ROOT="$WORKDIR" sync_run "$wc" --pr 50
check "sync, fork head: exit 0" "$RC" "0"
check "sync, fork head: fetched the base from upstream" "$(grep -c 'upstream +refs/heads/trunk:' "$LOG/fetch.log")" "1"
check "sync, fork head: merged upstream's trunk" "$(git -C "$wc" rev-parse HEAD^2)" "$(git -C "$WORKDIR/sync-fork/upstream.git" rev-parse trunk)"

fork_base_clone() {
  local wc="$1" up_on="$2" up
  git init -q --bare "$WORKDIR/$3/upstream.git"
  up="$WORKDIR/$3/upseed"
  git clone -q "$WORKDIR/$3/upstream.git" "$up" 2>/dev/null
  git -C "$up" checkout -q -b trunk
  git -C "$wc" show HEAD:c.txt >"$up/c.txt"
  [[ $up_on != yes ]] || enable_sync "$up"
  git -C "$up" add -A
  git -C "$up" commit -q -m upstream
  git -C "$up" push -q origin trunk 2>/dev/null
  git -C "$WORKDIR/$3/upstream.git" symbolic-ref HEAD refs/heads/trunk
  git -C "$wc" remote add upstream "https://github.com/$3/upstream.git"
  git -C "$wc" remote set-url origin "https://github.com/$3/origin.git"
  PB_GITHUB_ROOT="$WORKDIR" git -C "$wc" fetch -q upstream
  git -C "$wc" merge -q --allow-unrelated-histories -X ours --no-edit upstream/trunk >/dev/null 2>&1
  set_line "$wc" c.txt 1 branch-one
  set_line "$up" c.txt 10 upstream-ten
  git -C "$up" push -q origin trunk 2>/dev/null
}
wc=$(sync_clone sync-fork-on yes)
fork_base_clone "$wc" no sync-fork-on
PB_GITHUB_ROOT="$WORKDIR" PB_PR_BASE=trunk PB_PR_BASE_REPO=sync-fork-on/upstream sync_run "$wc"
check "sync, fork turns it on, base does not: exit 0" "$RC" "0"
check "sync, fork turns it on, base does not: nothing fetched" "$(fetched)" "none"
check "sync, fork turns it on, base does not: HEAD unchanged" "$(git -C "$wc" rev-parse HEAD)" "$OLD_TIP"
wc=$(sync_clone sync-base-on no)
fork_base_clone "$wc" yes sync-base-on
PB_GITHUB_ROOT="$WORKDIR" PB_PR_BASE=trunk PB_PR_BASE_REPO=sync-base-on/upstream sync_run "$wc"
check "sync, base turns it on, fork does not: exit 0" "$RC" "0"
check "sync, base turns it on, fork does not: fetched from upstream" "$(grep -c 'upstream +refs/heads/trunk:' "$LOG/fetch.log")" "1"
check "sync, base turns it on, fork does not: merged upstream's trunk" "$(git -C "$wc" rev-parse HEAD^2)" "$(git -C "$WORKDIR/sync-base-on/upstream.git" rev-parse trunk)"

wc=$(sync_clone sync-quiet no)
git -C "$wc" remote add upstream "$WORKDIR/sync-quiet/origin.git"
git -C "$wc" fetch -q upstream
diverge "$wc" sync-quiet
PB_PR_BASE=trunk sync_run "$wc"
check "sync, off everywhere: exit 0" "$RC" "0"
check "sync, off everywhere: no forge read of the base" "$(grep -c . "$LOG/gh.log" 2>/dev/null || echo 0)" "0"
check "sync, off everywhere: nothing fetched" "$(fetched)" "none"
check "sync, off everywhere: one ls-remote (the default-branch check)" "$(wc -l <"$LOG/ls-remote.log" | tr -d ' ')" "1"

wc=$(sync_clone sync-head-config no)
enable_sync "$wc"
git -C "$wc" add -A
git -C "$wc" commit -q -m "head turns it on"
diverge "$wc" sync-head-config
sync_run "$wc"
check "sync, head-only config: exit 0" "$RC" "0"
check "sync, head-only config: nothing fetched" "$(fetched)" "none"
check "sync, head-only config: HEAD unchanged" "$(git -C "$wc" rev-parse HEAD)" "$OLD_TIP"

wc=$(make_clone sync-repo-rule)
printf '%s\n' 1 2 3 4 5 6 7 8 9 10 >"$wc/c.txt"
enable_sync "$wc"
mkdir -p "$wc/scripts"
printf '#!/usr/bin/env bash\necho "$*" >"%s/rule.argv"\nexit 0\n' "$LOG" >"$wc/scripts/check-stale-base-overlap.sh"
git -C "$wc" add -A
git -C "$wc" commit -q -m "shared with the base rule"
git -C "$wc" push -q origin HEAD:refs/heads/trunk 2>/dev/null
printf '#!/usr/bin/env bash\ntouch "%s/head-rule-ran"\nexit 1\n' "$LOG" >"$wc/scripts/check-stale-base-overlap.sh"
git -C "$wc" commit -q -am "head edits the rule"
diverge "$wc" sync-repo-rule
sync_run "$wc"
check "sync, repo rule: exit 0" "$RC" "0"
check "sync, repo rule: the base's copy ran with --check and the fetched base" "$(cat "$LOG/rule.argv" 2>/dev/null)" "--check origin/trunk"
check "sync, repo rule: the head's copy did not run" "$([[ -e $LOG/head-rule-ran ]] && echo ran || echo none)" "none"
check "sync, repo rule: its pass means no merge" "$(git -C "$wc" rev-parse HEAD)" "$OLD_TIP"

wc=$(sync_clone sync-stacked-rule yes)
git -C "$wc" checkout -q -b stack/base
mkdir -p "$wc/scripts"
printf '#!/usr/bin/env bash\ntouch "%s/stacked-rule-ran"\nexit 0\n' "$LOG" >"$wc/scripts/check-stale-base-overlap.sh"
git -C "$wc" add -A
git -C "$wc" commit -q -m "stacked base adds a rule"
set_line "$wc" c.txt 10 base-ten
git -C "$wc" push -q origin stack/base 2>/dev/null
STACK_TIP=$(git -C "$wc" rev-parse HEAD)
git -C "$wc" checkout -q "$BRANCH"
set_line "$wc" c.txt 1 branch-one
git -C "$wc" remote set-url origin "https://github.com/sync-stacked-rule/origin.git"
PB_GITHUB_ROOT="$WORKDIR" PB_PR_BASE=stack/base PB_PR_BASE_REPO=sync-stacked-rule/origin sync_run "$wc"
check "sync, stacked base's rule: exit 0" "$RC" "0"
check "sync, stacked base's rule: did not run" "$([[ -e $LOG/stacked-rule-ran ]] && echo ran || echo none)" "none"
check "sync, stacked base's rule: the overlapping paths merged the base" "$(git -C "$wc" rev-parse HEAD^2)" "$STACK_TIP"

wc=$(sync_clone sync-dirty yes)
diverge "$wc" sync-dirty
echo dirty >>"$wc/c.txt"
sync_run "$wc"
check "sync, dirty tree: exit 0" "$RC" "0"
check "sync, dirty tree: HEAD unchanged" "$(git -C "$wc" rev-parse HEAD)" "$OLD_TIP"
check "sync, dirty tree: says why" "$(grep -c 'uncommitted' "$LOG/err")" "1"

pre_run() {
  local wc="$1"
  shift
  OUT=$(cd "$wc" && bash "$PUSH_BRANCH" "$@" 2>"$LOG/err")
  RC=$?
}
pre_refused() {
  check "$1: refused" "$(nonzero)" "nonzero"
  check "$1: says why" "$(grep -c "$2" "$LOG/err")" "1"
  check "$1: prints no target" "$OUT" ""
}
TAB=$'\t'
pre_github_clone() {
  local wc
  wc=$(make_clone "$1")
  mkdir -p "$WORKDIR/$1/root/$2"
  mv "$WORKDIR/$1/origin.git" "$WORKDIR/$1/root/$2/app.git"
  git -C "$wc" remote set-url origin "https://github.com/$2/app.git"
  echo "$wc"
}
wc=$(pre_github_clone pre-ok example-org)
export PB_GITHUB_ROOT="$WORKDIR/pre-ok/root"
pre_run "$wc" --preflight "$BRANCH"
check "--preflight, feature branch: exit 0" "$RC" "0"
check "--preflight, feature branch: prints remote and branch" "$OUT" "origin${TAB}${BRANCH}"
check "--preflight, feature branch: nothing pushed" "$(has_ref "$WORKDIR/pre-ok/root/example-org/app.git" "$BRANCH")" "no"
check "--preflight, feature branch: no upstream written" "$(branch_config "$wc" remote)" "UNSET"

git -C "$wc" checkout -q --detach
pre_run "$wc" --preflight
pre_refused "--preflight, detached HEAD with no branch" 'needs a branch name'
pre_run "$wc" --preflight "$BRANCH"
check "--preflight, detached HEAD, branch named: prints the target" "$OUT" "origin${TAB}${BRANCH}"
pre_run "$wc" --preflight --check "$BRANCH"
check "--preflight with --check: refused" "$(nonzero)" "nonzero"
unset PB_GITHUB_ROOT

wc=$(make_clone pre-default)
git -C "$wc" branch -q -f main
pre_run "$wc" --preflight main
pre_refused "--preflight, main" "'main' is refused"
check "--preflight, main: nothing pushed" "$(has_ref "$WORKDIR/pre-default/origin.git" main)" "no"

pr_stub() { login_stub "$WORKDIR/pre-stub" "echo '$1'"; }

wc=$(pre_github_clone pre-fork elsewhere)
git -C "$wc" branch -q feat/b
pr_stub "feat/b example-org/app example-org/app"
PATH="$WORKDIR/pre-stub:$PATH" PB_GITHUB_ROOT="$WORKDIR/pre-fork/root" pre_run "$wc" --preflight --pr 42
pre_refused "--preflight, push URL not the PR's head repository" "not PR '42' head repository"

wc=$(make_clone pre-forkhead)
git -C "$wc" branch -q feat/b
pr_stub "feat/b fork-owner/app example-org/app"
PATH="$WORKDIR/pre-stub:$PATH" pre_run "$wc" --preflight --pr 42
pre_refused "--preflight, fork head" 'head is in a fork'
pr_stub "feat/b example-org/app"
PATH="$WORKDIR/pre-stub:$PATH" pre_run "$wc" --preflight --pr 42
check "--preflight, base repository unread: refused" "$(nonzero)" "nonzero"
check "--preflight, base repository unread: prints no target" "$OUT" ""

wc=$(pre_github_clone pre-noprfork fork-owner)
PB_GITHUB_ROOT="$WORKDIR/pre-noprfork/root" pre_run "$wc" --preflight "$BRANCH"
pre_refused "--preflight, branch on a fork remote" "not repository 'example-org/app'"

wc=$(pre_github_clone pre-noprread example-org)
login_stub "$WORKDIR/pre-noread" "exit 1"
PATH="$WORKDIR/pre-noread:$PATH" PB_GITHUB_ROOT="$WORKDIR/pre-noprread/root" pre_run "$wc" --preflight "$BRANCH"
pre_refused "--preflight, repository unread" 'the repository could not be read'

wc=$(make_clone pre-login)
PB_LOGIN_FAIL=1 pre_run "$wc" --preflight "$BRANCH"
pre_refused "--preflight, login read failed" 'acting login could not be read'
check "--preflight, login read failed: nothing pushed" "$(has_branch "$WORKDIR/pre-login/origin")" "no"

wc=$(make_clone pre-lane)
rm -f "$LOG/push.argv"
PB_LOGIN="$LANE" PB_IDENTITY="$LANE" PB_RECORD_PUSH=1 pre_run "$wc" --preflight "$BRANCH"
pre_refused "--preflight in a lane" 'refused in a lane'
check "--preflight in a lane: lane-push.sh did not run" "$(lane_dest)" "NONE"

if command -v python3 >/dev/null 2>&1 && command -v jq >/dev/null 2>&1; then
  cp -p "${SCRIPT_DIR}/media.py" "$PLUGIN/skills/pull-request/scripts/"
  mkdir -p "$PLUGIN/tools/reviewer-media"
  cp -Rp "${SCRIPT_DIR%/*/*/*}/tools/reviewer-media/lib" "$PLUGIN/tools/reviewer-media/"
  MEDIA="$WORKDIR/media"
  mkdir -p "$MEDIA/bin"
  cat >"$MEDIA/bin/gh" <<EOF
#!/usr/bin/env bash
printf '%s\n' "\$*" >>"$MEDIA/calls"
[[ "\$1" == api ]] && echo example-user && exit 0
if [[ "\$1 \$2" == "pr list" ]]; then
  [[ -f "$MEDIA/no-pr" ]] || echo 7
  exit 0
fi
if [[ "\$1 \$2" == "pr view" && " \$* " == *" number,url,headRefOid,body,labels "* ]]; then
  [[ -f "$MEDIA/body" ]] || exit 1
  jq -n --rawfile body "$MEDIA/body" '{number: 7, url: "https://github.com/example-org/app/pull/7",
    headRefOid: "0000000000000000000000000000000000000000", body: \$body, labels: []}'
  exit 0
fi
if [[ "\$1 \$2" == "pr edit" ]]; then
  while ((\$#)); do
    [[ "\$1" != --body-file ]] || { cp "\$2" "$MEDIA/body"; echo edit >>"$MEDIA/edits"; }
    shift
  done
  exit 0
fi
exit 1
EOF
  chmod +x "$MEDIA/bin/gh"
  OLD_SHA=1111111111111111111111111111111111111111
  media_body() {
    printf '%s\n' 'Closes #12' '' '<!-- reviewer-media:start -->' '## Reviewer media' '' \
      "<!-- reviewer-media:posted $1 -->" '' 'https://github.com/user-attachments/assets/video.mp4' \
      '<!-- reviewer-media:end -->' '' '## Summary' '' 'Text.' >"$MEDIA/body"
    : >"$MEDIA/edits"
  }
  media_run() {
    (cd "$1" && shift && PATH="$MEDIA/bin:$PATH" bash "$PUSH_BRANCH" "$@") >/dev/null 2>"$LOG/err"
    RC=$?
  }
  reject_push() {
    printf '#!/bin/sh\nexit 1\n' >"$1/hooks/pre-receive"
    chmod +x "$1/hooks/pre-receive"
  }

  wc=$(make_clone media-stale)
  media_body "$OLD_SHA"
  media_run "$wc"
  check "stale media: the push exits 0" "$RC" "0"
  check "stale media: origin received the branch" "$(has_branch "$WORKDIR/media-stale/origin")" "yes"
  check "stale media: the section says which commit it shows" \
    "$(grep -c "^Out of date: shows commit $OLD_SHA\$" "$MEDIA/body")" "1"
  check "stale media: the posted line is replaced, not kept" "$(grep -c 'reviewer-media:posted' "$MEDIA/body")" "0"
  check "stale media: every line outside the markers is kept" \
    "$(sed '/reviewer-media:start/,/reviewer-media:end/d' "$MEDIA/body" | paste -sd'|')" "Closes #12|||## Summary||Text."
  check "stale media: the push reports the note" "$(grep -c 'Out of date: shows commit' "$LOG/err")" "1"

  wc=$(make_clone media-current)
  media_body "$(git -C "$wc" rev-parse HEAD)"
  media_run "$wc"
  check "current media: the push exits 0" "$RC" "0"
  check "current media: a section for the pushed commit is not edited" "$(grep -c . "$MEDIA/edits")" "0"

  wc=$(make_clone media-dir)
  media_body "$OLD_SHA"
  media_run "$WORKDIR" --dir "$wc" "$BRANCH"
  check "stale media, --dir: the push exits 0" "$RC" "0"
  check "stale media, --dir: origin received the branch" "$(has_branch "$WORKDIR/media-dir/origin")" "yes"
  check "stale media, --dir: the section says which commit it shows" \
    "$(grep -c "^Out of date: shows commit $OLD_SHA\$" "$MEDIA/body")" "1"

  wc=$(make_clone media-unread)
  rm -f "$MEDIA/body"
  media_run "$wc"
  check "stale media, PR unread: the push still exits 0" "$RC" "0"
  check "stale media, PR unread: origin received the branch" "$(has_branch "$WORKDIR/media-unread/origin")" "yes"

  wc=$(make_clone media-resolve)
  media_body "$OLD_SHA"
  : >"$MEDIA/calls"
  media_run "$wc"
  check "stale media, by branch: the PR is looked up by its head branch" \
    "$(grep -c "^pr list --head $BRANCH " "$MEDIA/calls")" "1"
  check "stale media, by branch: media.py reads the PR by number, not the branch name" \
    "$(grep -c '^pr view 7 ' "$MEDIA/calls")" "1"

  wc=$(make_clone media-no-pr)
  media_body "$OLD_SHA"
  : >"$MEDIA/no-pr"
  media_run "$wc"
  check "stale media, no PR for the branch: the push exits 0" "$RC" "0"
  check "stale media, no PR for the branch: nothing is edited" "$(grep -c . "$MEDIA/edits")" "0"
  rm -f "$MEDIA/no-pr"

  wc=$(make_clone media-rejected)
  media_body "$OLD_SHA"
  reject_push "$WORKDIR/media-rejected/origin.git"
  media_run "$wc"
  check "stale media, push refused: the push fails" "$((RC != 0))" "1"
  check "stale media, push refused: the section is not marked out of date" "$(grep -c . "$MEDIA/edits")" "0"

  wc=$(make_clone media-dir-rejected)
  media_body "$OLD_SHA"
  reject_push "$WORKDIR/media-dir-rejected/origin.git"
  media_run "$WORKDIR" --dir "$wc" "$BRANCH"
  check "stale media, --dir push refused: the push fails" "$((RC != 0))" "1"
  check "stale media, --dir push refused: the section is not marked out of date" "$(grep -c . "$MEDIA/edits")" "0"
else
  echo "SKIP: stale reviewer media cases need python3 and jq"
fi

echo
echo "Results: ${PASS} passed, ${FAIL} failed"
[[ $FAIL -eq 0 ]]
