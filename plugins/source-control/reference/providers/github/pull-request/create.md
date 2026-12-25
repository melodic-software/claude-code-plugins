# GitHub: pull-request create

The GitHub commands behind the pull-request skill's
[create phase](../../../../skills/pull-request/reference/create.md). The phase owns every step,
gate and prompt; this file holds the commands and the GitHub and `gh` facts behind them.

## Default branch over REST

`gh repo view --json` sends the same `RepositoryInfo` GraphQL query `gh pr create` does, so in a
sandboxed session it fails with `HTTP 403`. Substitute:

```bash
DEFAULT_BRANCH=$(gh api "repos/{owner}/{repo}" --jq '.default_branch')
```

## Read the open state at the base branch

The repository level of `pr_open_state` comes from the PR's base branch in the base repository,
never from the working tree or the branch being opened. A 404 means the level is unset.

```bash
gh api "repos/<base-owner>/<repo>/contents/config/source-control.yaml?ref=<base-branch>" \
  -H "Accept: application/vnd.github.raw" 2>/dev/null ||
  gh api "repos/<base-owner>/<repo>/contents/docs/conventions/source-control.yaml?ref=<base-branch>" \
    -H "Accept: application/vnd.github.raw"
```

## Closes line without a tracker

```bash
# Keep a $REPO already resolved. Triangular flow: REPO=<base-owner>/<repo>. <checkout> is $WT under §2.7.
[[ -n "${REPO:-}" ]] || REPO=$(bash "<skill-dir>/scripts/target-repo.sh" --dir "<checkout>") || exit 1
CLOSES_LINE=""
REFS_LINES=""  # newline-separated `Refs #Y — <why>` bullets for the ## Related section, populated
                # by the multi-issue or orphan-PR prompts below; never a closing keyword and
                # not a linkage line — see §2.4.1 for routing.
ISSUE_BODY=""
if [[ "$ISSUE_NUM" =~ ^[0-9]+$ ]]; then   # the GitHub default needs an issue number
  # Validate issue exists in current repo before shipping `Closes #N`.
  # GitHub auto-close only fires when the issue exists, lives in this repo,
  # and is open at merge time. A typo'd branch like
  # `feat/99999-foo` would otherwise ship a misleading `Closes #99999` line.
  # One read returns the body beside the state, for the Summary's Problem and intent fallback.
  ISSUE_JSON=$(gh issue view "$ISSUE_NUM" -R "$REPO" --json state,body 2>/dev/null || true)
  ISSUE_STATE=$(printf '%s' "$ISSUE_JSON" | jq -r '.state // empty' || true)
  ISSUE_BODY=$(printf '%s' "$ISSUE_JSON" | jq -r '.body // empty' || true)
  if [[ "$ISSUE_STATE" == "OPEN" ]]; then
    CLOSES_LINE="Closes #${ISSUE_NUM}"
  else
    echo "⚠ Branch suggests Closes #${ISSUE_NUM}, but that issue is missing or not open in this repo. Falling back to interactive prompt." >&2
    ISSUE_NUM=""   # fall through to orphan-PR 2-option prompt below
    ISSUE_BODY=""  # no Problem and intent fallback from an item the PR does not close
  fi
