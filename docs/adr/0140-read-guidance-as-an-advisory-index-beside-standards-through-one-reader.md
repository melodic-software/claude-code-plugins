# Read guidance from the repositories that publish it, as an advisory index beside standards

Interviews, design, planning and review should weigh a team's engineering positions without treating
them as rules. A repository publishes its positions in its own guidance folder, and the standards
reader prints them as a second index that ranks below every standard. The `engineering-guidance`
plugin ships only the skills that load, add and check guidance. This keeps advice apart from the
rules that review enforces, and lets a position change without a plugin release.

## Considered options

- **Ship a concept catalog in the plugin.** This was the first design. The copy drifts from its
  official sources, every curation change needs a release, and a long list with no reason to apply
  it gives agents nothing to act on.
- **Ship a plugin that carries one team's positions.** Plugins here must work for any consumer, and
  the standards contract has no layer that a plugin contributes.
- **Put guidance rows in the standards index.** Review would lose the line between binding and
  advisory.
- **Use a separate guidance repository and reader.** The standards reader already does this work.
- **Read every subscribed repository live.** Any owner's next commit would steer the subscriber's
  agents, so a repository whose owner is not trusted must be pinned to a commit.
- **Load guidance only on request.** The stages that need it most would have to remember to ask.

## Consequences

- The plugin alone loads nothing: a repository the person reads must publish guidance.
- To bind, a position must move into the publishing repository's standards.
