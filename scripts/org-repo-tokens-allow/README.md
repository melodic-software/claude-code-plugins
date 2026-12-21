# Organization repository token allowlist

Per-plugin counted exception files for
[`scripts/check-org-repo-tokens.sh`](../check-org-repo-tokens.sh).

Each `<plugin>.tsv` file holds counted exceptions for shipped files under
`plugins/<plugin>/` that legitimately name a repository of the publishing
organization (schema `$id`/`$ref`, bundled package metadata, raw doc links, or
cited sibling repositories). Non-plugin entries, if any, live in `_global.tsv`.

## Why per-plugin files

Splitting exceptions one file per plugin guarantees that parallel PRs editing or
splitting files in different plugins touch disjoint allowlist files, preventing
git and GitHub merge-queue conflicts.

## Format and commands

Row format (tab-separated): `<path><TAB><org>/<repo><TAB><count><TAB><reason>`.

- Default validation (`actual <= allowed`; stale/lowered entries emit
  non-blocking `notice:` lines):
  `bash scripts/check-org-repo-tokens.sh --check`
- Strict stale audit (fails on stale rows or empty shard files):
  `bash scripts/check-org-repo-tokens.sh --check --strict-stale`
- Tighten after removing or reducing occurrences:
  `bash scripts/check-org-repo-tokens.sh --tighten-baseline`

Never raise a count without a documented reason. When a plugin's last exception
reaches `0`, `--tighten-baseline` deletes `<plugin>.tsv` automatically.
