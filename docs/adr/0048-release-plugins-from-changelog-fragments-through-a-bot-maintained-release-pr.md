# Release plugins from changelog fragments through one bot-maintained release pull request

Installed Claude Code users receive plugin updates only when `plugin.json`'s version rises, so per-PR manifest and changelog bumps caused constant merge conflicts. Pull requests now add independent fragments under `.changes/<plugin>/` naming the bump size, and a dedicated GitHub App rolls pending fragments into one release pull request. Shared-file edits need no fragments because [dist-branch assembly](0156-assemble-plugins-on-dist-branch-via-git-subdir.md) auto-bumps affected plugins at release time.

## Considered options

- **Omit `version`:** every commit refreshes every unversioned plugin for every user.
- **Changesets / Towncrier / release-please:** tied to npm manifests, change-type buckets, or single-commit titles rather than per-plugin semver bumps.
- **Bump on `main` after merge:** requires bypassing branch protection.
- **Repair per-PR conflicts:** each collision costs another merge and CI run.
- **Built-in `GITHUB_TOKEN`:** PRs it opens [wait for human approval](https://docs.github.com/en/actions/concepts/security/github_token) before checks run.

## Consequences

- Version checks recognize releases solely by the `release/plugins` branch name, safe only because `github-iac` locks that branch to the release App.
- Breaking changes bump major at 1.0+ and minor led by `**Breaking:**` at 0.x; the marketplace carries no `renames` map, and retiring a plugin removes both its marketplace entry and `plugins/<name>/` in one PR.

## Confirmation

Enforced by [`check-changelog-fragments.sh`](../../scripts/check-changelog-fragments.sh) and [`check-plugin-manifest-presence.sh`](../../scripts/check-plugin-manifest-presence.sh).
