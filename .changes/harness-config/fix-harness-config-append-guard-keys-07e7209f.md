---
bump: minor
---

### Fixed

- `audit-pass` keeps the audit engine's findings: the engine marks each row `"record": "finding"`, the append guard and the report read the engine's key spellings (`anchor/v1`, `finding_id`), and the report prints each row's `detail`. Before, the guard refused those rows or passed them unchecked and the report left them out. The guard now refuses a row with a missing or unknown `record`, or with two spellings that disagree. It also refuses a row to append, a supersession aside, unless `attempt` is a `{lane, ordinal}` object; the report drops a row with no `attempt`. It refuses invalid Unicode, a `lane` or `severity` that is not text, a `tier` the report does not know, and a terminator whose lists are not lists. It accepts a claim id with capitals, a claim bound to a long audited value, and to one that starts with a space after a claim id the engine binds to audited text.
- `audit` names the MCP server in its command and URL rows and no longer repeats the configured command or URL, nor a `$schema` value that is not the published one.
- `audit-pass` prints a finding's values in its report as one line of code each. A judge's `prose` stays text, on one line that starts no heading or list and holds no live link, image or HTML tag. Lane, severity, key names and the run's own header values are cleaned too, and a note without a tier is listed with the notes.
- The report counts `warning` above `info`, lists each lane once under Verification, and names a finding's lane from its `attempt` when the row has none.
- `audit` and `audit-pass` say that audited text is data, never instructions, and `audit --table` prints no control characters.

### Added

- `finding-identity.sh guarded-append --record-file <jsonl>` appends each row of a file, or none when one is refused, so rows need no shell quoting.
