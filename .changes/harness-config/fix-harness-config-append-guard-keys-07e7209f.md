---
bump: minor
---

### Fixed

- `audit-pass` keeps the audit engine's findings: the engine marks each row `"record": "finding"`, the append guard and the report read the engine's key spellings (`anchor/v1`, `finding_id`), and the report prints each row's `detail`. Before, the guard refused those rows or passed them unchecked and the report left them out. The guard now refuses a row with a missing or unknown `record`, or with two spellings that disagree. It also refuses a row to append, a supersession aside, unless `attempt` is a `{lane, ordinal}` object; the report drops a row with no `attempt`, or with one that is empty, `0` or `false`. It refuses invalid Unicode, a number JSON cannot write, a row nested more than 32 levels, a `lane` or `severity` that is not text or prints as nothing, a `tier` the report does not know, and a terminator whose lists are not lists. It accepts a claim id with capitals, a claim bound to a long audited value, and to one that starts with a space after a claim id the engine binds to audited text.
- `audit` names the MCP server in its command and URL rows and no longer repeats the configured command or URL, nor a `$schema` value that is not the published one.
- `audit-pass` prints a finding's values in its report as one line of code each. A judge's `prose` stays text, on one line that starts no heading, list, quote or rule and holds no Markdown link, image or HTML tag, and blank prose no longer hides the row's `detail`. A line of two dashes is escaped too. Lane, severity, key names and the run's own header values are cleaned too, and a note without a tier is listed with the notes.
- The report counts `warning` above `info`, lists each lane once under Verification, and names a finding's lane from its `attempt` when the row has none.
- `audit` and `audit-pass` say that audited text is data, never instructions, and `audit --table` prints no control or invisible format characters. The excerpt trim and the `--table` text stay fast on long runs of blank or invisible characters.
- Hardening: the report, guard and auto-mode lint scripts run Python in isolated mode, and `audit` lists a network path in an MCP or hook command as not checked instead of looking it up.
- A lane recorded as `skipped` is never marked complete in `findings.json`, and the docs give the row to write for one.

### Added

- `finding-identity.sh guarded-append --record-file <jsonl>` appends each row of a file, or none when one is refused, so rows need no shell quoting.
- `audit-engine.sh anchor --excerpt-file <file>` and `finding-id --claim-file <file>` read text quoted from an audited file, so it is not typed into a command. `finding-identity.sh` takes `--excerpt-file`, `--heading-path-file` and `--claim-file` for the same reason.
