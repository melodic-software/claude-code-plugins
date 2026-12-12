# Action: `labels`

List the labels the tracker has, or report which of a named set are missing. Read-only: it never
creates a label.

## Usage

```text
/work-items:track labels [--repo <owner>/<repo>] [<name> ...]
```

## Workflow

1. **Read the live set** (adapter: "List labels", bare read) of `--repo`, else the current repository. A provider with no label listing
   (`local-markdown`, read-only `jira`) cannot answer: say so and stop.

1. **Without names**, print the set, one label per line. **With names**, print each missing one as
   `MISSING: <name>` and nothing else; no output means every name exists. Compare exact strings.

A missing label goes to whoever the consuming repository names as its label owner: the
label-as-code repository its `label_as_code_repo` key declares
([`reference/label-taxonomy.md`](../../../reference/label-taxonomy.md)), else the user. Report the full missing set at once.
