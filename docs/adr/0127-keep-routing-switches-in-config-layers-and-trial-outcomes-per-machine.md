# Let only user-owned settings enable automatic delegation to another vendor

`/multi-agent:route` can invoke Codex or Antigravity on the operator's plan with write access, so a repository that could toggle auto-delegation would start write runs on contributors' accounts. Auto-delegation therefore ships disabled and takes effect only from the user-owned role-map file outside any git work tree, ignoring tracked team and local repository layers. Route invokes external CLIs solely through its narrow `delegate` wrapper, which re-verifies that user-owned setting before every run.

## Considered options

- **Put the switch in repository config layers**: any contributor with write access could turn on write-capable delegated runs for others.
- **Grant route the full `external-agents run` command**: would pre-approve unconstrained runner flags (extra directories, unsandboxed execution, session resume, and arbitrary prompt paths) instead of only product, use, model, and effort.
- **Store the switch as a native `userConfig` boolean**: aligns with [ADR 0039](0039-keep-babysit-identity-keys-in-userconfig-and-move-repository-keys-to-the-cascade.md) and avoids verifying the file sits outside git, but splits delegation from the user's vendor role map until migrated.

## Consequences

- Expanding `delegate`'s accepted flag surface loosens a security boundary and requires an explicit owner decision.
- This gate governs `/multi-agent:route` only; direct vendor skills hold their own runner grants when explicitly invoked by the user.
