# Collect every transcript source into one store, with each host reading its own transcripts

A person's Claude Code transcripts can sit on several hosts and platforms, and the list of hosts is personal data that a public plugin cannot ship, so it lives in a sources file the person owns. session-flow's `collect.py` alone writes one machine-wide store, partitioned by source. To read another host, it sends the reader modules through the source's `via` command, and that host runs them and returns records. This moves no transcript tree and writes no file on the other host.

## Considered options

- Copy transcripts here with rsync, then read them: it moves the whole tree on every run (18.5 GB in one measured run) and keeps a second copy. Reconsider if a host cannot run Python 3.10 or later.
- Install the plugin on each host and pull its store: it writes on the other host and needs every host's plugin version in step. Reconsider if Claude Code ships a supported remote collect.
- A store per source: every consumer would have to merge many stores.
- A store per checkout: it splits the machine-wide sweep and strands records under the keys of worktrees pruned after merge.
- A store inside each repository: it dies with the worktree, and a sweep would have to find every checkout.

## Consequences

- Claude Code deletes old transcripts, so the store cannot be rebuilt from them. A breaking change to its format needs a migrator.
- A session whose working directory was already gone when it was collected has no repository identity. It counts in machine-wide reports, but not in the project scope of `audit-sessions`, which matches the identity exactly.
