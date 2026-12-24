# Resolve plugin settings through one four-layer cascade and a bound convention home

Teams need shared plugin settings and people need personal ones, and Claude Code's `userConfig` holds only a person's. Every setting resolves key by key through four layers, lowest first: the plugin default, `userConfig`, the tracked team file `<home>/<concern>.yaml`, and the gitignored `<home>/<concern>.local.yaml`. `<home>` is `docs/conventions` unless a marked region in the repository's `AGENTS.md` or `CLAUDE.md` names another directory, and it also holds model-read guidance as prose in `<concern>.md`. This gives each scope one place to set a value, keeps the team's choice reviewable, and lets a repository keep the conventions folder it already has.

## Considered options

- **Team files under `.claude/`**: other agents and tools do not read that directory.
- **A plugin's own file at the repository root**, as the work-item tracker once had: it sits outside the home every other setting uses.
- **A fenced config block inside `<concern>.md`**: a JSON Schema validator cannot check it without extracting it first.
- **One-line settings in the root instruction file**: they make it a config file with a parser contract the model does not need.
- **A fixed `docs/conventions` home**: a repository with conventions elsewhere would have two homes.
- **A user-global file**: `userConfig` already carries per-person values, so each would have two channels.
- **Falling back to `userConfig` when a team value is invalid**: a value the team had overridden would take effect. The plugin default applies instead.
- **PyYAML as a prerequisite**: every host that runs a reader would need it, so plugins carry a YAML-subset parser.

## Consequences

- On a policy-floor key, a personal value may only tighten the team's.
- Pipeline lanes must read team settings at the base commit, and policy-floor readers at the default branch, so a pull request cannot change the rules it is judged by.
- Consumers keep these files in their own repositories, so moving them again needs a [declared retirement](../../lib/references/retired-conventions.md).
- The [config-cascade contract](../../lib/references/config-cascade.md) owns the detailed rules, the optional organization layer, and the surfaces that depart from this record.
