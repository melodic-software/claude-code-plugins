# bugs: consumer configuration

The single home for the `bugs` plugin's config-key contract. The team layer is
`config/bugs.yaml` (or `docs/conventions/bugs.yaml` when unbound), validated by [`schemas/bugs.schema.json`](../schemas/bugs.schema.json),
layered per the marketplace's config-cascade convention. It is read by `/bugs:scan` for focus area
selection and rotation, by `/bugs:write` for `native_suggestions`, and verified/written by `/bugs:setup`. Filing posture is a work-items key
([Filing posture](#filing-posture)). All layers are
optional: **zero config is a fully working state**, because rotation falls through to the bundled
generic default focus areas.

## Layers and resolution order

Three layers, resolved in this order, where a later layer refines an earlier one:

| Order | Layer | Path | Version control |
|---|---|---|---|
| 1 | `userConfig` | the file the `gotchas_file` option names (its `## Gotchas` only) | outside the worktree, so no git verdict applies |
| 2 | team (tracked) | `${CLAUDE_PROJECT_DIR}/config/bugs.yaml` (fallback `docs/conventions/bugs.yaml`) for keys; `config/bugs.md` (fallback `docs/conventions/bugs.md`) for prose and `## Gotchas` | must be tracked, the only layer teammates receive |
| 3 | personal override | `${CLAUDE_PROJECT_DIR}/config/bugs.local.md` (fallback `docs/conventions/bugs.local.md`) | must be gitignored, never staged |

`scripts/concat-gotchas.sh` probes `config/bugs.{md,local.md}` first and falls back to
`docs/conventions/bugs.{md,local.md}`. Ignore personal overrides with `config/**/*.local.*` and
`docs/conventions/**/*.local.*` in `.gitignore`.

Resolution anchors at the repo root, never at the CWD: `${CLAUDE_PROJECT_DIR}` when set, otherwise
`git rev-parse --show-toplevel`. Every layer that exists is read and merged;
reading one layer and stopping is not resolution. A malformed layer degrades soft: surface the error,
name the layer, resolve as if that layer were absent. Unknown keys are inert. Whenever the effective
config is surfaced to a human, report which layer supplied each value. `/bugs:scan` and `/bugs:write`
also concatenate each layer's `## Gotchas` section (see below) via
`scripts/concat-gotchas.sh`, which applies the special-root rule: a root that is home (or an
ancestor of it) or outside a git work tree has no team layer or personal override.

## Merge semantics

Declared here per the cascade convention, beside the keys they govern:

- **`areas`** entries **concatenate** across layers, in layer order, deduplicated by focus area `name`
  (a later layer's entry for an existing name replaces that one entry only). A layer that declares
  `areas: []`, an explicit empty list rather than an absent key, is an **opt-out** that drops every focus area
  inherited from earlier layers and from the bundled defaults; it is reported as an opt-out, not as a
  broken layer. When no layer declares `areas` at all, the bundled generic default focus areas apply.
- **`native_suggestions`** is a scalar, resolved **nearest-wins** over the `native_suggestions`
  option, the team file and the personal override; a value other than `on` or `off` is named (file,
  key, value) and that layer is skipped: a valid higher layer still wins, otherwise `on`, never a
  lower layer's value.

Wholesale replacement of an earlier layer is forbidden.

## Key partition: what does *not* belong in this file

`output_dir` stays a native Claude Code `userConfig` option and is **never** duplicated into this
cascade file. The two surfaces answer different questions and have different owners: `output_dir` is
one operator's personal report destination on one machine, set through Claude Code's own plugin
configuration prompt and stored in user settings; `areas` is team policy about
*this repository*, which structurally cannot ride a per-user, per-machine setting. Declaring
`output_dir` here would create two sources of truth for one value with no defined precedence between
them. It is therefore not a recognized key, and a layer that sets it is reported as an inert unknown key.

## File format

The team keys are plain YAML in `config/bugs.yaml` (fallback `docs/conventions/bugs.yaml`), checked against the schema; the
team prose sits beside it in `config/bugs.md` (fallback `docs/conventions/bugs.md`). The personal override is Markdown with a
fenced YAML block holding the same keys; prose outside the block is the consumer's own commentary,
except a `## Gotchas` section. The `gotchas_file` file supplies only its `## Gotchas` section.

```yaml
# config/bugs.yaml (or docs/conventions/bugs.yaml)
areas:
  - name: entrypoints
    globs:
      - 'src/api/**/*.ts'
      - 'src/cli/**/*.ts'
  - name: billing-core
    globs:
      - 'src/billing/**/*.ts'
```

### Consumer `## Gotchas` (cascade scope)

A `## Gotchas` section in the `gotchas_file` file, `config/bugs.md` (or `docs/conventions/bugs.md`) or
`config/bugs.local.md` (or `docs/conventions/bugs.local.md`, outside any YAML fence) is the **local scope** for repo-specific lines the
model should see when `/bugs:scan` or `/bugs:write` loads. Layers concatenate in cascade order after
the bundled gotchas. Each line records a failure the model actually hit in this repository, the
same failure-driven rule the bundled gotchas follow. Generalizable lines belong in the shipped
skill via an issue to this marketplace; see
[`lib/references/config-cascade-consumer-gotchas.md`](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/config-cascade-consumer-gotchas.md).

## Filing posture

`filing_posture` is team policy for the explicit filing argument, and it lives in the work-items
plugin's team file, `config/work-items.yaml` (or `docs/conventions/work-items.yaml`; schema
`plugins/work-items/schemas/work-items.schema.json`). `manual-only`, the default, means `--track`
files nothing and prints why; a standing autonomous lane must not file into this tracker.
`allowed` permits `--track` to file. Neither value ever makes a bare invocation file: filing always
needs the explicit argument as well. Resolve it highest first:

1. `filing_posture` in `config/work-items.yaml` (or `docs/conventions/work-items.yaml`): layer `work-items`.
2. The default, `manual-only`: layer `default`.

A value other than `manual-only` or `allowed` is named (file, key, value) and that layer is
skipped. No bugs layer is read for it: a `filing_posture` left in `config/bugs.yaml` (`docs/conventions/bugs.yaml`) or
the personal override is ignored, and `/bugs:setup check` warns about it.

## Keys

| Key | Type | Default | Meaning |
|---|---|---|---|
| `areas` | list of focus area entries (sub-keys below) | bundled generic default focus areas | The rotation set `/bugs:scan` walks on a bare invocation, in declaration order. Concatenating merge with an empty-list opt-out (above). |
| `native_suggestions` | `on` \| `off` | `off`, or before Claude Code 2.1.334 `on` | Whether `/bugs:write` suggests `/bug`, a Claude Code command only the person can run. Beats the `native_suggestions` option; the personal override beats it. A run called with `--unattended` never suggests it and with the value `on` writes `Withheld suggestion (unattended): /bug` instead. With `off` it writes neither. |
| `verification`, `verification_skills.<skill>` | `off` \| `light` \| `standard` \| `strict` | `light` | How much independent checking `/bugs:scan` runs: `light` and `off` skip the Step 4 gate and report candidates as `unverified`. Read from `<home>/bugs.yaml` (`config/bugs.yaml`, fallback `docs/conventions/bugs.yaml`) on the default branch only, through `lib/read-verification.sh`; no other layer sets it, and a skill entry beats the plugin value; unlike the malformed-layer rule above, an invalid value at either key, a list or map, a key set twice, or a file that does not parse resolves `standard` (the floor for an invalid or unparsable value), not the default or the plugin value ([verification level](https://github.com/melodic-software/claude-code-plugins/blob/main/lib/references/verification-level.md#resolution)). |

### `areas[]` sub-keys

| Sub-key | Required | Type | Meaning |
|---|---|---|---|
| `name` | yes | string, kebab-case | The focus area's identity: what `--area <name>` selects, what the cursor records, and what the merge deduplicates on. Must be unique within the resolved set. |
| `globs` | yes | list of glob patterns | The files this focus area hunts, relative to the repo root. A focus area whose globs match no files is skipped and recorded as skipped, never as exhausted. |

A focus area entry missing `name` or `globs` is malformed: report it, name its layer, and resolve as if that
one entry were absent. Do not discard the whole layer.

## Consumer `.gitignore`

This recursive line ignores the personal override, `docs/conventions/bugs.local.md`; see
[config locations](config-locations.md).

```gitignore
config/**/*.local.*
docs/conventions/**/*.local.*
```

`/bugs:setup` recommends this line; no plugin writes the consumer's `.gitignore`.
