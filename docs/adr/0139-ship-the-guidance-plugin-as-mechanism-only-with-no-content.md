# Ship the guidance plugin as mechanism only, with no content

- Status: accepted
- Date: 2026-11-28
- Related: [engineering-guidance README](../../plugins/engineering-guidance/README.md);
  the [load](../../plugins/engineering-guidance/skills/load/SKILL.md),
  [add](../../plugins/engineering-guidance/skills/add/SKILL.md) and
  [check](../../plugins/engineering-guidance/skills/check/SKILL.md) skills;
  [Hardcoded consumer specifics](../plugin-philosophy.md#hardcoded-consumer-specifics);
  ADR 0140 (where the content lives)

## Context

Teams want engineering positions (principles, patterns, practices, architectures) loaded into
interviews, design, planning and review, so the positions shape what agents recommend. A first
design split the work across two hosts: an `engineering-concepts` plugin shipped thousands of
concept records (each a pointer to an official source) with a lookup script and an adopt skill,
and the picks a person adopted lived in the standards layers.

That design shipped data that agents can research for themselves, so the copy drifts from its
sources. Every curation change needed a plugin release. A long list that loads without a reason to
apply it gives agents nothing to act on.

## Decision

1. **The plugin is `engineering-guidance`, and it ships only the mechanism:** `load` routes a
   problem by meaning to the matching guidance topics and loads only those files; `add` writes one
   position into its topic file in a checkout the person names and opens a pull request there;
   `check` validates a guidance folder.
2. **It ships no content:** no guidance, no concept records, no lookup by name, no adopt step, no
   schemas and no plugin settings.
3. **It names no repository.** It reads whatever org layer and subscriptions the person's and the
   repository's settings name, through the standards reader, so it installs for any consumer.
4. **It replaces `engineering-concepts` by a clean rename,** with no alias or compatibility shim
   left behind.

## Alternatives considered

- **(a) Split host: the plugin ships concept data and a lookup.** Drifts from the official
  sources, and curation waits on releases. Not chosen.
- **(b) An installable plugin carrying one person's or team's positions.** The standards contract
  has no plugin-contributed layer, and a plugin carrying one consumer's preferences breaks the
  consumer-agnostic rule. Not chosen.
- **(c) Positions written as standards files.** Mixes advice with binding rules. Not chosen; ADR
  0140 gives guidance its own advisory index.

## Consequences

- Guidance changes reach every reader on its next refresh, with no plugin release.
- With no source that publishes guidance, `load` reports that nothing matched and loads nothing.
- Looking up a concept by name, and the concept ids that lookup used, no longer exist.
- Recheck if the standards contract gains a plugin-contributed layer.