fi
# If still empty, the orphan-PR prompt populates CLOSES_LINE below.
```

## Issue state over REST

`gh issue view --json` routes through GitHub's GraphQL API, which this plugin treats as
unavailable in a cloud session behind the GitHub proxy
([Sandboxed sessions](../README.md#sandboxed-sessions-graphql-is-unavailable)). The
`2>/dev/null || true` in the block above swallows that refusal.

- **Pointer**: when you need what the proxy refuses and the REST fallback it names, fetch
  [Configure cloud environments: GitHub proxy](https://code.claude.com/docs/en/cloud-environments#github-proxy)
  live.

Substitute the REST issues endpoint, which reports `state` in lower case and `body` as a string or
null. Pointer:
[Get an issue](https://docs.github.com/en/rest/issues/issues#get-an-issue), whose schema is
[Create an issue](https://docs.github.com/en/rest/issues/issues#create-an-issue)'s. As-of:
2026-10-26. Recheck trigger: either field's type changes there.

A REST read of a moved issue answers from its new repository, so the read counts only when
`repository_url` is the address of `$REPO` itself.

```bash
REPO_URL=$(gh api "repos/$REPO" --jq .url 2>/dev/null || true)
ISSUE_JSON=$(gh api "repos/$REPO/issues/${ISSUE_NUM}" 2>/dev/null | jq --arg repo "$REPO_URL" 'select(.repository_url == $repo)' || true)
ISSUE_STATE=$(printf '%s' "$ISSUE_JSON" | jq -r '.state // empty' || true)
ISSUE_BODY=$(printf '%s' "$ISSUE_JSON" | jq -r '.body // empty' || true)
if [[ "$ISSUE_STATE" == "open" ]]; then   # REST returns `open`/`closed`, not `OPEN`/`CLOSED`
```

## Refs issue read

When the orphan-PR prompt yields `Refs: #<N>`, one read returns what the `## Remaining` section
lists: the issue body and its open sub-issues. A missing or closed issue leaves the three results empty, and
the section falls back to its one-line form. A `Refs: #<N>` the request already names gets the same
read. `REFS_NUM` is the number alone. The read names the pull request's own repository
([Resolve the target repository](#resolve-the-target-repository)), the base one on a triangular flow;
for `Refs: <owner>/<repo>#<N>`, set `REFS_REPO` to that repository first, else leave it empty. All open
sub-issues of an item in another repository are the one `work tracked in another repository` bullet.
`REFS_OPEN_SUBS` holds the open sub-issues in the item's own repository; `REFS_SUBS_ELSEWHERE` counts the open ones
in other repositories, which the section reports as `work tracked in another repository`, since a
bare `#<number>` here would name a different item. For the closing check, a count above 0 is an
undelivered item.

```bash
# Keep a $REPO already resolved. Triangular flow: REPO=<base-owner>/<repo>. <checkout> is $WT under §2.7.
[[ -n "${REPO:-}" ]] || REPO=$(bash "<skill-dir>/scripts/target-repo.sh" --dir "<checkout>") || exit 1
REFS_JSON="" REFS_BODY="" REFS_OPEN_SUBS="" REFS_SUBS_ELSEWHERE=""
[[ "$REFS_NUM" =~ ^[0-9]+$ ]] && REFS_JSON=$(gh issue view "$REFS_NUM" -R "${REFS_REPO:-$REPO}" --json state,body,url,subIssues 2>/dev/null || true)
if [[ "$(printf '%s' "$REFS_JSON" | jq -r '.state // empty')" == "OPEN" ]]; then
  REFS_BODY=$(printf '%s' "$REFS_JSON" | jq -r '.body // empty')
  # $here is the PR repository's issue prefix, not the parent's: a bare #<number> in the PR body names an item there.
  REFS_OPEN_SUBS=$(printf '%s' "$REFS_JSON" | jq -r --arg repo "$REPO" '((.url | sub("/[^/]+/[^/]+/issues/[0-9]+$"; "")) + "/" + $repo + "/issues/" | ascii_downcase) as $here | .subIssues.nodes[]? | select(.state == "OPEN" and (.url | ascii_downcase | startswith($here))) | "#\(.number) \(.title)"')
  REFS_SUBS_ELSEWHERE=$(printf '%s' "$REFS_JSON" | jq -r --arg repo "$REPO" '((.url | sub("/[^/]+/[^/]+/issues/[0-9]+$"; "")) + "/" + $repo + "/issues/" | ascii_downcase) as $here | [.subIssues.nodes[]? | select(.state == "OPEN" and (.url | ascii_downcase | startswith($here) | not))] | length')
fi
```

Under the GraphQL restriction in [Issue state over REST](#issue-state-over-rest), read the body
from `gh api "repos/${REFS_REPO:-$REPO}/issues/${REFS_NUM}"` (state `open`), kept only when its
`repository_url` is that repository's `.url`, read as `REPO_URL` is above. For an issue that was kept,
read the sub-issues from the same path plus `/sub_issues`, split on whether each
`repository_url` is `$REPO`'s address (`REPO_URL` above), not the referenced item's: when `REFS_REPO`
names another repository, every open sub-issue in it counts toward `REFS_SUBS_ELSEWHERE`. Pointer:
[List sub-issues](https://docs.github.com/en/rest/issues/sub-issues#list-sub-issues).

## Placeholder anchoring

`gh api` has no `--repo` flag. `{owner}` and `{repo}` expand from `GH_REPO`, else from the
repository gh resolves for the **current directory**, which in a fork checkout can be upstream
([target repository](../README.md#target-repository)). Once `target-repo.sh` has resolved the
checkout's repository, the calls below name `$REPO` and the exported `GH_REPO` expands the
placeholders. Before that, out of tree, write the repository into the path
(`gh api "repos/<owner>/<repo>/…"`) in place of the placeholders; when only the worktree is known,
resolve the repository from it first with `target-repo.sh --dir "$WT"` (below).

## Body overrides the template

A body passed with `gh pr create --body-file` (or `--body`) fully overrides
`.github/PULL_REQUEST_TEMPLATE.md` (cli/cli #10751). Create passes no `--attach` (gh 2.99.0 and
later): captures go to the PR through the pull-request skill's `evidence` action.

## Resolve the target repository

```bash
REPO=$(bash "<skill-dir>/scripts/target-repo.sh" --dir "<checkout>" --write) || exit 1
export GH_REPO="$REPO"
```

A non-zero exit opens no PR: report the script's stderr, which names the failed repository read,
or the `gh repo set-default` fix when the remotes name more than one repository, none a pushable
fork of another, and no default is recorded ([target repository](../README.md#target-repository)).
From here on every read and write targets `$REPO`: the writes name it, and the exported `GH_REPO`
carries it to every other `gh` call. On a triangular flow the base repository takes `$REPO`'s
place in both.

## Open the draft PR

```bash
# Identity: plain `gh` (the human PR author) by default.
# No reviewers are auto-requested by default — `gh pr create` runs without
# `--reviewer`.
# Always a draft: a `ready` open state is reached by Phase 2.5's flip.
PR_URL=$(gh pr create -R "$REPO" --draft --head "$BRANCH" --title "<type>: <description>" --body-file "$BODY_FILE")

# Extract PR number from URL (gh pr create outputs the URL on success).
# This number is the source of truth for the rest of this phase — pass it
# explicitly to every subsequent gh call.
PR_NUMBER=$(basename "$PR_URL")
```

A held create (§2.7's `--hold`) adds `--label do-not-merge` to the `gh pr create` call, so the PR
opens with the hold. `gh pr create --help` says only `-l, --label name  Add labels by name`, not
what happens when the repository has no such label. When the labeled call fails and its error
names the label, read the branch's PR: `PR_URL=$(gh pr view "$BRANCH" -R "$REPO" --json url -q .url)`,
or on a triangular flow `PR_URL=$(gh pr view "<fork-owner>:$BRANCH" -R "$BASE_REPO" --json url -q .url)`.
If there is none, run the same `gh pr create` without `--label do-not-merge` and take `PR_URL`
from its output. Set `PR_NUMBER=$(basename "$PR_URL")`, then run
[Label a held PR over REST](#label-a-held-pr-over-rest) on the PR.

## Label a held PR over REST

The REST create below takes no labels, and a `gh pr create` that could not set the label
(above) opened the PR without it, so either follows it with:

```bash
gh api --method POST "repos/$REPO/issues/$PR_NUMBER/labels" -f 'labels[]=do-not-merge'
```

On a triangular flow `$BASE_REPO` takes `$REPO`'s place. When this call fails, the PR is open
without its hold: report the failure with GitHub's error text, leave the PR a draft, and do not
run Phase 2.5's flip.

## Open the PR over REST

`gh pr create` sends a `RepositoryInfo` GraphQL query as its repo-info preamble, before touching
the pull-request API, so under the GraphQL restriction it returns `HTTP 403` having created
nothing. `POST /repos/{owner}/{repo}/pulls` is REST and works. It requires `head` and `base`, and
`title` unless an existing `issue` is being converted; `body`, `draft`, and
`maintainer_can_modify` are optional. Five differences from `gh pr create` matter:

- **`base` is required.** `gh pr create` defaults it to the repository's default branch; REST does not. Resolve it over REST too, since §2.2's `gh repo view --json defaultBranchRef` reads the same GraphQL surface and 403s with the rest.
- **`head` is bare `<branch>` only for a same-repo PR.** From a fork (the triangular flow §2.7's remote resolver allows), it must be namespaced `<fork-owner>:<branch>`, and when both repositories belong to the same organization, REST additionally requires `head_repo=<fork-repo-name>`.
- **Send the body from its file with `-F body=@"$BODY_FILE"`.** `-F`/`--field` reads a value that starts with `@` from the named file. `-f`/`--raw-field` would send the path itself as the body.
- **The response carries the PR identity.** Read `.number` and `.html_url` from it rather than parsing the number back out of the URL.
- **`draft` is a boolean, so it goes with `-F`.** `-f draft=true` sends the string `"true"`, which the API rejects; `-F` is the flag that type-converts it. The other literal fields (`title`, `head`, `base`) stay on `-f`, so a title that reads `true` or a number is still sent as a string.

```bash
BASE=$(gh api "repos/$REPO" --jq '.default_branch')
PR_JSON=$(gh api --method POST "repos/$REPO/pulls" \
  -f title="<type>: <description>" \
  -f head="$BRANCH" \
  -f base="$BASE" \
  -F body=@"$BODY_FILE" \
  -F draft=true)
PR_URL=$(printf '%s' "$PR_JSON" | jq -r '.html_url')
PR_NUMBER=$(printf '%s' "$PR_JSON" | jq -r '.number')
```

A held create then runs [Label a held PR over REST](#label-a-held-pr-over-rest).

`--method POST` and `-X POST` are the same flag. Section numbers (§2.2, §2.7) are the create
phase's.

The REST form has no hook backstop: `pr-body-linkage-gate.sh` matches `gh pr create` /
`gh pr edit` and names `gh api …/pulls` among the invocations it deliberately does not see.

## PR identity

```bash
gh pr view "$PR_NUMBER" -R "$REPO" --json number,url
```

In a sandboxed session, take identity from the create response, or re-read it with
`gh api "repos/$REPO/pulls/<n>" --jq '{number, html_url}'`.

## Open the PR from an out-of-tree orchestrator

Resolve the repository for the worker's checkout, not the orchestrator's:
`REPO=$(bash "<skill-dir>/scripts/target-repo.sh" --dir "$WT" --write) || exit 1`, then
`export GH_REPO="$REPO"`. `gh pr create` must pass `--head "$BRANCH"` explicitly, since the
invoker is not on the branch, and a held create adds `--label do-not-merge`:

```bash
PR_URL=$(gh pr create -R "$REPO" --draft --head "$BRANCH" --title "<type>: <description>" --body-file "$BODY_FILE")
```

In a sandboxed session that 403s, the REST form, which names `$REPO` and so needs no `cd`:

```bash
BASE=$(gh api "repos/$REPO" --jq '.default_branch')
PR_JSON=$(gh api --method POST "repos/$REPO/pulls" \
  -f title="<type>: <description>" -f head="$BRANCH" -f base="$BASE" -F body=@"$BODY_FILE" -F draft=true)
```

On a triangular flow, the base repository takes `$REPO`'s place, named explicitly, and `head` is
namespaced:

```bash
BASE_REPO="<base-owner>/<repo>"                # the PR's target, not the push destination
PR_JSON=$(gh api --method POST "repos/$BASE_REPO/pulls" \
  -f title="<type>: <description>" -f head="<fork-owner>:$BRANCH" \
  -f base="$BASE" -F body=@"$BODY_FILE" -F draft=true)
```

On either REST form, a held create reads `PR_NUMBER` from `$PR_JSON` and runs
[Label a held PR over REST](#label-a-held-pr-over-rest).

Naming `$BASE_REPO` in the path needs no `cd` and no `GH_REPO` prefix. On a triangular flow
resolve `$BASE` from it too, as `BASE=$(gh api "repos/$BASE_REPO" --jq '.default_branch')`, never
from the worktree's own resolution: that reads the default branch of whichever repository gh
resolves for the checkout, the fork or, where a fork clone recorded `upstream` as gh's default,
upstream, and neither is guaranteed to be `$BASE_REPO`.
