# Adoption: verification

In the pr-merge lane, for an adopted PR a person or a `spec-from-body-apps` App opened, the
denied paths and the manifest review score only the PR's changed paths that a commit not its
author's own touched (a lane's fix among them): that author's own lines need no person. Any other
App's PR (claude[bot], cursor[bot], cursoragent, melodic-ai[bot]) gets that exemption only for its
own lines under `plugins/*/scripts/` (owner decision Q14 (c)); its other paths score whole, like
the lanes App's, while it stays adoptable for fix-and-merge. The HIGH path floor always scores,
whoever wrote it. Paths match
case-insensitively. The lanes App and
Dependabot are never adopted. A commit is the author's own
only when GitHub verified its signature and its author account is the PR's author, and, for a
person, its committer account too; the author account alone comes from the git author email,
which anyone can set. An App's commits go through the API and GitHub's web-flow commits them, so
an App's own commit needs the signature, its author account, and a committer that is the App or
web-flow, the weaker case. A merge
commit not the author's own scores its files that the PR also changed, so a conflict a lane
resolves inside a PR-changed file holds while main's other incoming files score nothing. The lanes
App's own PRs are never adopted and stay scored whole. A commit list or commit that cannot be read
whole scores every path. The trusted list is read at the default branch head. The capability
check, the security-review lane's findings and every other gate still apply. Dependabot keeps its own paths, `review-dependency` for a red PR and
its own tier in pr-merge ([Dependabot pull requests](../merge/dependabot-tiers.md)), and is never
dispatched `fix-ci`.

An adopted PR whose lanes failed (`ci-lanes`) is dispatched `fix-ci` like a lanes App PR, under the same
`limits.fix-ci-per-run`, `limits.fix-ci-restarts` and `loop.fix-ci-rounds`. The run still needs
the author on the trusted-actor list, as every pr-unblock run does. A pushed fix commit updates the
PR and its head, so the next fix waits another `idle-hours`: a person's PR gets at most one fix
round per idle window. A lanes App PR waits for no idle window. With an `adoption` section the
human-gated label holds a lanes App PR from `fix-ci` too, including the label `enable-auto-merge`
adds for a cause a person must clear, since its pr-merge escalation comment is not a pr-unblock lane escalation;
without one the tracker file and the trusted-actor list are not read, nothing is adopted, and only
`do-not-merge` and `needs-human` hold.

A person's adopted PR also gets `address-feedback` rounds, under the same idle rule, whose replies
post as the lanes App ([Owner pull requests](../lanes/owner-pull-requests-eligibility.md)).

| Key | Default | Meaning |
|---|---|---|
| `idle-hours` | none | Hours both a person's PR (its activity, as the list above reads it) and its head commit must be unchanged; 1 to 720. Absent: nothing is adopted. |
| `spec-from-body-apps` | `[]` | App ids whose PR bodies a script writes; such a PR closing no issue is judged against its title and body. |
| `self-merging-apps` | `[]` | App ids that enqueue and merge their own PRs; pr-merge writes no reasons comment or risk escalation on one, and its score still holds pr-merge's own merge. |
