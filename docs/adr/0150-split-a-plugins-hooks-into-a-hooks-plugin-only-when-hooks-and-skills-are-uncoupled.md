# Split a plugin's hooks into a hooks plugin only when hooks and skills are uncoupled

- Status: accepted
- Date: 2026-12-08
- Related: [#20364](https://github.com/melodic-software/claude-code-plugins/issues/20364);
  the [testing-hooks README](../../plugins/testing-hooks/README.md);
  [`scripts/shared-copies.txt`](../../scripts/shared-copies.txt) (ADR 0019, shared-library copies)

## Context

A plugin's hooks run only while the whole plugin is enabled, so every one of its skill listings
loads into each session that wants the hooks. Claude Code cannot hide one plugin skill:
`skillOverrides` does not apply to plugin skills
([Override skill visibility from settings](https://code.claude.com/docs/en/skills#override-skill-visibility-from-settings)).
A hook meant to run in every session therefore costs the context of skills that are needed only
now and then.

Most plugins that ship both are coupled: a hook acts only on the plugin's own agents, gates its own
skill, or tells Claude to run one of its skills. Splitting those leaves a hook that points at
something that may not be installed. The `testing` plugin's `test-weaken` edit guard is not
coupled that way: it reads the repository's testing config and scans the edit, and no skill
needs it to run.

An installed plugin cannot read files outside its own directory, so a hook that shares code with
a skill needs its own copy.

## Decision

1. **Split a plugin's hooks out only when the hooks and the skills are not coupled in either
   direction.** A hook that serves, gates or invokes the plugin's own skills or agents stays with
   them, and so does a skill that needs the hook to work.
2. **The skill plugin keeps the name; the hooks go to `<name>-hooks`.** The plugin name namespaces
   every skill (`/testing:write`), so renaming the skill plugin would break every invocation.
3. **No dependency link in either direction.** Neither plugin lists the other in `dependencies`;
   each can be enabled alone, and a user who turned a hook option on installs `<name>-hooks` and
   sets the option there, as the skill plugin's changelog says.
4. **Shared files go through registered copies** in `scripts/shared-copies.txt`
   (`scripts/sync-shared-copies.sh`): one canonical file, and a copy in each plugin that needs it.

## Alternatives considered

- **(a) Keep the hooks in the skill plugin.** The hooks stay on only with every skill listing
  loaded. Not chosen.
- **(b) Split every plugin that ships both.** Coupled hooks would point at skills or agents that
  may be off. Not chosen.
- **(c) The skill plugin depends on `<name>-hooks`.** An existing install would get the hooks on
  update, but the skill plugin would then fail to load without the hooks plugin
  ([Dependency errors](https://code.claude.com/docs/en/plugins/troubleshooting#dependency-errors)),
  coupling the two again. Not chosen.

## Consequences

- `testing-hooks` carries the `test-weaken` rows and the `test_guards_enabled` option, and
  `testing` ships no hooks.
- A user who had the hook option on loses the guard until they install `<name>-hooks` and set the
  option there.
- The hooks plugin carries copies of the code it shares, kept in sync by the copy check.
- Recheck if Claude Code lets a setting hide one plugin skill or turn off one plugin's hooks.
