# Names, open items, and versioning

Lane and activity names are verb-first and literal; review-engine activity names (`claude`,
`codex`) are the one exception. The allowed workflow stages, function words and engines are owned
by the `github-actions-conventions` component in `melodic-software/standards`
(`components/github-actions-conventions/vocabulary.json`); this doc and its schema never copy that
list. The config reader reads it from the run's standards checkout, and rejects the config
without one. Pipeline stage keys (the
[Stages](../stages/overview-order.md) table) belong to this convention.

## Not settled yet

- Deferred: the `extends:` grammar for layering a repository file on org defaults. The reader
  rejects any value until a second repository adopts.
- The post-merge failure remedy, revert or fail forward, is the per-repository `red-main.remedy`
  key ([Red main](red-main-detection.md)), not a choice by change type.
- Holds converge on one label. On 2026-11-01 `ci-status` enforced holds in seven places
  ([Review-lane holds](../holds/review-lane-holds-labels-and-triggers.md)), and in a sample that day holds, not code, made 17 of 24
  red pull request runs and 10 of 12 red merge groups red
  ([#12284 audit](https://github.com/melodic-software/claude-code-plugins/issues/12284#issuecomment-6582114885)).
  The direction: a hold our own actors place is `do-not-merge`, read once per run; only the
  review lanes' critical-security and cost holds and the trust-path holds stay person-only. The
  slices are tracked as #12445 (pr-merge wakes per pull request), #12446 (fold own-actor holds),
  #12447 (review requirement off ci-status's first pass), #12448 (per-completion run fan-out),
  #12449 (queue-time hold read once), #12456 (parent close-out) and #12438 (duplicate ruleset
  `pull_request` rule).

## Versioning

The schema's `version` is the contract major. [`CHANGELOG.md`](../CHANGELOG.md) records each change.
A pull request that changes this directory does not edit `CHANGELOG.md`: it adds a changelog
fragment, `scripts/new-changelog-fragment.sh pr-pipeline <major|minor|patch|none>`, and the release
pull request writes the fragments into one `CHANGELOG.md` entry
([ADR 0048](../../../adr/0048-release-plugins-from-changelog-fragments-through-a-bot-maintained-release-pr.md)).
A `major` fragment's pull request also raises the schema's `version`.
