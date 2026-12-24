# shellcheck shell=bash disable=SC2034,SC2153,SC2154  # false-positive: BUPM_* and MG_* state and the _bupm_* helpers come from merge-guard.sh and merge-readiness.sh, which run beside this file

BUPM_MAX_TARGETS=8

_bupm_note() {
  local f
  local -a fields=("$BUPM_FORM" "$BUPM_AUTO" "$BUPM_REPO" "$BUPM_NUM" "$BUPM_SEL" "$BUPM_NODE" "$BUPM_UNRESOLVED" "$BUPM_ADMIN" "$BUPM_ADMIN_VAR" "$BUPM_CD_ANY")
  BUPM_TARGETS+=("")
  for f in "${fields[@]}"; do BUPM_TARGETS[-1]+="${f//$'\x1f'/ }"$'\x1f'; done
  BUPM_FORM="" BUPM_AUTO=0 BUPM_REPO="" BUPM_NUM="" BUPM_SEL="" BUPM_NODE="" BUPM_UNRESOLVED="" BUPM_ADMIN=0 BUPM_ADMIN_VAR=""
}

_bupm_load() {
  BUPM_HOST=""
  IFS=$'\x1f' read -r -d '' BUPM_FORM BUPM_AUTO BUPM_REPO BUPM_NUM BUPM_SEL BUPM_NODE BUPM_UNRESOLVED BUPM_ADMIN BUPM_ADMIN_VAR BUPM_CD _ <<<"$1" || :
}

