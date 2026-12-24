# Trends: CI Lane Scores and Delivery Metrics

Analyze the scores of past CI lane runs to identify patterns, improvements, and areas needing
attention, and show the team's delivery metrics beside them when the work-items plugin is enabled.
No current-session analysis; sessions themselves carry no score.

## Data source

Lane score history, written by `/session-flow:retro ci-runs`: one file per CI lane under the
`scores/lanes/` directory SKILL.md "Paths" names, `<lane>.md`, one row per run (Type `ci-run`),
machine-wide rather than this project's.

Format: `| Date | Session | Type | Workflow | Technical | Alignment | Efficiency | Errors | Overall |`

## Process

### 1. Load and parse the score history

Load every lane file. When none exists, report "No lane scores found. Run
`/session-flow:retro ci-runs` to build history." and skip to step 6.

### 2. Compute aggregate statistics

Compute them in code over the parsed rows (for example Python's `statistics` module), not by reading the table.

| Dimension | Mean | Median | Min | Max | Trend (last 10) |
|-----------|------|--------|-----|-----|-----------------|
| Workflow | | | | | improving/stable/declining |
| Technical | | | | | |
| Alignment | | | | | |
| Efficiency | | | | | |
| Errors | | | | | |
| **Overall** | | | | | |

Give each lane file its own table under a `Lane <lane>` heading, and never merge two lanes.
A dimension a quick run recorded as `N/A` is left out of that dimension's statistics.

### 3. Identify patterns

- **Strongest dimensions.** Consistently 8+, established habits
- **Weakest dimensions.** Consistently below 7, need focus
- **Volatility.** High variance suggests inconsistent application
- **Time trends.** Improving, stable, or declining over the recorded span?

### 4. Generate actionable insights

Suggest 2-3 specific focus areas for the lanes:

| # | Focus area | Evidence | Suggested action |
|---|-----------|----------|-----------------|

### 5. Notable runs

Highlight outliers: best runs (overall 9+, what made them great) and worst (overall <6, what
went wrong).

### 6. Delivery metrics

When `/work-items:measure-delivery` is among the available skills, invoke it through the Skill tool
with no arguments, so it reads its default window and bucket. Show its table and trend
lines under a `Delivery` heading, with the window, branch and deploy signal it reports and its
note that the history runs up to the last fetch. They
describe the team's delivery from the default branch's history, so keep them in their own table,
apart from the score statistics. Keep its rule of never naming a person.

When the skill is not among the available skills (the work-items plugin is not enabled), write
"Delivery metrics: not read, `/work-items:measure-delivery` is not available in this session."
under that heading. When the skill runs and stops on an error, put its error line there instead;
when it stops because `origin/HEAD` is unset, also name `--branch` as the fix the person can rerun
it with. The step is done when the `Delivery` heading holds the table, the not-read line or the error line.

### 7. Native suggestions

Before writing the reply, take SKILL.md "Before the reply: native suggestions". Resolved `on`: end
the reply as SKILL.md "Boundary" says. Resolved `off`: the reply ends with the `Delivery` heading
and names no `/insights` anywhere, with nothing in its place.

## What this action does not do

- No current-session analysis, no transcript metrics
- No collect or sweep: the session store under `D/audit-sessions/` is not read
- No memory writes or rule edits
- No skill/follow-up candidate generation

It's analytical: load data, find patterns, suggest focus areas, show delivery metrics.
