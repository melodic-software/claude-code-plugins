# hotspots: plain-git churn×complexity recipe (Tier 0, evidence rung 2)

Mechanical, reproducible hotspot scoring run by a zero-dependency, read-only Stage 1 script
(`<plugin-root>/skills/find/scripts/hotspots.mjs`). Output: a ranked set of churn×complexity
hotspot files, each carrying an evidence citation in the shape the candidate table expects, e.g.
`hotspot: 14 commits/90d × indent 412 (1,038 LOC) - rung 2`.

The method (Tornhill's hotspot analysis, productized as CodeScene) combines two orthogonal
per-file signals: **change frequency** (how often the file appears in commits over a window,
mined from `git log`) and **complexity**. CodeScene's canonical mechanical complexity metric is
**indentation-based complexity**: logical indentations counted with blank lines stripped, chosen
because it is fast, automated, and language-neutral. This recipe uses that proxy and
records LOC alongside it.

## Step 0: anchor the target and run Stage 1

Every `git` call runs against the target repository's root (resolved per SKILL.md "Repositories")
via `--repo <target-root>`, so evidence never silently comes from the invoking repository.

Run the deterministic Stage 1 script:

```bash
node "<plugin-root>/skills/find/scripts/hotspots.mjs" --repo "<target-root>" --json
```

Pass any active `userConfig` values surfaced in `SKILL.md` (`churn_window`, `churn_exclude_defaults`,
`churn_exclude`) via `--user-config '<json>'` so `hotspots.mjs` resolves them through the config
cascade below team and personal YAML layers (`default` -> `userConfig` -> `team` -> `personal`):

- **Shell quoting rule:** put every `--user-config`, `--since`, `--exclude`, and `--exclude-author`
  value inside **single quotes (`'...'`), never double quotes**, so the shell cannot expand `$(...)`,
  backticks, or variables before `hotspots.mjs` validates the input; skip any value containing a
  single quote (`'`) or newline and record it as a config gap.
- `--user-config '<json>'`: JSON object holding configured `userConfig` values (e.g.
  `'{"churn_window":"60 days ago","churn_exclude_defaults":false}'`).
- `--since '<window>'`: explicit per-run override above all config layers (default `90 days ago`,
  validated against `^[A-Za-z0-9 .:,/+-]+$` and never starting with `-`).
- `--exclude '<ere>'` (repeatable): adds POSIX ERE exclusion patterns (including manifest-implied
  exclusions from Step 2 below) alongside config-cascade `churn_exclude`.
- `--no-exclude-defaults` / `--exclude-defaults`: explicit per-run override of `.gitattributes`
  mechanical exclusions.
- `--exclude-author '<pattern>'` (repeatable): adds case-insensitive regexes matched against commit
  author names (`%an`) on top of the generic bot-author defaults (`\[bot\]$`, `noreply`,
  `renovate`, `dependabot`, `github-actions`). Pass `--all-authors` to disable those defaults.
- `--no-config`: ignores `<home>/improvement.yaml` and `<home>/improvement.local.yaml`.
- `--no-renames`: passes `--no-renames` to `git log`.

Omit `--json` for a concise human-readable summary. The script is strictly read-only and never
writes files inside the target repository.

## Step 1: read the history-depth gate and JSON output

`hotspots.mjs --json` performs the shallow-clone and history-depth gate mechanically before
counting commits and emits:

- `status`: `"ok"` or `"gap"`
- `window` / `window_clamped` / `shallow` / `oldest_commit_date`
- `median_churn` / `median_indent`
- `hotspots[]`: top-quadrant (`high-churn-high-complexity`) rows ranked by `commits * indent`
  descending, each with `{ path, commits, loc, indent, quadrant }`
- `rows[]`: all surviving top-N files evaluated for the medians, each with its `quadrant`
- `gaps[]`: structured `gap:` lines to carry straight into the report

Handle the gate verdicts:

- **`shallow: true`** (`status: "gap"`): do not fabricate churn rankings. Carry the emitted `gap:`
  line into the report (format: `unattended.md`), and when repo-history evidence matters for this
  run, propose an instrument-first candidate per `ranking.md` ("unshallow the clone so future runs
  can rank on churn").
- **`window_clamped: true`**: the oldest reachable commit is newer than the requested window.
  - When `status: "gap"`, the covered span is too short to be meaningful; carry the `gap:` line
    and let churn sit this run out.
  - When `status: "ok"`, the script shrank `window` to the actual span (e.g. `38d`) and recorded a
    clamping gap in `gaps[]`. Cite the clamped window explicitly in every hotspot citation
    (`12 commits/38d`, never presented as a 90-day count).
- **`shallow: false` and `window_clamped: false`** (`status: "ok"`): proceed with `hotspots[]`.

## Step 2: exclusions (resolved from the repository, cascade-overridable)

Raw churn is dominated by mechanical files and release bots that say nothing about improvement
value: bot commits, lockfiles, generated or minified output, snapshots, vendored trees. The plugin
ships no ecosystem-specific filename list. `hotspots.mjs` filters commits and paths from three
sources:

1. **Bot-author defaults:** excludes commits whose author name (`%an`) matches `\[bot\]$`,
   `noreply`, `renovate`, `dependabot`, or `github-actions` (case-insensitive), plus any
   `--exclude-author` patterns; `--all-authors` disables the defaults.
2. **Declared patterns:** `churn_exclude`, unioned across the config cascade (`userConfig`, team
   `<home>/improvement.yaml`, and gitignored personal `<home>/improvement.local.yaml`), plus CLI
   `--exclude` patterns. Key contract: `../../../reference/config.md`. Malformed entries are
   skipped and reported in `gaps[]`.
3. **Repository-native mechanical attributes and manifest-implied files**, unless
   `churn_exclude_defaults` is `false`: `hotspots.mjs` queries `git check-attr` for
   `linguist-generated`, `linguist-vendored`, and `export-ignore` across all `.gitattributes` files
   in the target repository. Before invoking `hotspots.mjs`, also inspect the target repository's
   build and manifest files via
   [`reference/ecosystem-resolution.md`](../../../reference/ecosystem-resolution.md) for lockfiles,
   generated or minified output, snapshots, and vendored trees not already marked in
   `.gitattributes`, turn each into a repo-relative POSIX ERE anchored with `(^|/)` and `$` (file) or
   `/` (directory), and pass them via single-quoted `--exclude '<ere>'` flags (naming the manifest
   file each came from if cited or drafted during `/improvement:setup apply`).

All config layers absent is a valid state. When `churn_exclude_defaults` is `true` and `.gitattributes`
resolves no mechanical exclusions, `hotspots.mjs` emits a `gap:` line in `gaps[]` naming the
unresolved mechanical exclusions so the user can declare `churn_exclude` or run
`/improvement:setup apply`.

## Step 3: indentation complexity proxy and quadrant ranking

For each surviving top-churn text file (deleted and binary files are skipped), `hotspots.mjs`
expands tabs to 4 spaces, skips blank lines, counts leading whitespace in 4-space logical units
(`indent`), and records non-blank `loc` alongside it.

Comment lines are included in the count this proxy produces (full comment stripping is
language-specific); note that coarseness when two candidates are close, and prefer an installed
analyzer's complexity numbers when the repo's own toolchain provides one (presence-gated, cited as
such).

`hotspots.mjs` classifies surviving rows against the lower medians (`median_churn`, `median_indent`):

| Quadrant | `quadrant` value | Reading | Action |
|---|---|---|---|
| High churn × high complexity | `high-churn-high-complexity` | The hotspot quadrant (`hotspots[]`) | Candidate material: rank by `commits * indent`, descending |
| High churn × low complexity | `high-churn-low-complexity` | Mechanical or process churn (`rows[]`) | Not a refactoring candidate; may seed an automation/process candidate instead |
| Low churn × high complexity | `low-churn-high-complexity` | Complex but stable (`rows[]`) | Deliberately left alone, per the method's own doctrine |
| Low churn × low complexity | `low-churn-low-complexity` | Quiet (`rows[]`) | Ignore |

Each hotspot becomes a candidate with citation
`hotspot: <commits> commits/<window> × indent <indent> (<loc> LOC) - rung 2` and confidence per
`ranking.md`'s rung mapping.

## Caveats (carry these into the candidate, not just the footnotes)

Hotspot ranking is probabilistic, not deterministic. Present hotspots as evidence-cited
*candidates*, never verdicts; the interview/pipeline stage validates:

- **Refactoring churn inflates scores without indicating debt.** A file recently cleaned up
  ranks high precisely because it was just improved. Check recent commit subjects before
  proposing.
- **Healthy churn** (tests, active feature work) must be distinguished from rework; the
  candidate statement should say which the evidence suggests.
- **File-level aggregation masks statement-level dynamics.** A huge file with one hot function
  ranks the same as a uniformly-churning one.
- **Rename handling changes counts.** Pass `--no-renames` when you need raw path-string counts,
  and say which you used in the citation when it materially changes a ranking.
