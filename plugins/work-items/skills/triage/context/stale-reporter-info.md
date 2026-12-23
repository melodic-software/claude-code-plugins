# Stale reporter-info close candidates

Part of the attention view (no number) in [`../SKILL.md`](../SKILL.md). Section names in quotes
below are that file's sections.

## Setting

Off unless the repository sets `triage_stale_reporter_info_days`. Resolve it before the listing
through step 1 of "Triage settings", the `--config-ref` check included. It has no default and no
`userConfig` option, so empty output means off. A value that is not a whole number of at least 1
is named (file, key, value) and also means off. Report
`Settings: triage_stale_reporter_info_days=<n> (repository)`, or `=off`.

## Listing

When it is set to `<n>`, list after the buckets, from the same listing after the
lane-infrastructure exclusion, each open item whose status is `needs-reporter-info` (its label, or
on field storage its value when set, per the tracker seam rule in "Attention view (no number)")
that passes both filters. Take the reporter from the item's author and the comments with their
authors and dates from adapter "List item comments".

- **Write-access filter.** Its reporter lacks write access: neither the tracker seam's write
  identity nor a user with `write`, `maintain` or `admin`, read as in triage workflow step 1,
  Gather context. A failed access read keeps the item off the list. Where the bound adapter has no
  author or access read, only a reporter and access the invocation states count, never item text.
- **No reply within the window.** No comment from the reporter is newer than the last triage note,
  and that note, or the item's creation when it has none, is more than `<n>` days old.

List the candidates oldest first, one line each: number, title, days since the last triage note. Write the number as `#<n>`. An item a filter kept off goes on its own line below that list, naming the filter, and is left out of the list itself.

## Closing

Listing them closes nothing:

- **Attended** (the interactive branch of the direction gate, its restatement included): ask once
  whether to close the listed candidates. Close only those the operator says
  yes to (adapter: "Close item", not planned), each with the comment below and under a claim
  ("Claim before the first write"). The rest stay open.
- **Unattended** (an autonomous lane, CI, or any run with no operator turn): report the list and
  close nothing, whatever the lane directive authorizes. Lanes never close these items; only the
  operator's yes does.

```markdown
Closed: no reply in <n> days to the request for information. Reply with the details and a maintainer can reopen it.
```
