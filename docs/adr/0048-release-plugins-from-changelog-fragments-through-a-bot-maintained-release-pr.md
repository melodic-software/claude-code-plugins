# Release plugins from changelog fragments through one bot-maintained release pull request

Installed users get a plugin change only when the plugin's version rises. When every pull request
raised the version in `plugin.json` and added a `CHANGELOG.md` entry, two open pull requests for one
plugin conflicted on both files, and the busiest plugin got a new version about every two hours.
Now a pull request adds its own fragment file under `.changes/<plugin>/`, naming the size of the
version bump. A dedicated GitHub App turns the pending fragments into one release pull request.

## Considered options

- **Leave `version` out**: in a 2026-10-04 test, a commit to one of two unversioned plugins updated
  both, so every merge would refresh every plugin for every user.
- **Changesets**: it reads versions from npm `package.json` files, which these plugins do not use.
- **Towncrier**: its fragments name a type of change, not a version bump.
- **release-please**: it takes the bump from the commit title, and one squash title cannot carry a
  separate bump and notes for each plugin.
- **Bump on main after each merge**: main accepts only pull requests, so a bot would need to bypass
  that rule.
- **Bump in each pull request and repair conflicts with a script**: every collision costs another
  merge, commit and CI run.
- **The workflow's built-in `GITHUB_TOKEN` instead of an App**: checks on a pull request it opens or
  updates [wait for a person's approval](https://docs.github.com/en/actions/concepts/security/github_token),
  so no release could pass its required checks unattended.

## Consequences

- The version checks recognize the release by its branch name alone, `release/plugins`. That is safe
  only because a ruleset lets no one but the release App create, update or delete that branch.
  Loosening it would let a hand-written version bump past the checks.
- Rebuilding the release pull request cancels its running checks. When every new fragment caused a
  rebuild, the release never got through its checks to merge, so a push waits for running checks and
  a stale release waits out a settle window first.
