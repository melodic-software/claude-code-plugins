# Limits: API rate-limit margins and stop floor

- **Key:** `api` (default: schema)

GitHub API margins per pool (`github-token`, `lanes-app`, `graphql`, `owner-token`,
`content-creation`), each a share of the header's limit: `plan` by what the window has used;
`read-floor`, `writer-pause`, `breaker` and `stop-floor` by the header's remaining;
`content-creation` adds `per-minute` and `per-hour`. Their defaults live in
`.github/actions/log-api-budget/rate-limits.json`, the only copy, which every merge hold list
floors so a change to a default waits for a person.

The rate guard (`.github/actions/log-api-budget/rate-guard.mjs`, `classify`) reads `read-floor` to
warn once while calls continue, and stops on the header's remaining and GitHub's refusals: at a
remaining of 0, or at or under `stop-floor` of the header's limit, it sends no further call to that
pool before the header's reset, records the stop in the job's stop file, and holds the step under
`API_BUDGET_HOLD`, else fails it. A response with no readable limit, remaining or future reset
never stops on `stop-floor`.

See [limits-api-pacing-and-deferral.md](limits-api-pacing-and-deferral.md) for `pace`,
`start-gate`, `defer-project`, and `sweep-hold`.
