# Reach other vendors' CLIs through one external-agents plugin and its PATH command

Sessions and `/review:council` previously reached Codex via `codex@openai-codex`, whose hooks ran
in every session and forced council to locate its install directory. `external-agents` replaces it:
one plugin for all official vendor CLIs, with one skill and provider record each. Other plugins call
one public command in `bin/` because scripts cannot invoke skills and council parses its fixed
status line.

## Considered options

- **Keep official plugin:** hooks taxed every session; repository went stale.
- **One plugin per CLI:** duplicates runner, job store, and breaker across drifting copies.
- **Forwarding agent or skill-loading council member:** interposes a model between output and caller.
- **Session hooks:** run even when no external CLI is used.
- **`codex app-server` / SDK:** `codex exec` is documented for headless use; app server is
  experimental (used only for plan-usage reads).
- **Invoke by path:** forces callers to discover another plugin's install folder.

## Consequences

- Sole plugin exempt from the marketplace `bin/` ban; claude.ai org sync skips it, which is
  acceptable because it requires locally installed CLIs.
- `PATH` delivery can fail silently, so council reports a missing command as skipped.
- Command name and output format are contracts with `review` and `multi-agent`.

## Confirmation

Enforced by [`check-plugin-manifest-presence.sh`](../../scripts/check-plugin-manifest-presence.sh)
and [`foundations.test.mjs`](../../plugins/external-agents/tests/foundations.test.mjs).