_bupm_set_once_jq='def params: [.. | objects | select(.Type? == "ParamExp") | .Param.Value];
def bare: (.Negated or .Background or .Coprocess or .Redirs) | not;
def sets_only: bare and (.Cmd | if .Type == "CallExpr" then ((.Args // []) | length) == 0 and (any(.. | objects; .Type? == "CmdSubst") | not)
  elif .Type == "BinaryCmd" and .Op == "&&" then (.X | sets_only) and (.Y | sets_only) else false end);
def always: if bare | not then empty
  elif .Cmd.Type == "CallExpr" and ((.Cmd.Args // []) | length) == 0 then .Cmd.Assigns[]
  elif .Cmd.Type == "BinaryCmd" and .Cmd.Op == "&&" then (.Cmd.X | always), (.Cmd | select(.X | sets_only) | .Y | always)
  else empty end;
. as $file
| [.Stmts[] | always] as $always
| [.. | objects | (.Assigns[]?, (select(.Type? == "DeclClause") | .Args[]?), (select(.Type? == "ForClause") | .Loop | select(.Name != null))) | select(.Name != null)] as $sets
| def once($d): . as $n | [$sets[] | select(.Name.Value == $n)] as $s
    | $d < 9 and ($s | length) == 1 and ($s[0] | .Type? == "WordIter" or any($always[]; .Name.Pos == $s[0].Name.Pos)) and all($s[0] | (.Value, .Items) | params[]; once($d + 1));
[$w | scan("\\$\\{?([A-Za-z_][A-Za-z0-9_]*|[^A-Za-z{])")[0]] | length > 0 and all(.[]; once(0))'

_bupm_set_once() {
  local sh=""
  local -a to=()
  hook::_bps_find_shfmt && sh=$(hash -t shfmt) || return 1
  command -v timeout >/dev/null 2>&1 && to=(timeout "${HOOK_BPS_TIMEOUT:-5}")
  printf '%s' "$COMMAND" | ${to[@]+"${to[@]}"} "$sh" -ln bash --to-json 2>/dev/null |
    jq -e --arg w "$1" "$_bupm_set_once_jq" >/dev/null 2>&1
}

_bupm_known_values() {
  [[ "$TOOL_NAME" != PowerShell ]] && hook::bash_binding "$1" "$COMMAND" || return 1
  [[ "$HOOK_BIND_KIND" == for ]] && return 0
  [[ "$HOOK_BIND_KIND" == literal ]] && ((${#HOOK_BIND_IF_FAILED[@]} == 0)) && _bupm_set_once "$1"
}

_bupm_set_host() {
  _bupm_rhost="$1" _bupm_hosted=1
  _bupm_norm_host
  BUPM_HOST="$_bupm_rhost"
  _mg_host_known "$BUPM_HOST" ||
    _bupm_refuse_target "gh is not signed in to $BUPM_HOST (no entry in its hosts.yml, and GH_HOST is not that host), and the guard sends nothing to such a host"
}

_bupm_pr_unreadable() {
  if [[ "$BUPM_ERR" == *"HTTP 404"* && "$BUPM_REPO" != *'{'* ]]; then
    _bupm_refuse_target "GitHub answered HTTP 404 for ${BUPM_REPO}${BUPM_NUM:+#$BUPM_NUM}, so the guard cannot tell which pull request this merge targets"
  fi
  _bupm_unchecked "$BUPM_ERR"
}

_bupm_check_repo() {
  _mg_repo_ok "$BUPM_REPO" || _bupm_refuse_target "$BUPM_REPO is not an owner/repo name"
}

_bupm_check_target() {
  if [[ "$BUPM_FORM" == gh-pr-merge && -z "$BUPM_REPO" && ! "$BUPM_SEL" =~ ^https?:// ]]; then
    ((BUPM_CD)) &&
      _bupm_refuse_target "the command changes directory before the merge and names no -R repository, so the merge may not run in the session's repository"
    ((BUPM_GHREPO)) &&
      _bupm_refuse_target "the command names GH_REPO or GH_HOST and no -R repository, so the merge may not run in the session's repository"
  fi

  if [[ "$BUPM_FORM" == graphql ]]; then
    [[ -n "$BUPM_NODE" ]] || _bupm_refuse "the mutation's pull request id is not a literal PR_ node id in the command"
  fi
  command -v gh >/dev/null 2>&1 || _bupm_unchecked "gh is not on PATH"

  [[ -n "$BUPM_REPO" ]] || BUPM_REPO="{owner}/{repo}"

  _bupm_hosted=0
  if [[ "$BUPM_REPO" =~ ^([^/]+)/([^/]+/[^/]+)$ ]]; then
    BUPM_REPO="${BASH_REMATCH[2]}"
    _bupm_set_host "${BASH_REMATCH[1]}"
  fi

  if [[ "$BUPM_REPO" == repository-id:/* ]]; then
    BUPM_REPO="repositories/${BUPM_REPO#*/}"
    _bupm_api "$BUPM_REPO" --jq .full_name || _bupm_pr_unreadable
    BUPM_REPO="$BUPM_OUT"
  fi
  _bupm_check_repo

  ((BUPM_HOSTNAMED && ! _bupm_hosted)) && [[ ! ("$BUPM_FORM" == gh-pr-merge && "$BUPM_SEL" =~ ^https?://) ]] &&
    _bupm_refuse_target "the command names GH_HOST or --hostname, but the merge's own repository names no host, so the guard cannot tell which host it merges on; on github.com write -R github.com/owner/repo"

  if [[ "$BUPM_FORM" == graphql ]]; then
    _bupm_api graphql -f query='query($id:ID!){node(id:$id){... on PullRequest{number repository{nameWithOwner}}}}' \
      -f id="$BUPM_NODE" --jq '.data.node | "\(.repository.nameWithOwner) \(.number)"' || {
      [[ "$BUPM_ERR" =~ (Bad\ credentials|HTTP\ 401|gh\ auth\ login|not\ logged\ in) ]] &&
        _bupm_unchecked "node $BUPM_NODE: $BUPM_ERR"
      _bupm_refuse "node $BUPM_NODE could not be read: $BUPM_ERR"
    }
    read -r BUPM_REPO BUPM_NUM <<<"$BUPM_OUT"
    [[ "$BUPM_NUM" =~ ^[0-9]+$ ]] || _bupm_refuse "node $BUPM_NODE is not a pull request"
  fi

  if [[ "$BUPM_FORM" == gh-pr-merge ]]; then
    local _bupm_branch="" _bupm_head a
    if [[ "$BUPM_SEL" =~ ^#?([0-9]+)$ ]]; then
      BUPM_NUM="${BASH_REMATCH[1]}"
    elif [[ "$BUPM_SEL" =~ ^https?://([^/]+)/([^/]+/[^/]+)/pull/([0-9]+) ]]; then
      BUPM_REPO="${BASH_REMATCH[2]}"
      BUPM_NUM="${BASH_REMATCH[3]}"
      a="${BASH_REMATCH[1]##*@}"
      _bupm_check_repo
      _bupm_set_host "${a%%:*}"
    elif [[ -n "$BUPM_SEL" ]]; then
      _bupm_branch="$BUPM_SEL"
    else
      _bupm_branch=$(hook::git_untrusted -C "${BUPM_CWD:-.}" branch --show-current 2>/dev/null) || _bupm_branch=""
      [[ -n "$_bupm_branch" ]] || _bupm_refuse_target "no PR was named and the current branch could not be read"
    fi
    if [[ -z "$BUPM_NUM" ]]; then
      _mg_urlencode _bupm_head "$_bupm_branch"
      [[ "$_bupm_branch" == *:* ]] || _bupm_head="${BUPM_REPO%%/*}:$_bupm_head"
      _bupm_api "repos/$BUPM_REPO/pulls?state=open&head=$_bupm_head" --jq '.[0].number // empty' ||
        _bupm_pr_unreadable
      BUPM_NUM="$BUPM_OUT"
      [[ "$BUPM_NUM" =~ ^[0-9]+$ ]] || _bupm_refuse_target "no open pull request found for branch $_bupm_head; for a fork's branch write <fork-owner>:<branch> or the PR number"
    fi
  fi

  [[ "$BUPM_NUM" =~ ^[0-9]+$ ]] || _bupm_unchecked "the pull request number could not be read"

  if ((BUPM_ADMIN)); then
    [[ -n "$BUPM_ADMIN_VAR" ]] &&
      _bupm_block admin-unresolved \
        "BLOCKED: this merge's --admin value $BUPM_ADMIN_VAR is not literal, so guardrails cannot tell whether it merges around a merge queue." \
        'Fix: write --admin literally, or leave it off.'
    _bupm_q=""
    _bupm_qerr=""
    _bupm_qrepo="${BUPM_REPO}#${BUPM_NUM}"
    if [[ "${CLAUDE_CODE_REMOTE:-}" != true ]]; then
      # -F and @ values: https://cli.github.com/manual/gh_api
      _bupm_of=-f _bupm_rf=-f
      [[ "${BUPM_REPO%%/*}" == '{owner}' ]] && _bupm_of=-F
      [[ "${BUPM_REPO#*/}" == '{repo}' ]] && _bupm_rf=-F
      if _bupm_api graphql -f query='query($o:String!,$r:String!,$n:Int!){repository(owner:$o,name:$r){pullRequest(number:$n){isMergeQueueEnabled}}}' \
        "$_bupm_of" o="${BUPM_REPO%%/*}" "$_bupm_rf" r="${BUPM_REPO#*/}" -F n="$BUPM_NUM" \
        --jq '.data.repository.pullRequest.isMergeQueueEnabled'; then
        _bupm_q="$BUPM_OUT"
      else
        _bupm_qerr="$BUPM_ERR"
      fi
    fi
    if [[ "$_bupm_q" != true && "$_bupm_q" != false ]]; then
      if _bupm_api "repos/$BUPM_REPO/pulls/$BUPM_NUM" --jq '.base.ref // empty' && [[ -n "$BUPM_OUT" ]]; then
        _bupm_qref=""
        _mg_urlencode _bupm_qref "$BUPM_OUT"
        if _bupm_api "repos/$BUPM_REPO/rules/branches/$_bupm_qref" --jq 'any(.[]?; .type == "merge_queue")'; then
          _bupm_q="$BUPM_OUT"
          [[ "$_bupm_q" == false ]] &&
            _bupm_q="" _bupm_qerr="${_bupm_qerr:+$_bupm_qerr; }the REST rules read sees a ruleset's merge queue, not one branch protection requires"
        else
          _bupm_qerr="$BUPM_ERR"
        fi
      else
        _bupm_qerr="${BUPM_ERR:-the pull request names no base branch}"
      fi
    fi
    [[ "$_bupm_q" == true ]] &&
      _bupm_block admin-merge-queue \
        "BLOCKED: $_bupm_qrepo merges into a branch that uses a merge queue, so this --admin merge is refused: it would merge around the queue and skip the merge group's checks." \
        "Fix: arm auto-merge, which enqueues the pull request: gh pr merge $BUPM_NUM -R <owner>/<repo> --auto --match-head-commit <head sha>. If only a review nobody else can give still blocks it, report that to the user."
    if [[ "$_bupm_q" != false ]]; then
      ((MG_RATE_LIMITED)) &&
        _bupm_block rate-limited "BLOCKED: guardrails could not check whether $_bupm_qrepo merges into a branch that uses a merge queue (${_bupm_qerr:-no answer})." \
          'Fix: retry the merge after the GitHub rate-limit cool-down ends.'
      _bupm_msg="guardrails merge-guard: could not tell whether $_bupm_qrepo merges into a branch that uses a merge queue (${_bupm_qerr:-no answer}), so this --admin merge runs without that check. Never merge around a merge queue with --admin; arm auto-merge there."
      hook::emit_channels PreToolUse "$_bupm_msg" "$_bupm_msg"
    fi
  fi

  MG_REPO="$BUPM_REPO" MG_NUM="$BUPM_NUM" MG_HOST="$BUPM_HOST" MG_CWD="$BUPM_CWD" MG_AUTO="$BUPM_AUTO" MG_HEAD=""
  merge_readiness::check
}

_bupm_check_targets() {
  local t i dir rc refused=0 doc
  local -a wanted=() pids=()
  for t in "${BUPM_TARGETS[@]}"; do
    _bupm_load "$t"
    [[ -z "$BUPM_UNRESOLVED" ]] || _bupm_refuse_target "$BUPM_UNRESOLVED"
    if ((${#BUPM_TARGETS[@]} > 1)) && [[ ! "$BUPM_SEL" =~ ^https?:// ]]; then
      [[ "$BUPM_FORM" != gh-pr-merge || -n "$BUPM_SEL" ]] ||
        _bupm_refuse_target "this command holds ${#BUPM_TARGETS[@]} merges and one of them names no pull request, so it depends on the branch checked out by then"
      ((BUPM_CD_ANY)) && [[ "$BUPM_REPO" == *'{'* || ("$BUPM_FORM" == gh-pr-merge && -z "$BUPM_REPO") ]] &&
        _bupm_refuse_target "this command holds ${#BUPM_TARGETS[@]} merges, changes directory and names no repository for one of them"
    fi
    for i in ${wanted[@]+"${wanted[@]}"}; do [[ "$i" == "$t" ]] && continue 2; done
    wanted+=("$t")
  done
  if ((${#wanted[@]} == 1)); then
    _bupm_load "${wanted[0]}"
    _bupm_check_target
  fi
  ((${#wanted[@]} <= BUPM_MAX_TARGETS)) ||
    _bupm_refuse_target "this command holds ${#wanted[@]} merges, more than the $BUPM_MAX_TARGETS the guard can check in time; put fewer in one command"
  BUPM_MANY=1
  dir="$(mktemp -d 2>/dev/null)" || _bupm_refuse_target "this command holds ${#wanted[@]} merges and the guard has no folder for their checks; run each merge as its own command"
  for i in "${!wanted[@]}"; do
    (
      trap - EXIT
      # shellcheck disable=SC2329 # false-positive: hook::emit_channels calls it
      hook::emit_document() { printf '%s\n' "$1"; }
      _bupm_load "${wanted[i]}"
      _bupm_check_target
    ) >"$dir/$i.out" 2>"$dir/$i.err" &
    pids+=("$!")
  done
  for i in "${!pids[@]}"; do
    rc=0
    wait "${pids[i]}" || rc=$?
    ((rc == 0)) && continue
    refused=1
    cat "$dir/$i.err" >&2
    ((rc == 2)) || printf 'BLOCKED: the check of merge %s in this command ended with status %s. Fix: run each merge as its own command.\n' "$((i + 1))" "$rc" >&2
  done
  if ((refused == 0)); then
    while IFS= read -r doc; do hook::emit_document "$doc"; done < <(cat "$dir"/*.out)
  fi
  rm -rf "$dir"
  exit "$((refused * 2))"
}
