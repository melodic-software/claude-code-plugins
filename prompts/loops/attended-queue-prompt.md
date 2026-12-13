# 3. Attended queue prompt

Fill every `{{...}}` variable per [variables-and-injection.md](variables-and-injection.md) before pasting. See setup rules in [attended-queue-setup.md](attended-queue-setup.md).

> **=== COPY FROM HERE ===**
>
> /work-items:attend-queue
>
> Repository: `{{REPO}}`
> Shard: `{{SHARD}}`
> Runtime surfaces in this repo: `{{RUNTIME_SURFACES}}`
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
>
> Many items carry an operator-ratified trailer in the body, of the form
> `Work-class: C3 (bug-fix-shaped) — attended triage <date>, operator-ratified`.
> Grep for it before judging anything; never classify
> from a title. Give me one line per item mapping trailer to label, plus
> the ready-to-paste command:
>
> `gh issue edit <numbers> --add-label "<label>"`
>
> Resolve the exact label strings live rather than assuming them. The
> prefix, casing, and spacing are per-repository, and a guessed string
> either errors or creates a stray label. Run
> `gh label list --limit 200 | grep -i work-class` at the start of the
> session and use what it returns, mapping C1 through C4 onto the
> `work-class:` members in ascending risk order and C5 onto
> `provenance: untrusted`.
>
> **If that returns nothing, do not stop.** No merge rung reads a work
> class, so a repository with no label axis merges exactly as one with it.
> Report the absence once, then keep working the queue: grep the trailers,
> propose classes for untrailered items, escalate, and triage. The trailers
> still record the classes I ratified.
>
> Untrusted provenance is marked with `provenance: untrusted`, not a `work-class:` label.
>
> For an item with no trailer, propose a class with a one-line rationale and
> wait. Two traps. `mechanical` is narrow: deterministic, trivially
> reversible maintenance such as dependency bumps, lint, format, sync.
> And a change to any path listed on the `Runtime surfaces` line is not
> mechanical no matter how doc-shaped it looks.
>
> **The boundary is fail-closed.** Treat a doc-shaped path as runtime
> unless you can show nothing loads it, and a link grep is not that proof:
> skill bodies also load files through bare `Read <path>` directives, globs,
> and plugin-root-relative paths no link pattern returns. **No filename is
> inert by convention**, `README.md` included. An adapter or tool README is
> frequently an operations reference a skill consults at run time. Anything
> you cannot prove inert per path is not mechanical. Fail toward the higher
> class.
>
> Never route a `work-class:` label through `/work-items:track`. These
> labels are applied only by me; hand me the command instead.
>
> **=== COPY TO HERE ===**
