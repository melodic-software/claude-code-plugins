# Review-lane holds: clearing holds

- `allowed-bot-sender-ids`, so their PRs stay red until a person on the trusted-actor list pushes a
  commit to the head. Dependabot, the release App and the standards-sync App are exempt by numeric
  author id, except that their PR fails when a changed file (or a renamed file's old path) is a
  trust-gate path (the hold-paths above less the security review's own files, matched
  case-insensitively), since no lane
  reviews it. An approval of the current head by a person on the trusted-actor list's `human`
  list clears it; a new push needs a new approval. Then re-run `ci-status`, since a review does
  not. While `merge.diff-check.path-holds` is false (this repository's
  setting, owner decision Q21, 2026-10-29), `scripts/sync-hold-floor.py` writes a guard after

- `hold_patterns` that empties it for every author but Dependabot, so only a Dependabot PR is held
  for its paths: its action-pin bumps bring in third-party code (owner decision Q24). The exception
  (owner decision Q-ANTHROPIC-DEPS) is a Dependabot PR whose every changed file is a modified
  workflow or `action.yml` and whose every change block only swaps the ref (and version comment)
  of one `uses:` line of an action whose owner `merge.dependabot.trusted-action-owners` lists
  (this repository: `anthropics`, `melodic-software` and the major vendors' GitHub-verified
  organizations, owner decision 2026-11-23), read from the diff in the broker step's file pages. Both refs
  must be 40-hex SHAs, the comment a version token (`# v1.0.266`), and each new SHA a commit a tag
  of the action's repository points to (an unauthenticated `git ls-remote --tags`), so a branch,
  a commit no tag names or a SHA swapped for a tag keeps the hold. An official vendor's action
  (`actions`, `github`, `dependabot`, `microsoft`, `azure`, `anthropics`, `openai`, any case;
  owner decision D3) may instead move from one
  version tag (`vN`, `vN.N`, `vN.N.N`) to another that exists in its repository; any other tag
  swap keeps the hold. Any other line, file, status or owner, a
  patch GitHub omitted or cut short, or an unread tag list keeps the hold, and an unreadable
  owner list fails closed. The same shape and tag check for an owner the list leaves out
  (owner decision 2026-11-23, dependency review verdict for any owner) clears the hold once the
  lanes App's newest pr-unblock review-dependency round marker on the PR names the head with

- `verdict=merge`; until then ci-status fails with `#<n> by Dependabot swaps only action refs,
  each to a tagged commit, on trust-gate paths`, which review-dependency reviews instead of
  skipping, and the pr-unblock dispatcher re-runs ci-status after the verdict. A marker by any
  other account, for another head, a newer non-merge marker, or unreadable comments keep the
  hold. A Dependabot PR whose one trust-gate path is `lib/cdn-pins/pins.json`, modified in place
  as the lanes App's CDN pins sync commit leaves it, clears on that same marker (owner decision

- Q154 A); until then ci-status fails with `#<n> by Dependabot changes only the CDN pins record on
  trust-gate paths`, which review-dependency reviews too. The same holds a same-repository PR that changes a trust-gate
  path when an App named in `merge.trust-path-hold-apps` (the base commit's `pr-pipeline.yaml`,

- `[bot]` logins; this repository names only `trust-path-hold-off[bot]`, a login no App holds, so
  the hold is off) opened it, is the
  author or committer of one of its commits by account or noreply address, or pushed to its head
  branch (the repository activity API), since its head can rewrite the review callers; a person
  merges it. Such a PR still needs both lanes when no trust-gate path changed. ci-status reads the

- App list, the PR's commits and the branch's push history only once a trust-gate path matched,
  and an unreadable one, a commit list shorter than the PR, or a full page of pushes fails closed.

- A draft is exempt. Restoring the App hold takes three steps: list `melodic-agent[bot]` again, set

- `merge.diff-check.path-holds` true and run `scripts/sync-hold-floor.py`, because ci-status's inline hold runs only while `path-holds` is
  true, a 3000-file list included. The formatter-only proof stands in for both lanes on a trust-gate
  path only with a trusted approval of the head while `path-holds` is true; false, it needs none.
