# The `code-metrics/v3` report

Every audit skill in this plugin but `audit-suppressions` (whose document is
`code-metrics/suppressions/v1`) builds one `code-metrics/v3` JSON document, prints it on stdout
under `--json`, and renders markdown from it; diagnostics go to stderr. Other tools read the
document, so its shape is stable within the `v3` schema string.

## Top level

| Field | Type | Meaning |
|---|---|---|
| `schema` | string | `code-metrics/v3` |
| `skill` | string | The producing skill, for example `audit-size` |
| `root` | object | `kind` (`repository` or `directory`) and `path`: the directory every measured path is relative to, see "Path relativity" |
| `scan_root` | string | Where the run started, relative to `root.path` (`.` when equal); never affects paths |
| `generated_at` | string | UTC timestamp, `YYYY-MM-DDTHH:MM:SSZ` |
| `status` | string | `complete` (every implied language and measure ran; a `not-applicable` row implies nothing and never withholds it), `partial` (at least one `unavailable`, `deferred`, or `partial` row; a language that skipped every file is `partial` even with no measure row, because its run row states the skip), `empty` (nothing was measured; the markdown headline reads "Measured nothing") |
| `scope` | object | `mode` (`change`, `paths`, `all`), `base` (the merge-base's short SHA under `change`, else `null`), `files` (count in scope), `unclassified` (how many of those belong to no language, so `files` minus `unclassified` is the measured count; with the catch-all `other` language enabled this is a disabled language's files, and otherwise 0), `excluded` (count dropped by scope exclusions), `exclusions` (one `{pattern, files}` per `scope.exclude` glob that matched at least one file; a file two globs match counts under both) |
| `run` | array | The "Coverage of this run" table, one row per language and measure the scope implied |
| `thresholds` | array | The references in force: `measure`, `value_key` (the `values` key the reference is applied to), `direction` (`at_or_above`, or `below` for coverage and type coverage), `reference` (number or `null`), `provenance`, `layer` (which config layer supplied it, or `bundled default`). The markdown Measures table lists rows over a reference first, furthest past it at the top, then the rest by the first entry whose `value_key` the rows carry, largest first (smallest first under `below`), and its 200-row cap names that key |
| `measures` | array | The rows, see below |
| `summary` | object | `files`, `functions`, `over_reference` (measure name to count); when clone-group rows are present, `duplicated_lines` (sum of each group's `values.lines`, one group counted once, after registry exclusions), `clone_groups`, `by_language`, and `by_directory` (see below) |
| `excluded` | array | Duplication only: clone groups dropped by a sanctioned-replication registry (intentional clones the repository declares about itself), each naming the registry path and line |
| `unavailable` | array | `language/measure` strings for every `run` row whose status is `unavailable` |
| `file_commits` | object | Size only, and only under `--commits-since`: `since` (the date as passed), `excludes` (the author-name mark left out, `[bot]`), and `rows`, one per file at or above the `file_lines` reference with `file`, `lines_non_blank` and `commits`, most commits first |
| `size_check` | object | Size only, and only under `--check`: `rule` and `layer` (the resolved `size.check` and the layer that set it), `reference` and `reference_layer` (`size.file_lines`), `base`, `failed` (how many rows fail), and `rows`, one per changed file the rule lists, with `file`, `base_file` (its name at the base), `base_lines` and `head_lines` (both by the bundled counter's non-blank rule), `kind` (`crossed` or `grew`), `fails`, and `canonical` on a generated copy (a registry cluster line and `size.copies_manifest` both name it), which never fails |
| `trend` | object | Duplication only, and only when an earlier document qualifies: see "Clone trend" |

A reader ignores keys it does not know: fields are added within the current version (the rollups
and the run row's `hint` were), never renamed or removed. A change to what an existing field means
mints a new schema identifier, and so does a renamed field. Documents of two versions are not
comparable.

A schema identifier change carries no dual-emission window. Two readers compare persisted reports,
and neither compares a pair whose `schema` values differ: `audit-duplication`'s own clone trend
("Clone trend") passes over an earlier report with another `schema`, so an identifier change resets
the trend rather than mixing versions, and `/verification:measure metrics` treats such a pair as
INCONCLUSIVE (its metrics context owns the rule).

- Claim: a new identifier needs no compatibility window, because every reader that compares persisted
  `code-metrics` reports (this plugin's clone trend and `/verification:measure metrics`) skips or
  rejects a report with another `schema`.
- Basis: the repository owner's decision on melodic-software/claude-code-plugins#3842.
  [ADR 0013](../../../docs/adr/0013-keep-storage-format-identifiers-stable-across-renames.md)
  covers only that a storage-format identifier changes through a migration with a compatibility
  window; it does not settle this case.
- Recheck: another tool, skill, or workflow starts reading a saved report, or either reader above
  starts comparing a pair whose `schema` values differ.

## Path relativity

These fields are relative to `root.path`: `measures[].file`, `measures[].instances[].file`,
`excluded[].instances[].file`, `measures[].replicas.files`, the `summary.by_directory` keys, and
`missing`.

- `root.kind` is `repository` when the run is in a git work tree (`root.path` is the work tree's top
  level) and `directory` otherwise (`root.path` is the working directory).
- A scope that names a subdirectory does not change the root.
- `scan_root` is the working directory the run started in, relative to `root.path`. It says where
  the run began and never changes a path.
- A consumer resolves a field by joining it onto `root.path`.

## Duplication rollups

`summary.by_language` maps each language to `{"groups", "duplicated_lines"}` over the surviving clone
groups, and `summary.by_directory` maps `.` and every ancestor directory of each group's first
instance (instances are sorted by path, so that is the lowest path; paths are relative to
`root.path`) to the same shape. A group counts once under every ancestor, so a parent includes
its children and directory rows cannot be summed; two identities hold instead:
`by_directory["."].duplicated_lines == summary.duplicated_lines` and the `by_language` values sum to
it. A duplication run that found or kept no group carries both as empty maps, beside its
`duplicated_lines: 0`; a document without clone-group rows and without a duplication collector run
carries neither. The markdown `## Rollup` section lists directories to `duplication.rollup_depth`
(default 2); the JSON carries every directory.

`summary.functions` counts functions, not rows: one function measured by two collectors produces two
rows and counts once. Rows are grouped by file and name, and a group counts as many functions as it
has distinct `start_line` values, or as one when no row in it reports a start line. So two `render`
methods in one file count as two, while a cyclomatic row and a Halstead row for the same function
count as one even though only the first reports where it begins. `summary.files` counts every
file a row stands for, the copies behind a `replicas` row included.

`summary.files` and `scope.files` count different populations and are not expected to agree.
`scope.files` is every file the run scanned. `summary.files` is the files the surviving rows stand
for; in a duplication document that is every file holding an instance of a surviving clone group,
which the markdown labels `Files with clones`. A clone group a registry excluded adds nothing to
`summary.files`: its files stay in `scope.files` and in `excluded[].instances`. When at least one
file holds nothing but excluded groups, the markdown's exclusion line says how many, so a total
exclusion (`Files with clones: 0` beside a non-zero scope count) explains itself. That count is
also `summary.files_excluded_only`, present only when it is greater than zero. It does not add
those files to `summary.files`. The two counts were deliberately kept apart rather than made
equal: folding excluded files into `summary.files` would make it describe the scanned population
a second time and stop saying where duplication remains.

The markdown rendering joins the rows the same way the count does: one line per function with
every collector's values, a row with no start line joining the one function of its name in the
file, and never two rows whose values disagree. The JSON keeps one row per collector, because each
row names the tool that produced it.

## Clone trend

`audit-duplication` compares this run with the newest earlier document in the persisted-report
directory (one directory per project) that qualifies. It reads that directory before keeping its
own document. A markdown run keeps its document; a `--json` run keeps it only with `--keep`.

An earlier file is treated as untrusted input and passed over, for the next older one, unless all
of these hold:

- it is a regular file (not a link, FIFO or device) of at most 5 MB holding one JSON object;
- `generated_at` is a one-line `YYYY-MM-DDTHH:MM:SSZ` string;
- `schema` equals this run's (`code-metrics/v3`);
- `scope` is an object whose `mode` matches this run's;
- it measured something: `status` is not `empty` and `summary` is an object carrying
  `duplicated_lines`;
- `summary.clone_groups` and every `instances[].start_line` are integers from 0 to 10^9, and every
  `instances[].file` is a one-line string.

When one qualifies, the document gains `trend`:

| Field | Meaning |
|---|---|
| `clone_groups` | This run's class count |
| `previous_clone_groups` | The earlier document's class count |
| `delta` | This run minus the earlier |
| `previous_generated_at` | The earlier document's timestamp |
| `previous_document` | The earlier file's path, for a person; a consumer reads the two lists below instead of opening it |
| `new_classes` | Each class of this run with no counterpart in the earlier document |
| `grown_classes` | Each class of this run whose counterpart had fewer copies |

A class's counterpart is any earlier class sharing one of its instances (same `file` and
`start_line`); with several, the one with the most copies counts. Each list entry is `file` and
`start_line` (the class's first instance by path), `copies` (its instance count), `lines`
(`values.lines`, or `null`), and, in `grown_classes`, `previous_copies`. A class with as many
copies as its counterpart, or fewer, is in neither list. The markdown ends with one line:
`Clone trend: <n> clone class(es) now, <m> in the previous run (<timestamp>), delta <signed
difference>; <a> class(es) new since then, <b> with more copies.` With no qualifying document, or
when this run measured nothing, neither appears.

The copy count of one class is `len(measures[].instances)`. Two runs compare only when they used
one detector version and a comparable scope; a `paths` run over different paths still matches on
mode, so read its delta with the scope line beside it.

## Sanctioned replication

When the resolved `scope.registries` names a registry (one path-within-plugin per line), the
per-file and per-function rows for every copy of a listed file that carry the same function, line
range, collector, language, and values collapse into one row: the first by path, with the label
`replicated` and a `replicas` object (`count`, the files the row stands for including itself;
`registry`; `line`; `path`, the registry line's text; `files`). Rows whose values differ are
different files whatever the registry says, and all of them stay. Clone-group rows are
`audit-duplication`'s own pass and go to `excluded[]` instead.

## `run[]` rows

`language`, `measure`, `collector` (the tool and version that produced the rows, or `null`), `status`
(`ok`, `partial`, `unavailable`, `not-applicable`, `deferred`), `reason` (`null` only when `ok` and
the collector said nothing; an `ok` row whose collector wrote to stderr while succeeding carries
that text, such as mypy's `mypy reported 386 errors (349 missing stubs)`), `hint` (the first
install hint a failed probe produced for the row, or `null`; it is kept apart from the prose
reason so a renderer can print it once without parsing it back out). A run whose scope holds no
measurable file carries one row `*/*` with status `not-applicable` and a reason that opens with
`no measurable files in scope` and, under `change`, says why: the branch is at its merge-base with
a clean working tree (naming the ref and the `--all` alternative), or the
changed files belong to no language. The language `other` (every text file outside the languages)
has `file_lines` rows only; each other measure carries a `not-applicable` row for it.

`partial` means the row produced measurements for some of what it implied and not the rest, which
`audit-coverage` emits when an artifact covers only some of a language's scope files, and again when it
left a function unjoined, naming those functions in the reason, and which `audit-duplication` emits
when a `duplication.max_size` or `duplication.max_lines` cap left files out of the clone scan,
naming the count and the largest skipped file in the reason. It counts as having produced rows, so
such a run is `partial` rather than `empty`, and it withholds `complete`, so a document can never
read as complete while one of its own rows says `N of M`.

A coverage row whose reason carries that `N of M scope files` count also carries `missing`, an
additive key holding every scope file of the language that no artifact mentions, relative to `root.path` and
sorted; the reason names the first five and counts the rest (`; missing: a, b, c, d, e, +N more in
the JSON`). The key is absent on an `ok` row, on a row that found no artifact at all (its reason
lists the paths searched instead), and on the language's `crap` row, which repeats the coverage reason
verbatim when coverage is what it lacks.

## `measures[]` rows

Common fields: `file`, `function` (`null` for a per-file row), `language`, `values` (measure name to
number or `null`), `collector`, `labels` (strings such as `comment-agnostic`, `start-line-only`,
`file-level`, `replicated`, `language-total`, `partial`), `over_reference` (the measures whose
reference the row is at or beyond), and `replicas` on a collapsed row only (see "Sanctioned
replication"). Granularity by skill:

| Skill | One row per | Extra fields |
|---|---|---|
| `audit-size` | file | none; in `iso-8.2.115` mode one row per function with `start_line`, `end_line` |
| `audit-complexity` | function (`start_line`, `end_line` when the collector reports them) | none |
| `audit-coverage` | function | `cov_source` (`artifact-region`, `line-range`, `statement-ratio`, or `ambiguous`), `hit` (the artifact's function-hit flag or `null`), `reason` (why the join was refused; present only on an `ambiguous` row) |
| `audit-duplication` | clone group | `instances[]` (`file`, `start_line`, `end_line`) replaces `file` and `function` |
| `audit-type-debt` | file | one row per scope file the tool listed (`function` is `null`) plus one language row per language with `file` `null` and the label `language-total`. The Python language row sums its file rows, so a change-scoped run reports the scope's own coverage, and it also carries `partial` (beside the run row's `partial` status) when the language held files out; when no listed module matched a scope file it is mypy's own Total and no file row is emitted. A TypeScript file row carries `any_count` alone (the occurrences `type-coverage --detail` listed for that file; the CLI gives no per-file denominator) with the other three values `null`, and the language row carries all four |

A value the collector did not produce is `null`, never `0`.

A Go cover profile is the one artifact that gives no line table. Its blocks are statement counts
over line ranges and never say which lines hold the statements, so a file it covers takes
`coverage_pct` from the statement ratio, which is the number `go tool cover -func` prints, carries
`cov_source: statement-ratio` to say so, and reports `lines_executable` and `lines_hit` as `null`:
those two count lines, and the artifact counted something else.

That ratio is the file's exact native measure, so it outranks a line table for the same file: an
lcov or Cobertura artifact naming a `.go` file the profile also covers does not take
`coverage_pct` from it, and the line counts stay `null` there too, because a line ratio printed
beside a statement percentage reads as the two counts behind it and is a different measure. Both
formats still appear in the language's `collector`, so nothing about the merge is hidden. A file no
statement-weighted artifact covers reports `cov_source: artifact-region` and its own line counts.

A Go function row reports `coverage_pct` and `crap` as `null`, because the profile names no
functions and attributing the file's ratio to each of them would be a number the artifact never
gave. Its `lines_executable` and `lines_hit` are `null` for the same reason, distinct from the `0`
a line-measuring artifact earns when it covers the file and carries no executable line in that
function's range.

## Exit codes

| Code | Meaning |
|---|---|
| 0 | The document was produced, including an `empty` run |
| 1 | `audit-size.sh --check` only: a changed file failed the resolved `size.check` rule |
| 2 | Usage error, including an explicitly named path, artifact, or registry that does not exist, or a missing Python 3.9 |
| 3 | A resolved collector ran and produced no parseable output; the document is still produced and the failure is in `run[]` (under `audit-size.sh --check` with a rule other than `report`, exit 2 instead) |

An adapter's own `collect` exits 4 when its tool resolved but cannot run in this repository at
all (ESLint reporting that it found no configuration for the files). That is not a run failure:
the entry script exits 0, and the language's run row reads `unavailable` with the tool's own reason.

## The reference semantics

A reference is a value to count against, never a bar. `over_reference` counts values at or above
the reference for most measures and below it for coverage and type coverage; a `null` reference
counts nothing. No finding, severity, or exit code follows from a count, except under
`audit-size.sh --check` with `size.check` set to a rule other than `report`.
