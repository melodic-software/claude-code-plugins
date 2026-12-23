# improvement: consumer configuration

The single home for the `improvement` plugin's config-key contract. The surface resolves through
the four layers of the marketplace's
[config-cascade contract](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/config-cascade/README.md#the-layers).
It is read by `/improvement:find` for Tier 2 evidence-source resolution, the hotspot recipe's
churn window and exclusion patterns, the Stage 2 skill-dispatch cap, and the unattended run controls, by
`/improvement:improve` for `publish_posture`, and verified/written by
`/improvement:setup`. All layers are optional: **zero config is a fully working state**. Tier 0
repo-native evidence needs nothing declared, and an absent Tier 2 declaration is a recorded
evidence gap in the finder's report, never an error.

## Layers and resolution order

Four layers, lowest first, where a later layer refines an earlier one:

| Order | Layer | Source | Version control |
|---|---|---|---|
| 0 | plugin default | the Default column of [Keys](#keys) | n/a |
| 1 | `userConfig` | the plugin's `userConfig` option for the key ([userConfig options](#userconfig-options)), per person, across repositories | outside the worktree, so no git verdict applies |
| 2 | team | `<home>/improvement.yaml`, validated by [`schemas/improvement.schema.json`](../schemas/improvement.schema.json) | must be tracked, the only layer teammates receive |
| 3 | personal | `<home>/improvement.local.yaml`, same schema | must be gitignored, never staged |

`<home>` is the convention home the pointer region of `AGENTS.md` or `CLAUDE.md` binds, else
`docs/conventions` ([config locations](config-locations.md)). Resolution anchors at the repository
root (`<root>`), `git rev-parse --show-toplevel`, never at the CWD; `<home>` is relative to it. When that root is `$HOME`, an ancestor of
`$HOME`, or not inside a git working tree, the team and personal layers are not applicable: report
both with that reason and resolve the default and `userConfig` only.

Every layer that exists is read and merged; reading one layer and stopping is not resolution. A
malformed layer degrades soft: name the file, key and value, and resolve as if that layer were
absent, so a valid higher layer still wins, otherwise the default. Unknown keys are inert. Whenever
the effective config is surfaced to a human, report which layer supplied each value.

### userConfig options

Each key in [Keys](#keys) has a `userConfig` option of the same name, except `evidence_sources`:
a nested map that `userConfig` cannot hold, so its option is `evidence_sources_file`, a `file`
option naming a YAML file of the user's whose top-level `evidence_sources` key has the shape below.
The options have no manifest default: an option that reads empty, or still reads as a literal
`${user_config.…}` placeholder, is unset and supplies nothing. `${user_config.KEY}` is substituted
only in skill content, so each skill that reads this surface carries the option values in its own
`SKILL.md`. Values are set through Claude Code's plugin configuration
(`/plugin configure improvement@<marketplace>`); no skill writes `pluginConfigs` or user settings.

## Retired locations

Old `~/.claude/improvement.md`, `.claude/improvement.md`, and `.claude/improvement.local.md` files
are not read. The repository-scope retirement records in [`retirements.yaml`](../retirements.yaml)
(`improvement-r001` and `improvement-r002`) are demoted to `report-only`: `/improvement:setup check`
runs `lib/check-retirements.sh` with `--root <root>` and reports any leftover as INFO history only.

## Filing posture

`filing_posture` is team policy for unattended tracker writes, and it lives in the work-items
plugin's team file, `docs/conventions/work-items.yaml` (schema
`plugins/work-items/schemas/work-items.schema.json`), not in an improvement layer. It gates
unattended `/improvement:find` filing and unattended `/improvement:improve` overflow filing.
`manual-only`, the default, means the run files nothing: it lists what it would have filed in
its report and prints `filing skipped: filing_posture is manual-only (<layer>); report-only`.
`allowed` permits the filing the skill describes. Resolve it highest first:

1. `filing_posture` in `docs/conventions/work-items.yaml`: layer `work-items`.
2. The default, `manual-only`: layer `default`.

A value other than `manual-only` or `allowed` is named (file, key, value) and that layer is
skipped. A `filing_posture` in an improvement layer is ignored, and `/improvement:setup check`
warns about it. Interactive filing the user picks is not gated by it.

## Merge semantics

Declared here per the cascade convention: **per-key override, with two declared list
refinements and one ceiling.**

- **Scalar keys** (`churn_window`, `churn_exclude_defaults`, `publish_posture`, and every
  `find_*` key except `find_open_item_cap`): a later layer replaces the value key by key; a key absent from a later
  layer keeps the earlier layer's value.
- **`find_open_item_cap`** is a ceiling personal settings can only lower. The team layer's value,
  else the bundled default, sets it. The `userConfig` and personal layers each apply only
  when lower, so the effective cap is the smallest of the three. A higher personal value is ignored
  and reported.
- **`churn_exclude`**: entries **union** across layers, and with the mechanical files resolved from
  the repository unless `churn_exclude_defaults: false`. A later layer adds patterns; it never silently drops an
  earlier layer's.
- **`evidence_sources`** merges **per source name**: a later layer's entry for source X
  replaces X only. A later layer declaring a source name with an empty body is an explicit
  opt-out that removes the inherited source (reported as removed, not broken).
- **`shared_owners`** merges **per role name** (`standards_sync`, `shared_ci`, `shared_packages`,
  `cross_repo_hub`, `governance_iac`): a later layer replaces only the roles it names, and setting a
  role to `null` or an empty body (or `{}` in JSON) explicitly opts out of an inherited role
  (reported as removed, not absent). When `shared_owners.standards_sync` is **absent** (not
  explicitly opted out via `null`, an empty body, `{}`, or `repo: null`), `/improvement:find` falls
  back to `standards_repository` from `docs/conventions/source-control.yaml` (one owner per value);
  an explicit opt-out suppresses that fallback too.
- **`topology_boundaries.do_not_merge`** **unions** across layers: a personal layer may add
  `do_not_merge` entries and never weakens or removes entries declared in the team layer.

Wholesale replacement of an earlier layer is forbidden.

## File format

The team and personal files are plain YAML. The `evidence_sources_file` a `userConfig` option names
holds only the `evidence_sources` key, in the same shape.

```yaml
churn_window: "90 days ago"
churn_exclude:
  - '(^|/)generated/'
  - '(^|/)fixtures/recorded/'
churn_exclude_defaults: true
find_open_item_cap: 5
find_run_item_cap: 3
find_run_item_cap_floor: 1
find_run_item_cap_ceiling: 5
find_size_band: all
find_scope: repo
find_suppress_dismissed: true
find_dismissal_breaker_percent: 15
find_stage2_lane_cap: 3
publish_posture: pr
evidence_sources:
  app-telemetry:
    mcp_server: my-observability-mcp
    kind: metrics
    scope: production web tier
    hints: start with request failure rate and p95 latency
shared_owners:
  standards_sync:
    repo: example-org/standards
    manifest_path: manifests/sync.yaml
  shared_ci: example-org/shared-workflows
  shared_packages: example-org/shared-libs
  cross_repo_hub: example-org/engineering-hub
  governance_iac: example-org/forge-iac
topology_boundaries:
  do_not_merge:
    - repos:
        - example-org/public-sdk
        - example-org/private-billing
      reason: Public SDK and private billing must keep separate trust and visibility boundaries.
```

## Keys

| Key | Type | Default | Meaning |
|---|---|---|---|
| `churn_window` | string accepted by `git log --since`, made of letters, digits, spaces and `.:,/+-` only | `"90 days ago"` | The hotspot recipe's change-frequency window, its main tuning knob. A value with any other character is malformed and never reaches the command. The recipe's history-depth gate still applies: a window the history does not cover shrinks or downgrades to an evidence gap regardless of this value. |
| `churn_exclude` | list of ERE patterns | `[]` | Extra patterns matched against paths from `git log --name-only` and excluded from churn counting. Unioned across layers and with the mechanical files resolved from the repository. |
| `churn_exclude_defaults` | boolean (`true` \| `false`, since bare `on`/`off` is the YAML 1.1 coercion footgun and is not accepted) | `true` | `false` drops the exclusions resolved from the repository (the lockfiles, generated or minified output, snapshots and vendored trees its `.gitattributes`, build and manifest files show: the hotspot recipe's Step 2), leaving only declared patterns. The plugin ships no exclusion list. |
| `find_open_item_cap` | non-negative integer | `5` | Applied to each source label on its own (`source: improvement-find`, `source: architecture-improve`): unattended `/improvement:find` files nothing under a label while the open items carrying it number at or above this, and otherwise files no more than the room left under it. A hard stop the invocation prompt cannot raise, and personal layers can only lower ("Merge semantics"); `0` stops all unattended filing. A value that is not a non-negative integer is malformed: that layer's value is ignored and reported. |
| `find_run_item_cap` | positive integer | `3` | Where the adaptive per-run filing cap starts: how many items one unattended run files, across all source labels. |
| `find_run_item_cap_floor`, `find_run_item_cap_ceiling` | positive integers | `1`, `5` | The range that cap adapts within. Floor, start and ceiling must ascend (equal is allowed); otherwise all three take their defaults and the conflict is reported. |
| `find_size_band` | `all` \| `small` \| `medium` \| `large` | `all` | The candidate sizes an unattended run ranks. |
| `find_scope` | `repo`, or a target in the form `/improvement:find` accepts | `repo` | What an unattended run scans. |
| `find_suppress_dismissed` | boolean (`true` \| `false`) | `true` | Whether an unattended or interactive run suppresses candidates an operator dismissed before. |
| `find_dismissal_breaker_percent` | integer (`5` to `100`) | `15` | Per-signal dismissal-rate percentage threshold (minimum 10 decisions) above which unattended `/improvement:find` demotes that `(producer, dimension)` signal from filing to report-only with a `breaker:` notice. |
| `find_stage2_lane_cap` | integer (`1` to `10`) | `3` | Maximum total number of Stage 2 owning-skill subagent dispatches per `/improvement:find` run (applies to both interactive and unattended runs), unless `--deep` or `--dimension` overrides. A value outside `1` to `10` or not an integer is malformed: that layer's value is ignored and reported. |
| `publish_posture` | `pr` \| `local` | `pr` | How `/improvement:improve` publishes its fix, in every mode. `pr`: it creates `<type>/improve-<slug>` when needed, pushes it and opens a PR. `local`: it commits on a new local branch and reports the branch and commit, and never pushes or opens a PR; on the default branch, an interactive run asks for a branch or worktree instead of creating one. Any other value is malformed: that layer's value is ignored and reported. |
| `evidence_sources` | mapping of named source declarations | `{}` | Tier 2 application-telemetry declarations, one entry per source (sub-keys below). Empty or absent means Tier 2 is an evidence gap. |
| `shared_owners` | mapping of optional role owners (`standards_sync`, `shared_ci`, `shared_packages`, `cross_repo_hub`, `governance_iac`) | `{}` | Org-agnostic capability owners used during 2+-repo cross-repo reuse and topology synthesis. Each repo value must be `<owner>/<repo>` (or `null` / empty body in YAML, `{}` in JSON, to opt out). `standards_sync` holds optional `repo` and confined relative `manifest_path` (no leading `/`, drive letter, `\\`, or `..`) and falls back to `standards_repository` in `docs/conventions/source-control.yaml` only when the role is absent (an explicit `null`, empty body, `{}`, or `repo: null` opt-out suppresses the fallback). |
| `topology_boundaries` | object with `do_not_merge` list of `{repos, reason}` | `{}` | Explicit repository boundary constraints checked during 2+-repo synthesis. Each `do_not_merge` entry requires at least two `<owner>/<repo>` values and a non-empty `reason`. Unioned across layers so personal config can only add constraints, never weaken team ones. |

`find_stage2_lane_cap` applies to both interactive and unattended runs (overridden per run by
`--deep` or `--dimension`). The run cap, size band, scope, dismissed-candidate, and
dismissal-breaker keys apply to unattended runs and resolve in the order invocation prompt, then
config, then default. `find_suppress_dismissed` applies to interactive runs too. A value outside a key's stated type or range is malformed: that layer's value
is ignored and reported. Cadence and time of day have no key: the scheduler that fires the run owns
them.

### `evidence_sources.<name>` sub-keys

| Sub-key | Required | Values | Meaning |
|---|---|---|---|
| `mcp_server` | yes | MCP server name | The server as named in the consumer's own MCP configuration. The plugin declares which server carries telemetry; it never ships, installs, or configures one, and never hardcodes a vendor. |
| `kind` | no | `metrics` \| `logs` \| `errors` \| `traces` \| `events` | What class of evidence the source yields, guiding which scan dimensions consume it. |
| `scope` | no | prose | What product surface the source covers (e.g. "production web tier"). |
| `hints` | no | prose | Where to start: key queries, dashboards, or tables worth reading first. |

At find-time every declared source is probed presence-gated: when the named MCP server is not
available in the session, that source becomes a recorded evidence-gap line for the run, never a
hard error and never a fabricated reading.

## Consumer `.gitignore`

This recursive line ignores the personal file, written out for the default home:

```gitignore
docs/conventions/**/*.local.*
```

Write the bound `<home>` in place of `docs/conventions`. `/improvement:setup` recommends this line;
no plugin writes the consumer's `.gitignore`.
