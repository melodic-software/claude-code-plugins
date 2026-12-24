# Application portfolio

Generated on 2026-12-24 from current repository plus reference graph. Remote facts: not used.

Last touched is the local HEAD of each checkout unless a remote fact says
otherwise, so a stale checkout reports a stale date. `unknown` means no probe
could derive the value.

`Runtime` and `Dependencies` are runtime scope, what the repository runs on.
`Tooling` and the development-scope dependencies below the table are what it
is built with.

| Repository | Owner | Target framework | Runtime | Dependencies | Tooling | Last touched |
|---|---|---|---|---|---|---|
| claude-code-plugins | melodic-software | >=3.12 | python | (none) | node | 2026-12-24T12:42:30-05:00 |

## Development-scope dependencies

Truncated to ten per repository; the record carries the full list.

- claude-code-plugins: `@biomejs/biome`, `@playwright/cli`, `@playwright/mcp`, `@types/node`, `attrs`, `certifi`, `charset-normalizer`, `check-jsonschema`, `click`, `execnet` (+15)

## Evidence

| Repository | Fact | Source |
|---|---|---|
| claude-code-plugins | owner | origin remote URL |
| claude-code-plugins | runtime | python: pyproject.toml |
| claude-code-plugins | tooling | node: package.json (development scope) |
| claude-code-plugins | target_framework | pyproject.toml (requires-python) |
| claude-code-plugins | dependencies | pyproject.toml |
| claude-code-plugins | dev_dependencies | package.json (devDependencies), .github/requirements-ci.txt (development scope), .github/requirements-pyright.txt (development scope), .github/requirements-relock.txt (development scope), .github/requirements-windows-hook-tools.txt (development scope) |
| claude-code-plugins | last_touched | git log -1 --format=%cI (local HEAD) |
