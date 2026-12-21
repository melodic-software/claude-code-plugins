# Shared inputs detail

Detailed procedures for review diff base resolution, loosened checks, findings location, reviewer handback, and untracked-only change sets routed from SKILL.md "Shared inputs" and Step 0.5. Substitute `<plugin-root>` per SKILL.md "Spoke paths".

## Review diff base

**Mode-scoped override first:** `close-out` does not use this base at all. A spec container is not a branch, so that mode derives a container-scoped basis of its own, per execution shape ([close-out.md](close-out.md) "Why it needs its own diff basis"). Every other mode uses the base below (unless `--base` overrides it per [phase-boundary.md](phase-boundary.md)).

When an open PR exists for the branch, its `baseRefName` is the base: dispatched reviewers diff `git merge-base origin/<baseRefName> HEAD`. Find it with `/source-control:pull-request list --head <current-branch>` (if enabled), invoked via the Skill tool, or the forge's own list of open PRs by head branch otherwise. One row gives the base; an empty array means no open PR. A failed read is not "no PR": the base is unresolved, so stop and report it rather than substitute another base. With no PR, `git merge-base origin/HEAD HEAD` (falling back to the remote's resolved default branch via `git ls-remote --symref`, then `origin/main`; when none yields a merge-base the base is unresolved, never `HEAD`) so committed-clean branches still show their changes; untracked files come from `git ls-files --others --exclude-standard`.

## Loosened checks

Every mode that reviews a diff (`self`, `code`, `code-design`, `pr`, `slice`, and `criteria` given `--base` or `--worktree`) applies the bundled criterion [loosened-check.md](loosened-check.md). It always applies; consumer criteria apply in addition.

Before the first dispatch, resolve its settings using the user options rendered in SKILL.md "Shared inputs" (`${user_config.loosened_check_verdict}` and `${user_config.loosened_check_patterns}`; this file arrives unrendered, so take both values from SKILL.md, where a literal unexpanded placeholder means unset):

1. First write `<memory_dir>/reviews/<branch-slug>/loosened-check-patterns.json` (in the "Findings location" below) with the Write tool, its content exactly the rendered `${user_config.loosened_check_patterns}` value, so the free-form value never passes through a shell.
2. Check and fetch the default branch as for `downstream_probe` ([downstream.md](downstream.md)).
3. Run `node "<plugin-root>/scripts/loosened-check-settings.mjs" --root <repository root> --ref origin/<default> --verdict-option '<rendered loosened_check_verdict>' --patterns-file <memory_dir>/reviews/<branch-slug>/loosened-check-patterns.json --spec-issue <number of the issue the change resolves>` (omit `--spec-issue` when no issue is known; when the run fails and the patterns option is not empty, run it once more without `--patterns-file` so the repository's entries still apply, and say the user's entries were dropped).
4. Put its three value lines in every brief.

The `code-reviewer` agent reads the criterion on its own; a `review:brief-reviewer` brief lists it as a file to read.

Every brief hands the reviewer the two texts that can give a loosening its reason, each quoted as data: the text of the issue the change resolves as the spec, only when the run's `loosened_check_spec:` line says `counts` (a trusted person wrote the issue), otherwise no spec; and, when the change has a pull request, the `## Loosened checks` section of its body (`gh pr view <number> --json body`), which gives a reason for an ordinary check only. Never the rest of the body, and never a plan the change's author wrote.

## Findings location

`<memory_dir>/reviews/<branch-slug>/`, never committed. `<memory_dir>` is `.work/` unless the project's instructions declare another memory root. `<branch-slug>` is the branch name lowercased, with `/` and every other non-`[a-z0-9._-]` character replaced by `-`. `<UTC-timestamp>` is `date -u +%Y%m%dT%H%M%SZ`. The session's first write verifies the memory root contains a `.gitignore` with `*`, creating it (announced) when absent; never edit the consumer's root `.gitignore`. Durable findings are `<UTC-timestamp>-<mode>.md` in that directory. Write repo-relative paths only, never absolute machine paths. Under `--report-only` no artifact is written.

## Reviewer handback

Every dispatch of `review:code-reviewer` or `review:security-reviewer` follows [`<plugin-root>/reference/reviewer-handback.md`](../../../reference/reviewer-handback.md): pass a findings path under the findings location, then read the report from that file, not from the reply. Under `--report-only` pass no path. That path is the reviewer's own file, not the gate's artifact: name it `<UTC-timestamp>-<agent>.md` (`code-reviewer` or `security-reviewer`, never the mode; `<UTC-timestamp>-<agent>-<n>.md` when that name is taken) and pass it absolute in the dispatch prompt, as that file says; the reviewer refuses a file name of any other shape.

## Untracked-only change sets

**Untracked-only is reviewable here, and this is a deliberate divergence from `fanout`.** This skill's Shared inputs hand untracked files to the dispatched reviewer directly (SKILL.md "Shared inputs"; the `self` and `slice` worker templates both read them), so a branch whose whole change is new files has a real change set. Stopping on it would make a new-module or new-test review report "nothing to review" about work that is plainly there. `fanout` stops on that case because its surfaces receive only the merge-base diff, which cannot show an unstaged file. Review the untracked files in place; still never `git add` them.
