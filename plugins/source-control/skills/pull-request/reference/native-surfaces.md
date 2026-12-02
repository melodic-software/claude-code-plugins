# Native PR surfaces: verification record

Detail behind the `## Boundary, native Claude Code surfaces` section in [SKILL.md](../SKILL.md).
Each row is a four-part record: the claim, the basis it rests on, the date it was checked, and the
event that makes it worth checking again; a pointer-only row leaves the last two cells empty. "The extraction" below is the `/harness-ops:inventory`
extraction of the installed 2.1.284 binary, 2026-09-29.

## Boundary

Three native surfaces cover parts of this lifecycle and get conflated with it when a PR is opened
or watched.

- **`pr` (bundled skill)**: creates one pull request generically; it gathers branch
  context and applies Claude Code's own title, body, and attribution. The model and
  the person can both invoke it.
- **`/commit-push-pr` (built-in command)**: commits, pushes, and opens a PR in one prompt-driven
  step. The model and the person can both invoke it.
- **`/autofix-pr` (built-in command)**: spawns a cloud session that watches the current branch's
  PR and pushes fixes when CI fails or reviewers comment. Reserved for the
  person to run; the model does not invoke it.
- **This skill (marketplace plugin).** The whole lifecycle: prep with verified findings, a draft
  under this repository's PR title and body contract, the ready flip after updating the branch from its base,
  research-gated local monitoring with per-finding classification and replies, and merge.

**Routing.** Where no draft discipline, body contract, or later lifecycle step applies: when the
bundled `pr` skill resolves in this session, prefer it to open a PR from work already committed;
when `/commit-push-pr` resolves, prefer it only when the whole working tree belongs in the commit,
since it commits, pushes and opens the PR in one step. With unrelated uncommitted changes, `pr`
is the native route, never `/commit-push-pr`. Prefer
this skill whenever the repository declares a PR convention or the work continues into ready,
monitor, or merge.

**Availability is never assumed.** `pr` and `/autofix-pr` register gated, and `/autofix-pr` also
needs forge CLI and cloud-session access; this section states what to do when a surface resolves, never
that it is present. The four-part records live in
[native-surfaces.md](native-surfaces.md).

| Claim | Basis | As of | Recheck when |
|---|---|---|---|
| `pr` is a bundled skill that opens a GitHub pull request through Claude Code's own generic PR workflow. Model-invocable, user-invocable, gated | The extraction | 2026-09-29 | A release renames or removes it, or changes its invocability or gate |
| `pr` has no row in [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) | That section |  |  |
| `commit-push-pr` is a built-in prompt command that commits, pushes, and opens a PR in one step. Model-invocable, user-invocable, not gated | The extraction | 2026-09-29 | A release renames or removes it, or changes its invocability or gate |
| `/commit-push-pr` has no row in [commands: all commands](https://code.claude.com/docs/en/commands#all-commands); the Claude Code changelog records which git and gh commands it auto-approves | That section, read 2026-10-11; the changelog releases that name it, [2.1.229](https://code.claude.com/docs/en/changelog#2-1-229) and [2.1.206](https://code.claude.com/docs/en/changelog#2-1-206) | 2026-10-11 | The section gains a row, or a release after 2.1.229 names `/commit-push-pr` |
| `autofix-pr` is a built-in command that watches the current PR and fixes what fails. User-invocable only (not model-invocable), hidden, gated | The extraction | 2026-09-29 | A release changes its invocability, visibility, or gate |
| `/autofix-pr`: what it hands to a cloud session, its default scope, prompt argument, and requirements are on its row | The `/autofix-pr` row of [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) |  |  |
| Auto-fix's repository and plan preconditions, and how long a cloud session runs once the local machine closes | [Auto-fix pull requests](https://code.claude.com/docs/en/claude-code-on-the-web#auto-fix-pull-requests) and the plan-eligibility note on [that page](https://code.claude.com/docs/en/claude-code-on-the-web), which has no anchor of its own (it sits above the page's first section heading; checked 2026-10-11) |  |  |
| What Auto-fix does when a merge conflict appears, and whose GitHub account its thread replies post under; read it before comparing coverage with this skill's monitor or offering Auto-fix on a repository with comment-driven automation | [How Claude responds to PR activity](https://code.claude.com/docs/en/claude-code-on-the-web#how-claude-responds-to-pr-activity) |  |  |
| Which rate limits a cloud session draws on | [Limitations](https://code.claude.com/docs/en/claude-code-on-the-web#limitations), the rate-limit bullet |  |  |
| `/background`: what it does with the current session, and its alias, are on its row | The `/background` row of [commands: all commands](https://code.claude.com/docs/en/commands#all-commands) |  |  |
| Bundled skills have a global off switch and a per-skill hide setting; the commit skill's native record cites this row | [skills: bundled skills](https://code.claude.com/docs/en/skills#bundled-skills) and [override skill visibility from settings](https://code.claude.com/docs/en/skills#override-skill-visibility-from-settings) |  |  |

## Why the verdict is complementary

`pr` and `/commit-push-pr` stop at an open PR and apply Claude Code's generic format. This skill
applies the repository's own title pattern, body contract, and open-state rule, then carries the
PR through ready, monitoring, and merge. `/autofix-pr` also monitors, but in a cloud session that
fixes everything by default and outlives the local session; this skill's monitor loop runs
locally, gates every CI fix on research, and classifies each review finding with a reply before
fixing. The model offers `/autofix-pr` to the person because only the person runs it.
