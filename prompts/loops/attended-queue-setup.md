# 3. Attended queue prompt: setup

## 3. Attended queue

**Launch every terminal from a checkout or worktree of `{{REPO}}`.**
attend-queue takes no repository argument and binds to its working directory;
the `Repository:` line below documents intent, it does not target anything.
Since the shards below want several terminals at once and two lanes must never
share a working directory, give each terminal its own worktree.

Human-in-the-loop, no `/loop` wrapper. attend-queue has no shard parameter
and no row-level claim, so `{{SHARD}}` is operator convention rather than
enforcement. Give each terminal a different value.

**`{{SHARD}}` must be a predicate the queue's own rows can satisfy.** The
attention view tags every row with exactly one kind, such as `[escalated]` or
`[intake]`. Nothing emits a compound tag, so a value like
`[intake] evens` matches no row and that terminal silently works nothing.
Split further with an explicit predicate over a property the
row actually carries. Item number parity is the reliable one:

- `[intake] where item number is even`
- `[intake] where item number is odd`

**Never define a floater or any overlapping bucket.** With no row-level
claim, two terminals whose predicates intersect will mutate the same rows
concurrently. Shards must partition, not overlap.

**Sharding costs you lane telemetry.** attend-queue upserts its pass report
into one comment keyed by a fixed marker, and that upsert reconciles
duplicate comments rather than merging concurrent bodies, so the last terminal
to PATCH overwrites every other shard's report. The skill offers no per-shard
marker, so the only safe answers are: run one terminal and keep telemetry, or
shard and have every terminal skip the upsert. The prompts below take the
second, since sharding is the reason to be here. Do not split the difference.
Letting one "primary" shard write it records a partial pass as the whole.

> **=== COPY FROM HERE ===**

> /work-items:attend-queue

> Repository: `{{REPO}}`
> Shard: `{{SHARD}}`
> Runtime surfaces in this repo: `{{RUNTIME_SURFACES}}`

> I am present. Recommend, then wait for my direction before mutating.

> **Stay inside your shard, for every mutation.** The `Shard` line is a
> **full predicate**, not just a tag: evaluate every clause of it. A row
> qualifies only when it carries the named tag **and** satisfies any further
> condition on that line, so `[intake] where item number is odd` selects
> odd-numbered `[intake]` rows only, and matching the tag alone would put you
> on a sibling terminal's rows. **Never comment on, label, edit, or otherwise
> mutate a row your full predicate does not select**: another terminal owns
> it and there is no claim protocol to stop you both.

> **Reading is unrestricted, and has to be.** Build the full attention view
> first, exactly as the skill defines it. A row's tag is a property of that
> view, so you cannot know which rows are yours without reading all of them.
> Then filter to your predicate and mutate only what survives. Read broadly,
> write narrowly.

> **Do not write lane telemetry.** Every attend-queue session upserts its
> pass report into one comment keyed by a fixed marker, and the upsert
> reconciles duplicate comments rather than merging concurrent bodies, so
> with several shards running the last terminal to PATCH silently erases
> every other shard's handled-row and guard-mode report. Skip the telemetry
> upsert entirely and put your pass report in this session instead. Only a
> single-terminal attended session may write it.

> Use `/planning:interview` to drive an escalated question to a decision
> **when the `planning` plugin is enabled here**; otherwise ask the
> focused questions inline, one at a time, most consequential first, the
> same fallback attend-queue itself specifies, since `work-items` installs
> independently of `planning` and an unconditional invocation would just
> stall every escalated row. Either way, write the answer back as a comment
> on the item. The decision lives on the tracker, not in this session.

> **Work classes: you propose, I apply. Labels and body trailers alike.**
> The autonomy contract forbids any repo-local agent-writable surface from
> supplying the class used for admission. A label you write is exactly that
> surface, **and so is an item body you edit**: the label because it is the
> class record, the body because it is the record I label from. No merge
> rung reads either; the `provenance: untrusted` label is the merge lane's
> one class hold. You never run the label command yourself, and never
> write a `Work-class: C<n>` trailer into a body, not even to transcribe a
> class I already ratified. Hand me the exact command to paste, for whichever
> surface this repository records classes in.

Continue: [attended-queue-prompt.md](attended-queue-prompt.md).
