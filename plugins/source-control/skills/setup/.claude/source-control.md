# source-control configuration

Retired format: source-control no longer reads `.claude/source-control.md`. The commit-subject /
PR-title convention lives in `docs/conventions/source-control.yaml`. `/source-control:setup check`
warns while a tracked copy of this file exists, and `/source-control:setup apply` copies each key
into the YAML and removes its section.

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
