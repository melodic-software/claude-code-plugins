# Phase 2: Create (open PR, report, and --pushed)

Companion spoke to [create.md](create.md) (§2.1–2.4.0) and [create-body-and-gate.md](create-body-and-gate.md) (§2.4.1–2.4.2).

## Contents

- [2.4 Opening the pull request](#24-opening-the-pull-request)
  - [2.4.3 Create PR](#243-create-pr)
- [2.5 Record expected CI workflows](#25-record-expected-ci-workflows)
- [2.6 Report and arm event delivery](#26-report-and-arm-event-delivery)
- [2.7 `create --pushed`: PR-only entry for an orchestrated flow](#27-create---pushed-pr-only-entry-for-an-orchestrated-flow)

## 2.4 Opening the pull request

### 2.4.3 Create PR

**PR states.** Each state has one meaning:

- **PR-less:** commits pushed to the feature branch, with no PR. Pushing is how work is saved;
  a PR is never opened only to save it.
- **Draft:** a PR a person asked to see early, or a multi-session container (a PR later sessions
  will keep adding to before it is complete); both carry a `Draft:` body line that holds them
  against unattended flips. A PR also stays a draft while it waits for `ready`: under the `draft`
  open state, or when one of `ready`'s holds or gates stops the flip.
- **Ready:** complete and through the local gates, which `/source-control:pull-request ready`
  runs before it flips the PR ([ready-for-review.md](ready-for-review.md)). Ready is what starts
  the test lanes, the AI reviews and code-owner review requests.

**Resolve the open state first.** `pr_open_state` decides whether the PR stays a draft. Its
levels are in [../../../reference/config-resolution.md](../../../reference/config-resolution.md),
"YAML keys"; read it yourself, since no script resolves it:

0. **Request.** When the invocation asks for a draft (the user or the calling prompt asks for a
   draft or to show the work early, says the PR is a multi-session container, or passes
   `--draft '<reason>'`), the state is `draft` and the level is `request`, whatever the levels
   below say. Record it in the body as its own last line before the attribution: `Draft:
   requested early look`, `Draft: multi-session container`, or `Draft: <reason>` for the flag.
   That line tells unattended flippers the draft is a person's choice; only a person removes it
   or flips the PR.
1. **Repository level.** When §2.4.1's `<plugin-root>/lib/config-root.sh classify` printed `repo`, read
   `config/source-control.yaml` (or `docs/conventions/source-control.yaml`) at the PR's base branch in the base repository, never
   from the working tree or the branch being opened, the same way the review-bot rubric is read
   ([config-resolution.md](../../../reference/config-resolution.md#review-bot-triage-rubric-docsconventionssource-controlmd);
   [GitHub](../../../reference/providers/github/pull-request/create.md#read-the-open-state-at-the-base-branch)).
   The head branch is the change under review, so a value it sets would let the change choose its
   own state. A 404 means the
   level is unset. If the file has a top-level `pr_open_state:` key, its value (quotes and a
   trailing `# comment` removed) wins. Report the level as `repository
   (config/source-control.yaml at <base-branch>)`.
2. **Per-user level.** Otherwise take the substituted value from SKILL.md's "PR open state" line.
   A substituted `draft` reports the level as `userConfig`; any other value except `ready` is an
   invalid value at `userConfig`.
3. **Default.** Otherwise, meaning a substituted `ready` or the unsubstituted token, the state is
   `ready` and the level is `default`. A consumer opts into `draft` at the per-user or repository
   level.

A value other than `draft` or `ready` at the level that supplied it is not used: say which level
held which value, take the state as `draft`, and report the level as `invalid value at <level>
(fell back to draft)`.

**An unattended run follows the resolved state.** A loop lane, a CI lane, a `dontAsk` session, a
worker or orchestrator dispatched by another skill, and every `--pushed` run resolve the state the
same way an attended run does. A resolved `ready` runs Phase 2.5 as `ready --unattended`, whose
holds still apply: a `Draft:` body line, a superseded item or a failed gate leaves the PR a draft
and §2.6 reports why.

**Every state opens as a draft; `ready` is reached by the flip.** The commands below always open
a draft. When the state resolves to `ready`, run Phase 2.5 ([ready-for-review.md](ready-for-review.md))
on this PR to completion right after §2.5, so the PR reaches ready only through `ready`'s gates.
When one of them stops, the PR stays a draft and §2.6 reports why. Inside `full`, skip this:
`full` runs Phase 2.5 itself after its create checkpoint.

Append `${ATTRIBUTION}` (resolved in §2.4.1) to `$BODY_FILE` only now, after both §2.4.2 gates
passed against the attribution-free body, never earlier (§2.4.1's note says why):

```bash
# Spliced by parameter expansion as a printf argument, never a format string or a
# heredoc, so a `$`-bearing configured ATTRIBUTION value is never re-evaluated.
[[ -n "$ATTRIBUTION" ]] && printf '\n\n%s\n' "$ATTRIBUTION" >>"$BODY_FILE"

# Read the branch from the checkout §2.4.1 pushed (the same literal absolute
# path), never the cwd, which can reset to the main checkout.
BRANCH=$(git -C "<checkout>" branch --show-current)
if [[ -z "$BRANCH" ]]; then
  echo "create: '<checkout>' is not on a named branch (detached HEAD?); not creating a PR" >&2
  exit 1
fi
# push-branch.sh's own check, pushing nothing: refuses main, master, the push
# remote's default branch as the remote reports it, and an unreadable default.
bash "<skill-dir>/scripts/push-branch.sh" --check --dir "<checkout>" "$BRANCH" || exit 1
```

**Preview the body.** Resolve `pr_body_preview` (SKILL.md's "PR body preview" bullet; levels in
[config-resolution.md](../../../reference/config-resolution.md#yaml-keys-docsconventionssource-controlyaml)).
With `preview` in an attended run, print `$BODY_FILE`'s full text as it will post and wait for the
person's yes; a no posts nothing, and on an edit request change the file, rerun the §2.4.2 gates and print it again. With
`post`, or in any unattended run (the list under "An unattended run follows the resolved state"),
post without waiting. The same rule holds whenever this skill later edits a PR body.

Then resolve the repository the PR opens on, once, from `<checkout>` with
`scripts/target-repo.sh`, and report the `target repository:` line it prints
([GitHub](../../../reference/providers/github/pull-request/create.md#resolve-the-target-repository)).
In a fork checkout it resolves to the fork, when the caller can push to it. A non-zero exit opens
no PR: report its stderr, which names the failed repository read, or the fix when the remotes name
more than one repository, none a pushable fork of another, and none is recorded as the default. On a triangular flow (§2.7) the base
repository, named explicitly, stands in for the script's result. Open the PR as a draft on that repository from
head `$BRANCH`, with the title and the body file, and capture `PR_URL` and `PR_NUMBER`
([GitHub](../../../reference/providers/github/pull-request/create.md#open-the-draft-pr)). That
repository and number are the source of truth for the rest of this phase: every later forge read
and write targets that repository, and names the number.

- **Identity:** the human PR author by default. If the consuming project routes automation writes
  through a bot identity wrapper, use it for comments and reactions; the human account normally
  authors the PR itself.
- **No reviewers are auto-requested by default.** Reviews come from the AI reviewers the repo wires
  up and any humans who opt in.
- **Title shape:** whatever the resolved subject/title convention requires (Conventional Commits
  default shown; a custom resolved `pr_title_pattern` or the project's own convention overrides
  it).
- **Open state:** always a draft at creation (`ready` flips it when the state resolves to `ready`). A draft owes no review: review lanes that filter
  drafts skip it, so opening ready for review would claim a review that has not happened.
  `/source-control:pull-request ready` performs the flip ([ready-for-review.md](ready-for-review.md)).
- **Held create:** §2.7's `--hold` opens the PR with the `do-not-merge` label.

**Sandboxed sessions: open the PR over REST.** The CLI's PR create sends a GraphQL query before touching the pull-request API, so under §2.4.0's GraphQL restriction it returns `HTTP 403` having created nothing. The REST pull-request endpoint works, with these differences: the base branch must be passed (resolved over REST as well, since §2.2's repository read 403s alongside the rest), a head from a fork must be namespaced `<fork-owner>:<branch>`, the body is sent from its file, `draft` is sent as a boolean, and the response carries the PR number and URL ([GitHub](../../../reference/providers/github/pull-request/create.md#open-the-pr-over-rest)). Placeholder expansion and the out-of-tree anchoring rule are as stated in §2.4.0, and apply to both of its calls.

**The REST form has no hook backstop.** `pr-body-linkage-gate.sh` matches the CLI's PR create and edit commands and names the REST pulls call among the invocations it deliberately does not see, so this path bypasses it. Inside this skill that costs nothing: §2.4.2's gates already ran against `$BODY_FILE`, which is why they, not the hook, are the authority. A REST PR opened *outside* the skill has no second check; the repository's own check-contract step is then the first to notice a missing closing keyword or an empty required section.

PR identity (number + URL) is queried live from the forge, the authoritative source, whenever a later phase needs it ([GitHub](../../../reference/providers/github/pull-request/create.md#pr-identity)); never persisted to a state file. That read is GraphQL-backed, so a sandboxed session under the restriction above takes identity from the create response, or re-reads it over REST.

**All subsequent phases must use `<pr_number>` explicitly**, never a bare PR view, checks or merge call without the PR number argument.

## 2.5 Record expected CI workflows

Classify changed files → predict expected workflows by reading the repo's own `.github/workflows/` triggers (path filters, `on:` events). Typical shape:

| File patterns | Expected workflow (example) |
|---------------|-------------------|
| Language sources (`*.cs`, `*.py`, `*.ts`, …) | that ecosystem's CI workflow |
| Shell scripts | shell lint workflow |
| Any PR | always-on workflows (AI review, CI gateway) |

Record the expected set for comparison in Phase 3.

## 2.6 Report and arm event delivery

Report the PR URL, `<pr_number>`, the expected CI workflows, and the open state and the level that supplied it (§2.4.3), for example `open state: ready (default)` or `open state: ready (repository (config/source-control.yaml at main))`. Report the body sections and the level that supplied them (§2.4.1's `${REQUIRED_SECTIONS_SOURCE}`), for example `sections: Summary, Fix, Verification, Related (owner default template)`. For a `ready` state, report Phase 2.5's outcome: flipped, or left a draft with the gate that stopped it. For a draft, say that `/source-control:pull-request ready` is what flips it. When §2.4.1 found several plans and carried no acceptance criteria, name the candidates.
Name the plan §2.4.1 picked by comparison, and each plan it dropped because the diff does not implement it.

End Phase 2 there, except in a standalone `create` whose session will keep acting on the PR (waiting on CI, answering review comments): when Phase 2.5 ran, its watch handoff ([watch-handoff.md](watch-handoff.md)) decides who watches; otherwise run Steps 1-3 of [monitor.md](monitor.md)'s Monitor entry checklist for `<pr_number>` next and handle each event it delivers through Phase 3 ([monitor.md](monitor.md)), never with a foreground poll. Step 1 keeps a cloud session on §3.0.0 polling, and a later `monitor` reuses the Monitor watch this session armed ([monitor-auto-watch.md](monitor-auto-watch.md) §3.0.1 step 2). Inside `full`, Phase 3 entry arms delivery instead ([full-lifecycle.md](full-lifecycle.md)).

## 2.7 `create --pushed`: PR-only entry for an orchestrated flow

`create --pushed --worktree <path>` opens the PR when the branch is **already committed and pushed**: a dispatched worker did the edits, commit, and push in its own out-of-tree worktree and returned that worktree's path (`/work-items:work`). The orchestrator is typically **out-of-tree** (on the default branch or elsewhere), so this mode skips the commit/push half of the normal `create` path and does not trust the session cwd.

**Ignore the gathered repository context.** [SKILL.md](../SKILL.md)'s gather step (`git branch --show-current`, `git diff --name-only HEAD`, working-tree status) reports the **session cwd**, the wrong branch and diff for an out-of-tree orchestrator. Do not `git -C`-redirect those calls ad hoc; under `--pushed`, re-resolve everything from the target worktree explicitly:

```bash
WT="<path>"                                   # from --worktree
BRANCH=$(git -C "$WT" branch --show-current)
```

**Preconditions (assert, never redo).** The worker commits, pushes, and brings the branch current with the default branch before returning; verify rather than repeat:

- **Clean tree:** `git -C "$WT" status --porcelain` empty, else stop (the worker returned with uncommitted work).
- **Pushed to the remote at HEAD:** confirm the branch's remote tip equals local HEAD **without relying on `@{u}`**: a worker that pushed with `git push origin <branch>` (no `-u`) has no upstream, so `git log @{u}..` exits 128 on a fully pushed branch. Resolve the remote and compare the refs directly:

  ```bash
  # Resolve the PUSH remote (the destination the worker pushed to) via the shared
  # resolver in --push mode, run FROM the worktree so it reads $BRANCH's config —
  # never a hardcoded `origin`, so a `git clone -o vendor` or a triangular fork
  # flow (fetch upstream, push fork) verifies the ref at the right destination.
  REMOTE=$( cd "$WT" && bash "<skill-dir>/scripts/resolve-remote.sh" --push ) || exit 1
  git -C "$WT" fetch -q "$REMOTE" "$BRANCH"
  [ "$(git -C "$WT" rev-parse HEAD)" = "$(git -C "$WT" rev-parse FETCH_HEAD)" ] \
    || { echo 'worker branch is not fully pushed to the remote' >&2; exit 1; }
  ```

  else stop (the worker returned without pushing HEAD).

**Caller requests.** The orchestrator asks through two optional flags after `--worktree`:

- `--draft '<reason>'` is §2.4.3's request level, the same flag the normal `create` path takes,
  for example `Draft: merge hold unread`.
- `--hold` takes no value: §2.4.3's create adds the `do-not-merge` label, so the PR opens with its
  merge held; the label never holds the ready flip. Where the label cannot be set at create, the
  provider reference labels the PR right after; when that fails, report it, leave the PR a draft
  and skip Phase 2.5 ([GitHub](../../../reference/providers/github/pull-request/create.md#label-a-held-pr-over-rest)).

**Sub-steps relative to the normal `create` path:**

- **§2.1 / §2.3 (branch-name prompts, stage + commit):** skipped. The worker already committed; the preconditions above replace them. §2.3.5's open pull request check still runs, before the PR opens: `--dir "$WT" --branch "$BRANCH" --repo "$REPO"`, `--base` the fetched remote-tracking ref of `$BASE`, and `$REPO` the repository the PR opens on, resolved as the §2.4.3 bullet below says (the base repository on a triangular flow), before the check.
- **§2.2 (bring the branch current):** skipped. The worker brings the branch current before returning; the Phase 3 mergeability read and CI catch residual staleness. The out-of-tree orchestrator cannot update a branch it is not on, so it never owns this step.
- **§2.4.1 (push):** skipped, replaced by the unpushed-commits assertion above, except §2.4.1's base update: when it applies, run [Decide and carry out the update](ready-for-review.md#decide-and-carry-out-the-update) from `$WT` with the signals script's `--branch "$BRANCH" --base "$BASE"` mode, `$BASE` resolved as the §2.4.3 bullet below says, before the read. What differs here: only `none`, `merge` and `hold` can come back, because this run's head is pushed and cannot be rewritten and a branch-only read reports no managed head. A `merge` runs in `$WT` (`git -C "$WT"`, the fetch remote from `resolve-remote.sh` without `--push` run from `$WT`) and is pushed with `push-branch.sh --dir "$WT"`. After `none` or `hold` the run pushes nothing and goes on to open the PR. When the merge conflicts, run `git -C "$WT" merge --abort`, so `$WT` returns to the worker's clean tree, then stop and report the conflict: no push and no PR create, since this unattended run has no PR to leave in draft and cannot resolve the conflict itself.
- **§2.4.0 (`Closes #N`), §2.4.1 (body assembly), §2.4.2 (pre-create gates):** run unchanged, except every `git`/diff read is anchored with `git -C "$WT"` and the branch is `$BRANCH`, never the session branch. In §2.4.0 this means passing `$BRANCH` as `parse-branch-issue.sh`'s explicit first positional and running it with `CLAUDE_PROJECT_DIR="$WT"` (`CLAUDE_PROJECT_DIR="$WT" parse-branch-issue.sh "$BRANCH" ['<branch-issue-pattern>']`), so it reads the worktree's own source-control config layers, not the orchestrator's. The script defaults to `git branch --show-current` **in its own process**, which `git -C` cannot redirect, so leaving it implicit would parse `Closes #N` from the orchestrator's branch and silently drop the linkage.
- **§2.4.3 (create):** the PR create must name the head `$BRANCH` explicitly, since the invoker is not on the branch ([GitHub](../../../reference/providers/github/pull-request/create.md#open-the-pr-from-an-out-of-tree-orchestrator)). §2.4.3's open-state step reads `config/source-control.yaml` (or `docs/conventions/source-control.yaml`) at the PR's base branch, never from `$WT` or the worker's branch. A `--pushed` run is unattended but follows the resolved state: a resolved `ready` runs Phase 2.5 as `ready "$PR_NUMBER" --unattended`, whose holds still apply. It runs with `$WT` as its working directory: every Phase 2.5 command takes the `( cd "$WT" && … )` form this section uses for `resolve-remote.sh`, and every forge call names `$PR_NUMBER`, the PR this run just opened. It stops when the branch in `$WT` resolves a different PR. Its code and security reviews run in fresh-context subagents at their own model binding ([ready-for-review-publish.md](ready-for-review-publish.md) §2.5.3); a caller that needs the base update and the fixes at a stronger tier invokes `create --pushed` from an agent dispatched at that tier.

  §2.4.3's `target-repo.sh` runs with `--dir "$WT"`, so the repository comes from the worker's checkout, not the orchestrator's. In a sandboxed session that 403s, substitute §2.4.3's REST form, which names that repository and needs no anchoring.

  `$BASE` needs its own resolution: §2.2 is skipped in this mode, so nothing set a default branch. Resolve it from the same repository.

  **On a triangular flow, the worktree's repository is not the target.** Where the worker pushed to a fork and the PR targets an upstream base, `target-repo.sh` resolves the worktree to the fork, and gh's own resolution to whichever repository it records, neither of which need be that base, so the create can post to the wrong repository's default branch. Name the base repository (the PR's target, not the push destination) explicitly in `$REPO`'s place and namespace `head` as `<fork-owner>:$BRANCH`, per §2.4.3. Resolve `$BASE` against that base repository too, never through the worktree's own resolution. The provider reference holds each of these commands.

- **§2.5 / §2.6:** record expected workflows, report the PR URL + number, name any plan that §2.4 picked by comparison or set aside, and stop. §2.6's arming step is skipped: the watch is session-scoped ([monitor-auto-watch.md](monitor-auto-watch.md) §3.0.1), so it belongs to the session acting on the events.

This mode is create-only: it never merges, and hands monitoring back to the calling orchestrator, which arms event delivery for the returned PR number through [monitor.md](monitor.md)'s Monitor entry checklist, in the session it monitors from.
