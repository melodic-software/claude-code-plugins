# docs-hygiene: consumer configuration

The key contract for the settings of the `docs-hygiene` plugin. Every key is optional: with
nothing set, each skill runs on the defaults below.

## Layers

Resolved lowest first; a later layer wins
([ADR 0075](https://raw.githubusercontent.com/melodic-software/claude-code-plugins/main/docs/adr/0075-resolve-plugin-settings-through-one-four-layer-cascade-and-a-bound-convention-home.md)):

| Order | Layer | Where |
|---|---|---|
| 0 | default | the Default column below |
| 1 | repository | `docs/conventions/docs-hygiene.yaml` at the repository root, tracked, validated by [`schemas/docs-hygiene.schema.json`](../schemas/docs-hygiene.schema.json) |

The plugin has no `userConfig` option, and no `~/.claude` file, `.claude/` file or personal override
sets these keys. A missing file or key leaves the default, and the repository layer does not apply
outside a git working tree or when the working tree's root is `$HOME` or an ancestor of it.

A key the schema does not list is reported as a warning and changes nothing for the other keys.
`/docs-hygiene:setup apply` names it in one warning, writes the asked-for key and keeps the unknown
key's line as written.

## Keys

| Key | Values | Default | Reader and effect |
|---|---|---|---|
| `verification`, `verification_skills.<skill>` | `off`, `light`, `standard`, `strict` | `light` | `/docs-hygiene:audit-derivability` (the spot-test), `/docs-hygiene:audit-noise` (the verification pass) and `/docs-hygiene:extract-ssot` (the adversarial-review round), through `lib/read-verification.sh`. Read from the default branch; a skill entry beats the plugin value. An invalid value at either key, a list or map, a key set twice, or a file that does not parse resolves `standard` (the floor for an invalid or unparsable value), not the default or the plugin value ([verification level](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/verification-level.md#resolution)). |
| `exclude_paths` | list of non-empty repository-relative glob strings (quote patterns starting with `*`) | `[]` | `/docs-hygiene:audit-noise` and `/docs-hygiene:audit-encapsulation`: their `detect.sh` scripts read it through `lib/exclude-paths.sh`, from the repository's convention home. `/docs-hygiene:audit-derivability`, `/docs-hygiene:audit-progressive-disclosure` and `/docs-hygiene:extract-ssot`: the agent reads it, as the skill text says. Patterns match paths relative to the repository root (`**` matches zero or more path segments, `*` matches within one segment, trailing `/` matches the directory subtree). Matched paths are dropped before scanning and judgment. An invalid value (scalar, map, empty item, or unparsable file) drops the layer to `[]`; the two scripts warn about it on stderr. |
