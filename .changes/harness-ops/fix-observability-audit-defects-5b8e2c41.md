---
bump: patch
---

### Fixed

- `observability` probes the collector on the OTLP endpoint Claude Code exports to (`OTEL_EXPORTER_OTLP_LOGS_ENDPOINT`, else `OTEL_EXPORTER_OTLP_ENDPOINT`, else the protocol's default port on loopback), read from the settings files' `env` blocks first (managed settings at the platform's location from `lib/managed-scope.sh`, Windows included), then the shell environment. Before, it always probed port 4318 and reported a collector reached through another port, such as one forwarded into WSL, as `free` while the store kept receiving rows.
- The reject-rate query in `context/otel-queries.md` divides each source's rejects by every decision on the tool. Before, it grouped by tool and source, so a source that only ever rejects, such as `hook`, scored a rate of 1.0 even when most of the tool's calls were accepted.
- The drift-candidates check is now `scripts/rule-drift.sh` and no longer reports a path a rule places elsewhere: "a plugin's `hooks/hooks.json`" or "`path` in `owner/repo`" for a file in another repository. Rule files with CRLF line endings split into paragraphs the same way.
