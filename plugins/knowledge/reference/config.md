# knowledge: consumer configuration

The key contract for the repository layer of the `knowledge` plugin. Every key is optional: with
nothing set, each skill runs on the defaults below. The plugin's `userConfig` options (the README's
Options reference) are per-user only and are not keys here.

The keys live in one file, `<home>/knowledge.yaml`, tracked and validated by
[`schemas/knowledge.schema.json`](../schemas/knowledge.schema.json); `<home>` is the convention home
bound in the pointer region of `AGENTS.md` or `CLAUDE.md`, else `docs/conventions`. No `userConfig`
option, `~/.claude` file or personal override sets them. `lib/read-verification.sh` reads the
committed copy at the default branch, and a missing file or key resolves to the default.

| Key | Values | Default | Reader and effect |
|---|---|---|---|
| `verification`, `verification_skills.<skill>` | `off`, `light`, `standard`, `strict` | `light` | `/knowledge:video-digest` Phase 9.4: whether the vision fidelity spot-check goes to a fresh-context subagent; `light` and `off` skip it and the slice is reported structural complete only. `/knowledge:docpage-digest` Phase 4 on the single-page path: whether the two verifier arms run; `light` and `off` skip them and the slice is labeled unverified. A skill entry beats the plugin value. An invalid value at either key, a list or map, a key set twice, or a file that does not parse resolves `standard` (the floor for an invalid or unparsable value), not the default or the plugin value ([verification level](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/verification-level.md#resolution)). |
