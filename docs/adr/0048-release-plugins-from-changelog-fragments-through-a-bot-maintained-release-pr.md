# Release plugins from changelog fragments through one bot-maintained release pull request

Installed Claude Code users receive a plugin update only when `plugin.json`'s version rises, so bumping `plugin.json` and `CHANGELOG.md` in every pull request caused frequent merge conflicts. Pull requests now add independent changelog fragments under `.changes/<plugin>/` naming the bump size, and a dedicated GitHub App rolls pending fragments into one release pull request. Shared-file edits need no fragments because [dist-branch assembly](0156-assemble-plugins-on-dist-branch-via-git-subdir.md) auto-bumps every affected plugin at release time.

## Considered options

- **Leave `version` out**: any commit refreshes every unversioned plugin for every user.
- **Changesets**: reads npm `package.json` manifests, which these plugins do not use.
- **Towncrier**: classifies change types instead of computing per-plugin semver bumps.
- **release-please**: derives bumps from commit titles, so one squash commit cannot carry separate bumps and notes per plugin.
- **Bump on `main` after merge**: requires a bot to bypass branch protection.
- **Repair per-PR conflicts**: every collision costs another merge and CI run.
- **Built-in `GITHUB_TOKEN`**: pull requests it opens or updates [wait for human approval](https://docs.github.com/en/actions/concepts/security/github_token) before checks run.

## Consequences

- Version checks recognize releases solely by the `release/plugins` branch name, safe only because `github-iac` locks create, update, and delete on that branch to the release App.
- Breaking changes bump major at 1.0 or above and minor led by `**Breaking:**` at 0.x; the marketplace carries no `renames` map, and retiring a plugin removes both its `marketplace.json` entry and `plugins/<name>/` in one pull request (`scripts/check-plugin-manifest-presence.sh`).
