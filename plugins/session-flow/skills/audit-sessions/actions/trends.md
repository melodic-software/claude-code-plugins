# Trends: Cross-Session Performance Analysis

Analyze historical session health scores to identify patterns, improvements, and areas needing
attention, and show the team's delivery metrics beside them when the work-items plugin is enabled.
No current-session analysis; purely retrospective across sessions.

## Data source

Score history persisted by `/session-flow:retro` session and quick modes: the score history file
SKILL.md "Paths" names, `<project-slug>.md`.

Format: `| Date | Session | Type | Workflow | Technical | Alignment | Efficiency | Errors | Overall |`

Lane score history, written by `/session-flow:retro ci-runs`: one file per CI lane under the
`scores/lanes/` directory SKILL.md "Paths" names, `<lane>.md`, in the same format, one row per run
(Type `ci-run`). It is machine-wide, not this project's.

## Process

### 1. Load and parse the score history

Load the project's file and every lane file. When neither exists, report "No historical scores
found. Run `/session-flow:retro session` to build history." and skip to step 6.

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

Give each lane file the same table under its own `Lane <lane>` heading, after the project's, and
never merge lane rows into the project's statistics: a lane's runs are not this project's sessions.
A dimension a quick run recorded as `N/A` is left out of that dimension's statistics.

### 3. Identify patterns

- **Strongest dimensions.** Consistently 8+, established habits
- **Weakest dimensions.** Consistently below 7, need focus
- **Volatility.** High variance suggests inconsistent application
- **Session type correlation.** Do scores vary by session type?
- **Time trends.** Improving, stable, or declining over the recorded span?

### 4. Generate actionable insights

Suggest 2-3 specific focus areas for the next session:

| # | Focus area | Evidence | Suggested action |
|---|-----------|----------|-----------------|

### 5. Notable sessions

Highlight outliers: best sessions (overall 9+, what made them great) and worst (overall <6, what
went wrong).

### 6. Delivery metrics

When `/work-items:measure-delivery` is among the available skills, invoke it through the Skill tool
with no arguments, so it reads its default window and bucket. Show its table and trend
lines under a `Delivery` heading, with the window, branch and deploy signal it reports and its
note that the history runs up to the last fetch. They
describe the team's delivery from the default branch's history, so keep them in their own table,
apart from the session score statistics. Keep its rule of never naming a person.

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
