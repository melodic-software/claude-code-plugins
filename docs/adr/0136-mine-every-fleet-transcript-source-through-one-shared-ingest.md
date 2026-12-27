# Collect every transcript source into one store, with each host reading its own transcripts

An operator's Claude Code transcripts span multiple hosts whose inventory is private and cannot ship in a public plugin. One collector reads a user-owned sources list and writes a single machine-wide store partitioned by source. For remote hosts, the collector streams read-only reader modules over each source's transport command so each host parses its own transcripts and returns records without moving raw transcript trees or writing remote files.

## Considered options

- **Mirror transcripts locally with `rsync`**: duplicates the full raw transcript corpus (18.5 GB measured) onto the collecting host.
- **Install the plugin on every host and pull stores**: writes state remotely and forces plugin versions to stay in lockstep across machines.
- **Separate stores per source, checkout, or repository**: forces consumers to merge stores, loses records when worktrees prune, and splits machine-wide sweeps.

## Consequences

- Claude Code deletes old local transcripts, so the store cannot be rebuilt and format changes need a migrator.
- Streaming Python over SSH stdin trades away restricted `ForceCommand` SSH hardening on remote hosts.
- Sessions whose working directory was gone at collection time lack a repository identity and appear only in machine-wide reports.
