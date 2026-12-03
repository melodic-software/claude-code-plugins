# The Merge-Risk line and dependency reviews: review only dependencies

- **Match.** An entry matches an update when its `repository` is this repository (any case), its
  `ecosystem` is the head branch's ecosystem in `dependabot.yml` spelling
  (`dependabot/npm_and_yarn/...` is `npm`, `dependabot/github_actions/...` is `github-actions`,
  any other segment such as `pip` is itself), its `directory` covers a changed path (any path
  when the config or the files listing does not read whole), and its `dependency` is one of the
  updates. A directory covers a path that sits in it, read as the content rule reads a
  `dependabot.yml` directory (globs included); a `github-actions` entry also covers the workflow
  and action files the content rule gives its directory (`/` covers `.github/workflows/` and the
  action files under `.github/actions/`). A match makes the pull request tier `review` with the
  reason `review-only:<dependency>`, whatever the version change.

- **Unreadable.** No standards checkout or `standards_repository`, a missing policy file, one
  that is not JSON, or one whose `reviewOnly` is not a list of entries with string `repository`, `ecosystem`, `directory`, `dependency` and `control`
  makes every Dependabot pull request tier `review` with the reason
  `dependabot-policy-unreadable`; so does a classifier call that passes no policy at all.

- **Review.** The review activity gets the matched entries. A `merge` verdict on such a pull
  request cites each entry's `control` (this section, for this repository's entries) and states
  what it checked: the release's provenance (who published it and how), maintainer or publisher
  changes since the previous version, new or changed install scripts, and dependencies the
  release adds that its changelog does not explain. Anything it cannot check is `escalate`.

- **Citation check.** The verdict job checks that by script: a `merge` verdict whose `evidence`
  does not hold each matched entry's `control` string verbatim (as a substring of one entry)
  posts no merge marker and escalates `dependency-control-uncited`. This proves only that the
  verdict followed the review-only procedure, not that the model checked anything: the control
  string is public, and a model steered by release text can quote it as easily as one that did
  the work. The deterministic defenses are the routing to review and the registry provenance
  gate below; against steering text the review relies on the model escalating it.

## Registry provenance

A stolen publish token can ship a non-major release from outside the project's CI, which tier
`auto` would merge on a green `ci-status`. Both lanes therefore compare who published each npm or
pip update (`dependabot/npm_and_yarn/...` and `dependabot/pip/...` branches; `github_actions`
updates are covered by the publisher allowlist), with no model, and only for a pull request every
other rule left tier `auto`:

- **Identity.** npm: when the version's packument entry (`GET https://registry.npmjs.org/<name>`,
  a scoped name as `@scope%2Fname`) has `dist.attestations.url`, the SLSA provenance from
  `GET https://registry.npmjs.org/-/npm/v1/attestations/<name>@<version>` names the identity:
  `predicate.buildDefinition.externalParameters.workflow` `repository` and `path` (SLSA v0.2:
  `predicate.invocation.configSource` `uri` without its `@<ref>`, and `entryPoint`), compared
  without `https://github.com/` and in any case. The ref is never part of it, so a release from a
  new tag is the same identity. With no attestation, `_npmUser.trustedPublisher` `id` and
  `oidcConfigId` (any `oidc:` prefix stripped) are the identity. pip: the version's files in
  `GET https://pypi.org/simple/<name>/` (`Accept: application/vnd.pypi.simple.v1+json`); the
  first by name with a `provenance` URL is read with
  `Accept: application/vnd.pypi.integrity.v1+json`, and the first attestation bundle's
  `publisher` `kind`, `repository` (any case) and `workflow` are the identity. A version with
  neither has none.

- **Rule.** The previous identity is the newest stable version (npm `x.y.z`; pip digits and dots
  with an optional `.postN`, not yanked) published before the new one that has an identity. With
  one, a new version with no identity is `provenance-missing:<name>` and one with a different
  identity `provenance-changed:<name>`; either makes the tier `review`. With none, the gate adds
  nothing: a package that never published provenance keeps the cooldown and the other rules.

- **Fail closed.** A registry read that fails, takes over 10 seconds or does not parse, a new
  version the registry does not list, an update with no version, or more than 20 registry reads
  for one pull request is `provenance-unreadable:<name>`, tier `review`.

The review activity then judges the release as it judges any review-tier pull request.

## Classifier gaps
