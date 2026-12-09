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

1. **Run the seam verb** `release` through the dispatcher SKILL.md "Shared tracker context"
   names: `bash "<dispatcher>" release "<id>" --lease-comment-id <n>`.

   Which leases it acts on and what it refuses: the seam's `CONTRACT.md` "Lease protocol", the
   Release paragraph, beside the dispatcher.

1. **Report by exit code:**
   - Exit `0`: done, whichever `released` value the emitted object carries. `false` means the lease
     had already expired or been superseded, so it blocked nobody. The verb also cleared this
     login's assignee unless another live lease of the same login holds the item, so clear no
     assignee by hand.
   - Exit `6`: the bound provider declares `release: false`, and the verb wrote nothing. The lease
     stays live until its TTL lapses, and the assignee stays: clearing it is the caller's. Report
     that; it is not an error.
   - Exit `7`: refused. The handle is not this login's lease, belongs to another item, is a comment
     that is not a lease at all, or an earlier live lease outranks it. Report the seam's message
     and leave the item alone.

1. **Confirm:** "Released **`<id>`** (lease `<n>`)." or, for `released: false`, "**`<id>`**: lease
   `<n>` was already inactive; nothing to release."

## Notes

- Never hand-write or edit a lease comment in place of the verb.
