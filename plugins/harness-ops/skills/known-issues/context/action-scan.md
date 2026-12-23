# Action: `scan`

**Usage:** `/harness-ops:known-issues scan` (report-only) · `/harness-ops:known-issues scan --add` (also register)

Grep the entire repo for GitHub issue references (pattern: `#NNNNN` with
`github.com/anthropics` or `github.com/microsoft/mcp` context) and report the ones not in
the registry. Per the naming doctrine's verb contract, bare `scan` is **read-only**: it
finds, cross-references, and reports. Registering the findings mutates the registry and
therefore requires the explicit `--add` override.

## Process

1. Search via `grep -rn 'github\.com/anthropics/[^/]*/issues/[0-9]*' . --include='*.md' --include='*.sh' --include='*.json'` (also search `microsoft/mcp`)
2. Search bare references in likely surfaces (adapt to the consumer repo): `grep -rn '#[0-9]\{4,5\}' .claude/ docs/ CLAUDE.md --include='*.md'`
3. Parse unique issue numbers and repos
4. Cross-reference with `registry.json` to identify issues not yet tracked
5. **Bare `scan` stops here**: report untracked references (with `gh issue view` metadata
   where cheap) and print the exact `scan --add` invocation that would register them.
6. **With `--add` only**: register the new issues as [Registering an issue](#registering-an-issue)
   says, then present what was added.

## Registering an issue

`scan --add`, `search`, `create` and `check-all` add an issue to the registry this way. Its
title is untrusted text that anyone who can edit the issue sets, so it never enters a shell
command: `check-all.sh` fetches it into a results file and `add --title-from` reads it there.

1. Run `bash "<skill-dir>/scripts/check-all.sh" --print-output-dir`.
2. With the Write tool, write `registry-snapshot.tsv` into the directory it prints, one
   `<number><TAB><owner/repo><TAB>untracked` row per issue to register.
3. Run `bash "<skill-dir>/scripts/check-all.sh"`. A `FETCH_FAILED` or `RATE_LIMITED` row has
   no title: report that issue as not registered.
4. Per issue, run `registry_manager.py add <number> --repo <owner/repo> --title-from
   <output-dir>/check-all-results.tsv --url https://github.com/<owner/repo>/issues/<number>`
   with its `--category`, `--feature` and `--impact`.

This replaces the snapshot and results `check-all` uses in that directory, so inside `check-all`
register only after every other row of its results has been handled.

## Output format

```markdown
## Repo Scan: N issue references found

### Already Tracked: M issues

### Untracked: K issues (run `scan --add` to register)

| # | Repo | Title | Category | Found In |
|---|------|-------|----------|----------|
| #NNNNN | anthropics/claude-code | Title | blocking | docs/some-file.md:L42 |

### Orphaned References (issue doesn't exist or inaccessible)

| Reference | Found In | Action |
|-----------|----------|--------|
| #99999 | file.md:L10 | Remove reference or verify issue number |
```

With `--add`, the "Untracked" section becomes "Newly Added" and reports the registry write.
