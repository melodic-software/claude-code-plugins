# Keep babysit identity and trust keys in userConfig, out of a repository's reach

`babysit-prs` acts with the operator's credentials across many repositories, and anyone with write access can edit repository files. Operator identity, scope, bot-trust, and review-hold authority keys stay exclusively in `userConfig`, outside repository reach (see [config-resolution-policy.md](../../plugins/source-control/reference/config-resolution-policy.md) and `plugins/source-control/.claude-plugin/plugin.json`). Repository-scoped merge policy, including `merge.agent-identity`, resolves through the settings cascade from the base commit or default branch so a pull request cannot alter its own rules.

## Considered options

- **Every key in tracked repository settings:** a repository could widen the operator's trust boundary, and scope selection (`babysit_watched_owners`) would be circular before reading repositories.
- **Every key in `userConfig`:** `userConfig` is per-machine and cannot vary merge policy per repository.

## Consequences

- `merge.agent-identity` grants no credential; unattended merge refuses unless the acting token matches that login.
- When operator lane logins are unset, thread resolution falls back to `merge.agent-identity` only when base commit and default branch agree; unattended merge has no fallback.

## Confirmation

Verified by [`test_babysit_repo_config.py`](../../plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_repo_config.py) and [`test_babysit_merge_policy_config_read.py`](../../plugins/source-control/skills/babysit-prs/scripts/tests/test_babysit_merge_policy_config_read.py).
