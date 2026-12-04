# ci-health: CI-health probe recipe (Tier 0, evidence rungs 2 and 3)

Mechanical, reproducible CI-health analysis run by a zero-dependency, read-only Stage 1 script
(`<plugin-root>/skills/find/scripts/ci-health.mjs`). It emits a `candidate-handoff/v1` JSON
envelope covering both static workflow/container checks (rung 3) and GitHub Actions run history
(rung 2), with citations such as
`ci: 23% failure ratio (9/40 completed runs) over 4 bounded created windows (2026-07-01..2026-07-28) via gh - rung 2`.

**Portability scope.** The CI-health dimension is neutral, while run-history queries target the
GitHub Actions REST API via `gh`. Static container and workflow checks run offline on any checkout.
On a repository hosted on a non-GitHub forge (GitLab, Gitea, Azure DevOps, ...), `ci-health.mjs`
records a `non-github-forge` entry in `gaps[]` and never guesses another forge's API.

Owner/repo for every forge call comes from the target repository's remote
(`git -C <target-root> remote get-url origin`, or the first configured remote), never from the
session's working directory (resolved per `SKILL.md` "Repositories").

## Step 0: run Stage 1

Run the deterministic Stage 1 script against the target root:

```bash
node "<plugin-root>/skills/find/scripts/ci-health.mjs" --repo "<target-root>" --json --unattended
```

Flags:

- `--repo <path>`: target repository read root (default `.`).
- `--json`: emit one `candidate-handoff/v1` envelope on stdout.
- `--unattended`: strictly non-interactive; every missing prerequisite becomes a `gaps[]` entry and
  the script exits `0`.
- `--window-days <n>` (default `28`) and `--bucket-days <n>` (default `7`): bounded UTC `created`
  date windows (`YYYY-MM-DD..YYYY-MM-DD`) computed in JavaScript date math with no shell `date`
  dialect calls.
- `--now <iso>`: deterministic UTC clock override for reproducible tests.

Omit `--json` for a concise human-readable summary. The script is strictly read-only and never
writes files inside the target repository.

## What Stage 1 checks

1. **Static workflow and container checks (offline, evidence rung 3):**
   - **Unpinned action and container tags:** floating branch/tag refs (`@main`, `@master`, `@HEAD`,
     `@latest`, `@dev`, `@next`) in `.github/workflows/*.{yml,yaml}`, `docker://` steps without a
     pinned tag/digest, and `:latest` or untagged images in `container:`/`services:`,
     `Dockerfile*`/`Containerfile*`, and `compose*.y*ml`.
   - **Redundant doc-only workflow triggers:** non-doc workflows triggering on `push` or
     `pull_request` without `paths` or `paths-ignore` in a repository that carries markdown/docs.
   - **Cache-key and cache-miss signals:** `actions/cache` steps with static keys lacking
     `hashFiles(...)` or expressions, duplicate `restore-keys`, or language setup steps omitting
     dependency caching when lockfiles exist.
2. **GitHub Actions run history via `gh` (evidence rung 2):**
   - **Never uses `/timing`:** every duration comes from `updated_at - run_started_at` (never
     `created_at`, which includes queue time).
     - **Pointer**: when checking the endpoint's status, fetch
       [Get workflow run usage](https://docs.github.com/en/rest/actions/workflow-runs#get-workflow-run-usage)
       live.
   - **Bounded `created` date windows:** queries `repos/{owner}/{repo}/actions/runs?created=<start>..<end>&exclude_pull_requests=true&per_page=100`
     for every window and page up to a shallow per-window page cap in one concurrent round; if a window's `total_count` exceeds
     the cap, `ci-health.mjs` records a `window-truncated` gap rather than walking history
     unboundedly.
     - **Pointer**: for the per-search result cap, filters, and `per_page` limit, read
       [List workflow runs for a repository](https://docs.github.com/en/rest/actions/workflow-runs#list-workflow-runs-for-a-repository).
   - **Metrics from completed runs:** failure ratio (`conclusion == "failure"` or `"timed_out"`),
     unchanged-SHA retry rate (`run_attempt > 1` and same-SHA reruns, surfacing flakiness masked by
     humans re-running until green), and per-window median duration trend (`updated_at - run_started_at`).
     - **Pointer**: for what each field records, read the response schema of
       [Get a workflow run](https://docs.github.com/en/rest/actions/workflow-runs#get-a-workflow-run).
     - **As of**: 2026-11-03
     - **Recheck trigger**: that schema renames or drops `run_attempt`, `run_started_at`, or
       `created_at`.

## Access fallback and Stage 2 follow-up

`ci-health.mjs` probes `gh` (`gh --version`, `gh auth status`) automatically and records structured
gaps (`not-a-repository`, `remote-missing`, `non-github-forge`, `tool-missing`, `auth-missing`,
`forge-query-failed`, `no-ci-runs`) when forge history cannot be read.

In an interactive session where `gh` is unavailable or unauthenticated, check whether GitHub MCP
`actions_*` tools (`actions_list`, `actions_get`, `get_job_logs`) are attached before ranking
without run history:

- On the MCP path, read the most recent page(s) only, cite the covered span verbatim ("last N runs,
  `<oldest>..<newest>`"), and record uncovered windows as a gap. Use `get_job_logs` in Stage 2 only
  when a candidate needs failure-cause specifics.
- In a cloud session, read live which GitHub tools and `gh` paths are available rather than assuming
  proxy coverage.
  - **Pointer:** [cloud environments: work with GitHub issues and pull requests](https://code.claude.com/docs/en/cloud-environments#work-with-github-issues-and-pull-requests)
    and [cloud environments: GitHub proxy](https://code.claude.com/docs/en/cloud-environments#github-proxy).
  - **Pointer**: for the filters `actions_list` takes and the options `get_job_logs` offers, fetch
    [GitHub MCP Server: Tools](https://github.com/github/github-mcp-server#tools) live.

## Zero runs or missing CI: a branch, not an error

When `ci-health.mjs` returns `status: "gap"` or `no-ci-runs` in `gaps[]`, carry the gap into the
report rather than fabricating healthy CI. Where the target holds code to build or test, propose
an instrument-first candidate per `ranking.md` to add a baseline CI workflow so future runs can
rank on failure ratios and durations.

## Citation shape

Carry each emitted candidate's `evidence`, `locations`, `rung`, and `confidence` into ranking, and
report every entry in `gaps[]` verbatim so partial coverage is never hidden.
