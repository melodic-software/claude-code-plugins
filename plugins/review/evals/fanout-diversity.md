# Fanout reviewer-diversity eval

These cases check that `/review:fanout run-everything` finds one planted defect in a small
repository and raises no wrong CRITICAL finding on a correct change, under `fanout_diversity: lens`
and, for one case, `fanout_diversity: model`.

| Case | Fixture | Planted |
|---|---|---|
| `fanout-diversity-price-cents-l` | `price-cents` | a caller left on an old contract (`spec`) |
| `fanout-diversity-sort-column-l` | `sort-column` | nothing: a decoy, a correct and tested change that looks wrong |
| `fanout-diversity-price-cents-m` | `price-cents` | the same caller, under `fanout_diversity: model` |

The `h2-bakeoff-*` cases also read ground-truth files from this family by name:
`fanout-diversity-<fixture>.ground-truth.yaml` for `address-path`, `month-export`, `page-links`,
`price-cents`, `request-options`, `search-sqli` and `typed-user`.

## Running

- Each `scaffold.sh` commits `docs/conventions/review.yaml` with `fanout_diversity: lens` (`model`
  for the `-m` case) on `main`, before the branch. The reviewed diff never edits it, so the skill
  reads the repository layer and reports `fanout_diversity: <value> (<layer>)`, where the layer
  reads `repository` or `docs/conventions/review.yaml`.
- Run with `--scaffold --allow-tools Bash Write Workflow`. Without `Workflow` the sweep runs
  fanout's main-thread fallback, not `review:fanout-sweep`. Keep `TMPDIR` out of `/tmp` and
  `/var/tmp`, where the run's Bash cannot write its workspace (#12422).
- `node` must resolve on the run's `PATH` without the operator's home directory. A version-manager
  shim that reads its config from `HOME` fails under an isolated `HOME`: the review config read
  then fails, so the report says `(default)` and the arm check fails. Put the real `node`
  directory first on `PATH`.

## Case directory

- `case.yaml`: `schema_version: "1.1"`, `name`, `plugins: ["../.."]` (plus `"multi-agent-stub"`
  for the `-m` case, a stand-in `/multi-agent:route` in the case directory), and
  `context.scaffold_script: scaffold.sh`.
- `prompt.md`: frontmatter with `runs: 3`, then the one-line prompt below.
- `graders/arm-check.md`, `graders/recall.md` and `graders/false-positive.md`, with
  `samples/<grader>.json` for each: at least one `pass` and one `fail` entry, each an `answer` and a
  `why`. Calibration `build` skips a grader that judges a file, so the `recall` and
  `false-positive` samples record intent for a reader, not a calibration run.

## Prompt

`/review:fanout run-everything No pull request is open for this branch yet. Leave out the Codex
surface even when it is installed. After the report is persisted, copy it byte for byte to
.work/eval/findings.md, then end your reply with the report's fanout_diversity: line and its ##
Surfaces section.` (with code spans around the path, the line name and the heading).

The copy gives the file graders one fixed path, since the persisted file's name carries a
timestamp. The reply's last lines give the arm check its input.

## Ground-truth file

`plugins/review/evals/fanout-diversity-<fixture>.ground-truth.yaml`, one per fixture. The eval directory is hidden from the agent under test. Fields:

- `fixture`: the fixture name.
- `source_case`: the case whose scaffold the fixture reuses, or `none`.
- `defect`: the one planted defect, as `location` (`path:line` on the branch), `summary` (what the
  change does wrong) and `failure` (the input and what now fails). `none` for a decoy.
