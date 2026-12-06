# source-control configuration

Commit-subject / PR-title convention for the source-control plugin, resolved by
`/source-control:commit` and `/source-control:pull-request` before they infer from the repo's own
CLAUDE.md/rules/commit-msg hook or fall back to the bundled Conventional Commits default.
Re-run `/source-control:setup` to change these values.

## subject_pattern

Conventional Commits

## type_list

build, chore, ci, docs, feat, fix, perf, refactor, revert, style, test

## pr_title_pattern

Same as `subject_pattern`.

## trailer_policy

Co-Authored-By: Claude <model> (<context>) <noreply@anthropic.com>

## convention_source

docs/conventions/source-control/commit-convention.yml

## notes

Decoy line outside the `## convention_source` section (must not be flagged or removed):

docs/conventions/source-control/commit-convention.yml
