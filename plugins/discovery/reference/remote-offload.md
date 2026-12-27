# Optional remote delegation (cloud offload)

Local subagent dispatch is the zero-config default for `/discovery:explore` and
`/discovery:research`. Both skills also support offloading a broad or non-interactive read-only
pass to a remote delegation runner when the host environment or repository configures one.

## Detecting available capability

Never assume a remote runner exists, never install one, and never hardcode a publisher, service
URL, or repository workflow name. Offer or use remote offload only when a delegation capability is
explicitly observed in this session or repository:

- an active MCP delegation tool in this session's toolset (declared by the host or user),
- a local delegation CLI configured in the environment or repository instructions, or
- a project-declared issue-label or workflow trigger documented in the consuming repository.

If none is observed, stay on the default local subagent path silently.

## When to offload vs. stay local

- **Offer remote offload** when the pass is read-only, non-interactive, broad (multi-area codebase
  sweep, multi-topic comparison, or background gathering while local work continues), and does not
  need tight turn-by-turn steering in the current session.
- **Stay local** for single-file or tight-iteration asks, when local uncommitted edits are the
  subject of `/discovery:explore`, or when the caller requires an immediate in-workspace memory
  slice before proceeding.

## Contract invariants on remote runs

- **Read-only scope.** Request a read-only execution mode; remote exploration and research never
  mutate repository code or open pull requests.
- **Explicit user consent or caller opt-in.** In an interactive session, offer remote offload
  rather than silently switching away from local execution unless the caller asked for remote
  execution.
- **Artifact and verification handoff.** When the remote run completes, fetch its structured
  report or artifact back into the session and apply the same evidence, read-verification, and
  project-fit standards before treating its conclusions as settled; a remote summary without
  retrieved primary evidence stays unverified.
- **Graceful fallback.** If remote dispatch is unavailable, refused, or fails before starting,
  fall back cleanly to the default local subagent route.