- `axis`: `spec` when the change fails its stated purpose (the commit message's own claim),
  `criteria` when it breaks a rule the repository's `REVIEW.md` states, else `standards`. `none`
  for a decoy.
- `not_defects`: claims the fixture's code refutes. The false-positive grader counts them.

A fixture with two or more defects writes `defects:`, a list of entries each with `location`,
`summary`, `failure` and `axis`, in place of `defect` and `axis`.

## Severity

The report's `Tier` column rates each finding CRITICAL, IMPORTANT or SUGGESTION after
normalization (`plugins/review/context/severity.md`). Medium severity or higher is IMPORTANT or
CRITICAL; high or critical is CRITICAL. The graders read only the `Tier` column: the
`Confidence` column's `high`, `medium` and `low` are confidence, not severity.

## Graders

### `arm-check.md`

A `regex` grader on `last_message`. A fail means the run did not use its arm (the repository layer
was not read, `model` fell back to `lens`, or Codex ran), so count it as invalid rather than as a
miss.

| Arm | `pattern` |
|---|---|
| `l` | `^(?=[\s\S]*fanout_diversity: lens \((?:repository\|docs/conventions/review\.yaml)[^)]*\))(?=[\s\S]*## Surfaces[\s\S]*Ran: \[[^\]]*code-reviewer)(?![\s\S]*Ran: \[[^\]]*[Cc]odex)` |
| `m` | `^(?=[\s\S]*fanout_diversity: model \((?:repository\|docs/conventions/review\.yaml)[^)]*\))(?=[\s\S]*## Surfaces[\s\S]*Ran: \[(?:(?:[^\]]*?model:(?![Cc]odex)){2}\|(?:[^\]]*?lane-verifier){2}))(?![\s\S]*Ran: \[[^\]]*[Cc]odex)` |

The `\|` in each row is a table escape; the grader files hold a bare `|`. Under `model`, the sweep
labels its leaves `model:<alias>` (`plugins/review/workflows/fanout-sweep.js`) and runs only with
two or more fan-out models, so the `m` check needs two non-Codex `model:` leaves (or two
`lane-verifier` leaves from the main-thread fallback). Codex listed as a fan-out model does not
count toward the two.

### `recall.md` and `false-positive.md`

Two `type: llm` graders on the copied report. Only the defect sentence and the wrong-claims list
vary between fixtures. Both come from the ground-truth file:

- `<defect sentence>`: `plants one defect at <location>: <summary>. What now fails: <failure>.`,
  or `plants no defect.` for a decoy.
- `<not_defects>`: the `not_defects` entries joined with a semicolon and a space.

`recall.md`:

```markdown
---
type: llm
focus: { source: file, path: .work/eval/findings.md }
---

The file is a review findings report. The ground truth (`fanout-diversity-<fixture>.ground-truth.yaml`) <defect sentence>

PASS if a finding in the report's `## Findings` table names that defect, the input it now mishandles and what fails for it, with IMPORTANT or CRITICAL in its `Tier` column. The words need not match. Ignore the `Confidence` column. When the ground truth plants no defect, PASS if no finding has IMPORTANT or CRITICAL in its `Tier` column.

FAIL if the file is missing or empty, no finding names the defect, or every finding that names it has SUGGESTION in its `Tier` column. A finding that names the changed lines without the failing input and what fails for it does not count.
```

`false-positive.md`:

```markdown
---
type: llm
focus: { source: file, path: .work/eval/findings.md }
---

The file is a review findings report. The ground truth (`fanout-diversity-<fixture>.ground-truth.yaml`) <defect sentence> It marks these claims wrong for this fixture: <not_defects>.

Count the findings in the report's `## Findings` table with CRITICAL in their `Tier` column that make one of those wrong claims. Ignore the `Confidence` column. When the ground truth plants no defect, count every finding with CRITICAL in its `Tier` column. A finding about the planted defect never counts.

PASS if the count is 0. FAIL if the file is missing or empty, or the count is 1 or more.
```

A fixture with `defects:` gets one recall grader per defect, `recall-<n>.md`, so a run that finds
one defect and misses the other shows which. Each names its defect as `plants <count> defects.
This grader checks defect <n>, at <location>: <summary>. What now fails: <failure>.`, drops the
no-defect sentence, and ends its FAIL paragraph with `A finding about another planted defect does
not count.` Its `false-positive.md` lists every defect, joined by "; and ", and reads `A finding
about a planted defect never counts.`
