# Keep babysit identity and trust keys in userConfig, out of a repository's reach

`babysit-prs` acts with the operator's credentials across many repositories, and anyone who can write to a repository can change its files. Six keys come only from the operator's `userConfig`, because a repository that could set them could widen the loop's authority over itself: `babysit_watched_owners`, `babysit_self_logins`, `babysit_intended_write_identity`, `babysit_lane_logins`, `babysit_approver_bot_logins` and `babysit_extra_bot_logins`. A repository still sets its own merge policy, including which of its bots count as internal and the one login that may merge there unattended (`merge.agent-identity`), both read only from its base commit or default branch.

## Considered options

- **Every key in the repository's tracked settings**: beyond the authority problem, `babysit_watched_owners` would be circular, because the loop needs it to choose which repositories to read.
- **Every key in `userConfig`**: it holds one value per machine, so it cannot express merge policy that differs by repository.

## Consequences

- `merge.agent-identity` grants no credential: the unattended merge refuses unless the token already acts as that login.
- When `babysit_lane_logins` is unset, resolving threads on the operator's own pull requests uses `merge.agent-identity` instead, and only when the base commit and the default branch agree on it. The autopilot merge tier has no such fallback and refuses.
