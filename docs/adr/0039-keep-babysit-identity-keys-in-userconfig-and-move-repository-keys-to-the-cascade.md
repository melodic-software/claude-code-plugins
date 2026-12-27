# Keep babysit identity and trust keys in userConfig, out of a repository's reach

`babysit-prs` acts with the operator's credentials across many repositories, and anyone with write access to a repository can change its files. Operator identity, scope, bot-trust, and review-hold authority keys therefore stay exclusively in the operator's `userConfig`, where repository files cannot widen the loop's authority over itself (see [config-resolution-policy.md](../../plugins/source-control/reference/config-resolution-policy.md) and `plugins/source-control/.claude-plugin/plugin.json` for the live key list). Repository-scoped merge policy, including the login permitted to merge unattended (`merge.agent-identity`), resolves through the settings cascade from the repository's base commit or default branch so a pull request cannot alter the rules governing it.

## Considered options

- **Every key in tracked repository settings**: a repository could widen the operator's trust boundary, and scope selection (`babysit_watched_owners`) would be circular because the loop needs it before reading repositories.
- **Every key in `userConfig`**: `userConfig` holds one value per machine and cannot express merge policy that differs by repository.

## Consequences

- `merge.agent-identity` grants no credential; unattended merge refuses unless the acting token already matches that login.
- When operator lane logins are unset, thread resolution on the operator's pull requests falls back to `merge.agent-identity` only when the base commit and default branch agree, while unattended merge has no fallback.
