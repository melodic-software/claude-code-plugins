# Action: `artifact`

Store, list, or read structured issue artifacts on a work item through the bound tracker seam
(`put-artifact`, `list-artifacts`, `get-artifact`).

## Usage

```text
/work-items:track artifact put <item-id> (--body-file <path> | --body <text> | --url <url>) [--name <name>] [--type generic|plan|embedded_html] [--artifact <number>]
/work-items:track artifact list <item-id>
/work-items:track artifact get <item-id> <artifact-number>
```

## Steps

1. Resolve `<item-id>` (qualifying a bare `#<n>` per the bound adapter's "Resolve item ID").
2. Invoke the tracker seam directly:
   - `put`: `"$TRACKER" put-artifact <item-id> ...` (`--type` defaults to `generic` for Markdown/text
     and `embedded_html` for `.html`/`.htm`; pass `--type plan` for plans). Upserts by exact name
     or explicit `--artifact <number>`.
   - `list`: `"$TRACKER" list-artifacts <item-id>`.
   - `get`: `"$TRACKER" get-artifact <item-id> <artifact-number>`.
3. Handle seam exit codes without inventing provider commands:
   - Exit `0`: return the parsed JSON result (`artifact.number`, `artifact.name`, `artifact.type`,
     `artifact.url`).
   - Exit `6` (`available: false`, `fallback: "comment"`): report that this tracker lacks issue
     artifacts so the caller can fall back to an issue comment.
   - Exit `7` (type conflict on upsert) or any other non-zero exit: report the exact stderr
     message and stop.
