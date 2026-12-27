# Read guidance from the repositories that publish it, as an advisory index beside standards

Design, planning, and review stages need a team's engineering judgment without confusing advice for enforceable rules. Publishing repositories therefore keep advisory positions in their own guidance folder, and the shared standards reader exposes them as a separate index ranked below every standard. The `engineering-guidance` plugin ships no content of its own, providing only skills to load, add, and check guidance so positions evolve without plugin releases.

## Considered options

- **Bundle a concept catalog in the plugin**: the earlier design drifted from upstream sources, required a release for every curation edit, and gave agents an unactionable list.
- **Ship one team's positions inside a plugin**: marketplace plugins must remain consumer-agnostic, and the standards contract has no plugin-contributed layer.
- **Merge guidance rows into the standards index**: blurs the boundary between advisory judgment and rules that review enforces.
- **Build a separate guidance repository and reader**: duplicates the subscription and confinement work the standards reader already performs.

## Consequences

- The plugin loads nothing on its own; at least one subscribed or current repository must publish guidance.
- Promoting an advisory position into an enforceable rule requires moving it into the publishing repository's standards.
