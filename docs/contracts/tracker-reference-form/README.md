# Tracker reference form: what a code comment may say about an issue

Owner doc for how a tracker reference is written inside a **code comment**. The rule is enforced
in CI by the `check-comment-markers` composite action, which this repository consumes from
`melodic-software/ci-workflows` at `main`, through
[`.github/actions/pr-require-checks/lint-repo/action.yml`](../../../.github/actions/pr-require-checks/lint-repo/action.yml). ci-workflows' main is the version of
the policy in force; this doc describes its shape, and the action remains the source of truth.

Run `bash scripts/check-comment-hygiene.sh origin/main <files>` before pushing. It applies the same
patterns as the action and needs network to fetch them.

## The shape

Use the **bare parenthesized form**, `(#1491)`, to attach an issue number to a comment. It is
not a tracker reference by the policy's definition and is used throughout this repository.

These forms are rejected in a scanned file's comments:

| Rejected | Example |
| --- | --- |
| `owner/repo#N` | `melodic-software/ci-workflows#12` |
| `PR #N` | `PR #3011` |
| `GH-N` | `GH-45` |
| A closing keyword plus a number | `fixes #12`, `resolves #42`, `closed #7` |
| `issue` / `issues` / `tracked` plus a number, `#` optional | `issue 88`, `tracked #3` |
| The internal marker | `cc-issue` |

The intent behind the list: outstanding work belongs in the tracker, where it stays current, rather
than in a comment that no process revisits.

## Where it applies

Only to an allowlist of code extensions: the `extensions` input of the action's
[`action.yml`](https://github.com/melodic-software/ci-workflows/blob/main/.github/actions/check-comment-markers/action.yml).

**Markdown and YAML are not scanned**, so a rejected form there passes. A skill's `SKILL.md` is
likewise outside the allowlist.

A few files that must carry the banned markers as test corpus, such as `code-tidying`'s
`remove-comments` `detect.test.sh` and `residue-snippet.py`, are excluded by path. The list is the
`exclude:` input in the `lint-repo` action linked above.

## What this convention is not

- Not a commit-message or PR-title rule. Those are [`commit-convention`](../commit-convention/README.md);
  a PR body may reference issues freely, and the advisory body contract expects a closing keyword, a
  `Refs: #<issue>` line, or a `No related issue:` line there.
- Not a ban on issue numbers in comments. The bare `(#N)` form exists precisely so a comment can cite
  its origin.

## Conformance

Comments added to scanned files use the bare form. Run the check above before pushing.
