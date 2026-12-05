# wayfind: chart mode

Charting needs a human in the loop, and the caller declares whether one is there, since the caller
knows and the skill would only be guessing (the same rule `/planning:interview` applies): when the
invocation says the run is unattended (a loop, a spawned worker, a `claude -p` run, another
skill's chain), stop and report that charting needs an interactive session. Do not fabricate a map.

1. **Survey, interview, fog test.** Read the repository's glossary and work-item conventions
   first, when it has them, so questions use its terms and items follow its tracker rules (the
   glossary is found the way `/planning:interview`'s survey finds it). Then ground in the effort
   (any existing `<memory_dir>/<slug>/`, recent commits, the topic). With no glossary found, offer
   the `seed` action of `/domain-driven-design:ubiquitous-language` (if enabled) once, before the map
   is proposed, so items use settled terms from the start; a no goes on without it.
   - **Seed from the interview:** when the slice holds an interview ledger
     (`interview-checklist.md`), its settled answers become one seed decision item, created with
     the others in step 4, whose resolution comment lists them; close it at once with one
     *Decisions-so-far* pointer (the [work-mode.md](work-mode.md) step 6 sequence, editing the map body as SKILL.md "Editing the map body" says). Its open, deferred and blocked questions become candidate
     decision items. The constraints every later session must obey go into *Notes*, one line
     each; its self-answered facts, `## Starting point` line and session-shorthand glossary go
     in the seed item's resolution comment, as text, never as a path, so nothing the interview
     already asked is asked again.
   - Sort every remaining uncertainty through the fog test: sharp → candidate decision item;
     foggy → a *Not-yet-specified* bullet. Tell the user once that "I don't know" is a full
     answer.
   - **Set ready questions aside.** A sharp question that already has a recommendation and
     is ready by [`<plugin-root>/context/frontier.md`](../../../context/frontier.md) is not map material: hold it for the one round step 2 asks.
     Only what stays open after that round becomes an item.
   - **No-fog bail-out:** if the survey leaves *both* halves of the trigger unmet (every
     uncertainty is already sharp, or the whole effort fits one session), the effort skips the
     map. Stop and route out instead of fabricating one: a single contract to lock → invoke
     `/planning:interview` via the Skill tool; a set of sharp tickets → `/work-items:decompose` (if enabled)
     (or `/work-items:track add` (if enabled) for one ticket); small enough to just do → say so. The bail-out
     ends the run at that one route: it never offers `/planning:interview` beside or before a
     route to decompose, a ticket or doing it, since the interview offer below is only for an
     effort that keeps the map. The trigger
     is too-big and foggy, both, never either alone. Seeded rows are sharp by construction, so
     the fog must come from the survey; a seeded interview with no fog goes back to its own
     handoff and resume.
   - **No interview yet:** only once the bail-out has not fired, when neither the slice nor this
     conversation holds an interview of the effort and the user has not said one was run, offer to run it first, preloaded with what the
     user has said (the topic, stated constraints, any starting point). On yes, invoke
     `/planning:interview` via the Skill tool with that preload and continue from its ledger once
     it hands off. On no, chart only if the user still asks for a map. When the user says the effort was already interviewed (a started,
     unfinished interview counts) but no ledger is found, make no interview offer: the settled
     answers and open questions the user's own messages state seed the map as above, and when they
     state none, the first message that asks the user anything asks them to paste them. The message holding
     the offer ends on its questions (the offer with what it would preload, step 2's destination
     question, and any glossary offer) and waits: its last line is one of those questions. It
     shows no proposed map and neither writes out nor describes what chart does after those
     answers (labels, items, tracker calls, the proposed map's contents), since nothing after
     the interview is known yet.
2. **Ask what done looks like, then propose the whole map.** Nothing is created on the tracker
   before the second yes.
   - **Destination.** Chart's first question to the user is what finishing the map produces,
     confirmed as one or two lines. Its kind sets the closure target (work step 8): a PRD, a
     set of build items to decompose, one change, a decision record, or a general summary.
     Recommend a PRD for a coding effort, and a decision record or summary for one that is not.
     A non-coding destination may name the finished thing itself (a course, a built office): the
     map still plans only, and closes to a summary whose task items, filed outside the map,
     build it.
     Narrow it to one bounded destination when it reads like a whole product. Put this question
     to the user in the first message that asks them anything, step 1's interview offer
     included; saying that creation waits for a destination does not ask it.
   - **Ready questions.** Next, ask every question step 1 set aside in one
     `/planning:interview` round. The answers join the seed item's settled answers; with no
     interview ledger, the seed item is still created to hold them (step 1's close-at-once
     sequence).
   - **Proposed map.** Show the map as it would be created and wait for one yes: the
     Destination; each item to create with its title, type, mode and what it waits on; the
     Not-yet-specified bullets; the Out-of-scope list. Apply the changes the user asks for and
     show it again. Extending an existing map, show only what would be added.
3. **Create or extend the map issue.** On first use in a repo, **verify** the wayfind label
   taxonomy (`<prefix> *`, `<human-gated>`; snippet in `context/tracker-mechanics.md`) is present:
   an unknown `--label` fails the create. Honor
   the consuming repository's declared label ownership: if it names a label-as-code source of
   truth, stop and report the exact missing set to that owner; otherwise report the set and ask
   the user how labels are provisioned. Never create labels ad hoc from this skill. Then create
   one issue labeled `<prefix> map` (+ any repo program labels). Its body carries
   five sections:
   - **Destination**: the confirmed destination from step 2.
   - **Notes**: only what every session on this map must obey or consult: standing
     constraints, one line each; the skills to consult; durable pointers (PRs, committed docs,
     prior items, the dossier branch, external links). Background and interview facts go in the
     seed item's resolution comment or the item they concern. Memory-tier
     `<memory_dir>/` artifacts are checkout-local, so distill their relevant content there as
     text instead of pointing at paths other readers cannot resolve.
   - **Decisions-so-far**: a *pointer index* of resolved-in-scope decisions. Each home is its own
     item's resolution comment, never recopied here; wrongly scoped closures get no pointer.
   - **Not-yet-specified**: fog, one bullet per uncertainty, each opening with a short bold
     label. Fog never moves into Out-of-scope for being unphrasable, only by an explicit scope
     ruling from the user, in any work session or at closure (work step 8).
   - **Out-of-scope**: scope exclusions, not unphraseable fog.

   Template and tracker actions: [`context/tracker-mechanics.md`](tracker-mechanics.md).
4. **Create typed decision items, then wire them.** Create one sub-issue of the map per topic
   one session can work (state no token figure), its related sharp questions grouped inside it,
   never one item per question. An item body holds the question and the criteria an answer must
   meet, nothing else, except a prototype item, whose body follows the prototype template
   ([`context/map-anatomy.md`](map-anatomy.md) "Prototype item body"). The type label sets the
   routing target (the type table in work step 5). Then, in a second pass once every item has
   its real id, wire `blocked-by` edges and write any cross-reference between items. Wire an edge
   only where one decision gates another by [`<plugin-root>/context/frontier.md`](../../../context/frontier.md); never invent edges to impose order. A settled
   answer that already selects an outside service receiving user data gets its data-sharing item
   here (work step 6).
5. **Materialize the mode** on each item at creation: `<human-gated>` only for an intent or vision
   question (SKILL.md "Readiness"), whatever the type. The label's presence or absence is the only
   mode mechanism; no `Mode:` body field.
6. **Hand off to `work`.** Report the frontier (open, unblocked, unassigned items) **by title**,
   number as a link or suffix, and recommend `/planning:wayfind work`. Start or offer the
   frontier's research items per `wayfind_research_start` (SKILL.md "Settings"), in parallel (work step
   4's research exception); their resolutions often sharpen the remaining fog before the first
   HITL session.
