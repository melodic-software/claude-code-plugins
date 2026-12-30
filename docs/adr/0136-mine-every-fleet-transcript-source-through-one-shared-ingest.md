# Collect every transcript source into one store, with each host reading its own transcripts

An operator's Claude Code transcripts span multiple hosts whose inventory is private and cannot ship in a public plugin. One collector reads a user-owned sources list and writes a single machine-wide store partitioned by source. For remote hosts, the collector streams read-only reader modules over each source's transport command so each host parses its own transcripts and returns records without moving raw transcript trees or writing remote files.

## Considered options

- **Mirror transcripts with `rsync`:** duplicates the full raw corpus (18.5 GB measured) onto the collecting host.
- **Install the plugin on every host and pull stores:** writes remote state and forces lockstep plugin versions across machines.
- **Separate stores per source, checkout, or repository:** forces store merges, loses records on worktree prune, and splits machine-wide sweeps.

## Consequences

- Claude Code deletes old local transcripts, so the store cannot be rebuilt and format changes need a migrator.
- Streaming Python over SSH stdin trades away restricted `ForceCommand` SSH hardening on remote hosts.
- Sessions whose working directory vanished before collection lack a repository identity and appear only in machine-wide reports.

## Confirmation

Verified by [`test_transcript_sources.py`](../../plugins/session-flow/skills/audit-sessions/scripts/tests/test_transcript_sources.py) and [`test_transcript_run.py`](../../plugins/session-flow/skills/audit-sessions/scripts/tests/test_transcript_run.py).
