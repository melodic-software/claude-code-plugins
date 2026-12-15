---
bump: minor
---

### Fixed

- `audit-pass` keeps the audit engine's findings: the engine marks each row `"record": "finding"`, the append guard and the report read the engine's key spellings (`anchor/v1`, `finding_id`), and the report prints each row's `detail`. Before, the guard refused those rows or passed them unchecked and the report left them out. The guard now refuses a row with a missing or unknown `record`, or with two spellings that disagree. It also refuses a row to append, a supersession aside, unless `attempt` is a `{lane, ordinal}` object; the report drops a row with no `attempt`. It accepts a claim bound to a long or blank audited value, and to one that starts with a space after a claim id the engine binds to audited text.
- `audit` names the MCP server in its command and URL rows and no longer repeats the configured command or URL, nor a `$schema` value that is not the published one.
- `audit-pass` prints a finding's values in its report as one line of code each. A judge's `prose` stays text, on one line that starts no heading and loads no image. Lane, severity and key names are cleaned too, and a note without a tier is listed with the notes.

### Added

- `finding-identity.sh guarded-append --record-file <jsonl>` appends each row of a file, or none when one is refused, so rows need no shell quoting.
