# Action: `release`

End this session's lease on a claimed work item early, so the item rejoins the frontier at once
instead of after the lease TTL.

## Usage

```text
/work-items:track release <number or qualified ID> --lease-comment-id <n>
```

## Flags

- `--lease-comment-id <n>` -- The `lease_comment_id` the `start` claim returned (required: ask for
  it when missing, never guess one from the item's comments)

## Workflow

1. **Resolve the item.** A qualified ID (`<provider>:<owner>/<repo>#<n>`) is used as is. A number
   gets its fully-qualified ID (adapter: "Resolve item ID"); the seam rejects a bare number.

1. **Release via the seam:**

   ```bash
   TRACKER="${CLAUDE_PLUGIN_ROOT}/tools/work-item-tracker/work-item-tracker.sh"
   [[ -f "$TRACKER" ]] || TRACKER="<project root>/tools/work-item-tracker/work-item-tracker.sh"
   "$TRACKER" release "<id>" --lease-comment-id <n>
   ```

   `<project root>` is the literal path [`tracker-seam.md`](../../../reference/tracker-seam.md)
   "Project root" resolves, in its own Bash call before this snippet.

   The verb also clears this login's assignee unless another live lease of the same login holds
   the item, so clear no assignee by hand. Which leases it acts on and what it refuses:
   `${CLAUDE_PLUGIN_ROOT}/tools/work-item-tracker/CONTRACT.md` "Lease protocol", the Release
   paragraph.

1. **Report by exit code:**
   - Exit `0`: done, whichever `released` value the emitted object carries. `false` means the lease
     had already expired or been superseded, so it blocked nobody.
   - Exit `6`: the bound provider declares `release: false`. The lease stays live until its TTL
     lapses and a later `reclaim` (`/work-items:track audit`) clears it. Report that; it is not an
     error.
   - Exit `7`: refused. The handle is not this session's lease on this item, or an earlier live
     lease outranks it. Report the seam's message and leave the item alone.

1. **Confirm:** "Released **`<id>`** (lease `<n>`)." or, for `released: false`, "**`<id>`**: lease
   `<n>` was already inactive; nothing to release."

## Notes

- Never hand-write or edit a lease comment in place of the verb.
