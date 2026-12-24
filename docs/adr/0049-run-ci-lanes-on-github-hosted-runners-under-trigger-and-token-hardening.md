# Run CI lanes on GitHub-hosted runners under trigger and token hardening

The autonomy plugin requires isolation level `L2` for unattended runs: a whole-process boundary that
denies outbound network access by default. The GitHub-hosted runners our lanes use have open
outbound access, so `L2` would block every CI lane. We run lanes there anyway while the five
conditions in the
[isolation ladder](../../plugins/autonomy/reference/guardrails/isolation-ladder.md#ci-lanes-on-provider-hosted-runners)
hold: trusted authors only, no forks, short-lived scoped tokens, a kill switch, and a fresh runner
for each job. They limit who can reach a lane and what its credentials can do.

## Considered options

- **Keep `L2` and block CI lanes.** The pull request pipeline would stay on local machines, which is
  the work CI was meant to take over.
- **Self-hosted runners behind an egress firewall.** More machines to operate and patch. Still open
  for a repository whose threat model needs it.
- **GitHub's own egress firewall for hosted runners.** Only a technical preview when we looked.
  Reconsider it at general availability, since it removes the reason for this exception.

## Consequences

- A steered lane can still send out whatever it can read. Claude Code's sandbox limits shell
  commands to GitHub's hosts by default, but the runner does not, and some jobs turn the sandbox
  off.
- Filtering text by its author does not cover web pages, CI logs, or text a trusted bot quotes from
  someone else. We accept that and treat such text as data.
- Self-operated runners are not covered and stay at `L2`.
