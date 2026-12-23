# 3. Attended queue prompt

Fill every `{{...}}` variable per [variables-and-injection.md](variables-and-injection.md) before pasting. See setup rules in [attended-queue-setup.md](attended-queue-setup.md).

> **=== COPY FROM HERE ===**
>
> /work-items:attend-queue
>
> Repository: `{{REPO}}`
> Shard: `{{SHARD}}`
>
> I am present. Recommend, then wait for my direction before mutating.
>
> **Stay inside your shard, for every mutation.** The `Shard` line is a
> **full predicate**, not just a tag: evaluate every clause of it. A row
> qualifies only when it carries the named tag **and** satisfies any further
> condition on that line, so `[intake] where item number is odd` selects
> odd-numbered `[intake]` rows only, and matching the tag alone would put you
> on a sibling terminal's rows. **Never comment on, label, edit, or otherwise
> mutate a row your full predicate does not select**: another terminal owns
> it and there is no claim protocol to stop you both.
>
> **Reading is unrestricted, and has to be.** Build the full attention view
> first, exactly as the skill defines it. A row's tag is a property of that
> view, so you cannot know which rows are yours without reading all of them.
> Then filter to your predicate and mutate only what survives. Read broadly,
> write narrowly.
>
> **Do not write lane telemetry.** Every attend-queue session upserts its
> pass report into one comment keyed by a fixed marker, and the upsert
> reconciles duplicate comments rather than merging concurrent bodies, so
> with several shards running the last terminal to PATCH silently erases
> every other shard's handled-row and guard-mode report. Skip the telemetry
> upsert entirely and put your pass report in this session instead. Only a
> single-terminal attended session may write it.
>
> Use `/planning:interview` to drive an escalated question to a decision
> **when the `planning` plugin is enabled here**; otherwise ask the
> focused questions inline, one at a time, most consequential first, the
> same fallback attend-queue itself specifies, since `work-items` installs
> independently of `planning` and an unconditional invocation would just
> stall every escalated row. Either way, write the answer back as a comment
> on the item. The decision lives on the tracker, not in this session.
>
> **Never add, change or remove a `work-class:` label, a `Work-class:` body
> trailer, or the `provenance: untrusted` label.** The last one holds a pull
> request from merging, so changing it is deciding your own merge hold.
>
> **=== COPY TO HERE ===**
