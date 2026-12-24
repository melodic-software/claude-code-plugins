---
description: "Reshape prose for scanning readers (bottom line first, concise, factual): bare sets posture; target gives word counts, keeps every fact. Use when 'shorten this ticket', 'make this scannable', 'bottom line first', 'this draft rambles', even for a short comment. Not for chat: /discipline:tighten-your-output; restructure: /adhd:clarify; genre: /docs-hygiene:write-for-humans."
argument-hint: "[--unattended] [target]"
user-invocable: true
disable-model-invocation: false
metadata:
  workflow-stage: anytime
  summary: Reshape prose for a scanning reader. Bottom line first, about half the words
---

# Be concise

## Two modes

Take out `--unattended` first, wherever it appears: it is the caller declaring that nobody is
present, which governs the `/output-style` offer under "Boundary". What remains, if anything, is
the target.

**Bare invocation sets a standing posture.** Apply the four properties to all
reader-facing prose you write for the rest of the session. Say once that the
posture is on, then stop narrating it. Then make the `/output-style` offer in
[Boundary, the built-in `/output-style` command](#boundary-the-built-in-output-style-command).

**With a target, reshape that text.** The target is anything your tools can
resolve: pasted text, a file, a URL, a pull request, a tracker item. Look
instead of asking which kind it is.

**If a model follows the target, do not rewrite it.** Decide this once you have read it. A skill
body, a rules file or any other agent instructions get no rewrite and no draft of one, also when
the user asks for bullets or for the point first. Reply that those two serve a person who scans,
that only fewer words and a factual tone carry over, and that `docs-hygiene:write-for-agents` owns
this text; add that the `docs-hygiene` plugin has to be enabled when it is not. A document written
for people, such as a README, a runbook or `CONTRIBUTING.md`, is still reshaped, even if agents read
it too.

**Reply to a target in this shape:** the rewrite, the original quoted in full, then the word counts
before and after, as plain counts and never a percentage or usability claim. Leave the original out
when the person wants only the rewrite, or when a subagent compared the two versions of a text over
three paragraphs or 250 words.

## The four properties

Read [`reference/doctrine.md`](reference/doctrine.md) for the rules and their
thresholds. In brief:

1. **The point comes first.** The conclusion, ask, or status opens the text, so
   a reader who stops after one sentence still knows what you needed.
2. **No more words than the meaning needs.** Aim at about half a first draft.
   Cut expletives, intensifiers, redundancy, and clauses that add nothing.
3. **Structure that survives scanning.** Informative headings, one idea per
   paragraph, lists where a reader scans for facts.
4. **Factual tone.** No hype, no selling, no filler. Keep one hedge per
   claim where the doubt is real, and cut the rest.

Properties 2 and 4 apply to any prose, including text only an agent reads.
Properties 1 and 3 are for human readers only.

Readers scan, which is why these rules exist. The evidence for the size of the
effect is one unreplicated 1997 study of 51 users; say so when it comes up
rather than presenting it as settled. Details and sources: the doctrine file
and [`reference/sources.md`](reference/sources.md).

## What never gets cut

Completeness is a floor, not a trade-off. Never drop, in any mode:

- A decision, a number, a date, a name, or an explicit ask.
- An error, a warning, or anything about a destructive or irreversible action.
- A caveat that changes what the reader would do.
- A structural contract the destination imposes. A pull-request body that
  needs a closing keyword line and four named sections still has them
  afterwards.

When brevity and completeness conflict, put the bottom line first and keep the
full record below it or one link away. Never resolve it by deleting.

## Infer reader and destination

Settle three things from the text in front of you; ask only when it cannot tell
you:

- **Who reads this.** An executive skimming for status needs a different first
  sentence than a reviewer acting on specifics.
- **Where it lands.** A tracker comment, a pull-request body, a changelog entry
  and a README each carry conventions, sometimes a hard contract.
- **What must survive.** The completeness floor, plus anything the
  destination's own gate requires.

Apply the general doctrine; keep no fixed table of destinations, which would go
stale and answer only the cases someone listed.

## Never edit a posted record in place

If the text is already published (a ticket, a comment, a pull request, anywhere
a reader may have seen it), do not overwrite it. Offer the reshaped version and
let the user decide, because overwriting destroys the audit trail. Edit in
place only on an explicit instruction to.

## Guard the meaning

When the original has more than three paragraphs or more than 250 words,
verify the rewrite with a fresh-context semantic diff before handing it over.
Count the original's paragraphs and words before you start. Dispatch a
subagent that did not write the rewrite, give it the before and after text, and have it report only:

- **SEMANTIC LOSS.** Something the original stated that the rewrite does not.
- **DROPPED DECISION, NUMBER, OR ASK.** Content that survived as words but
  moved out of the place a reader would look, or vanished when two paragraphs
  merged.
- **AMBIGUITY.** Something the rewrite made less determinate.
- **FALSE POSITIVE.** A flagged item that is actually fine.

Every finding cites the exact text. Restore anything confirmed lost, then hand
over. An original within both limits gets no subagent: the before and after in
the reply are its check.

Before deciding, run
`bash "${CLAUDE_PLUGIN_ROOT}/lib/read-verification.sh" --plugin writing --skill be-concise`
and copy its line into the result
([levels](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/verification-level/README.md)).
`standard` is the rule above; `strict` runs the semantic diff on every rewrite, whatever its size.
Under `light`, and `off`, which acts as `light` here, dispatch no subagent and never run the diff
yourself in its place: show the before and after, write `verification: skipped (<level>)`, and
say the meaning was not independently checked.

## Boundary

- **Never shortens by dropping content.** Density is the goal, not length. A
  rewrite that loses a decision has failed even if it halves the word count.
- **In-flight chat and code terseness:** `discipline:tighten-your-output` when
  the `discipline` plugin is enabled.
- **Asked to break a dense text up without shortening it, do it** instead of the
  reply shape above: list every decision, then take them one at a time. Drop
  nothing and give no word counts. Say in one line that `adhd:clarify` is the
  skill made for this; add that the `adhd` plugin has to be enabled when it is not.
- **Does not reshape agent-facing instruction prose** (a skill body, a rules
  file, any text a model follows), even when asked to and even when no route is
  available. That is `docs-hygiene:write-for-agents` when the `docs-hygiene`
  plugin is enabled. Take properties 2 and 4 there and leave 1 and 3 behind.
  A document written for people that agents also read stays in scope ("Two modes" above).
- **Documentation genre and language standards** (Diataxis type, terminology,
  controlled language at authoring time): `docs-hygiene:write-for-humans` when
  the `docs-hygiene` plugin is enabled.
- **AI-writing tells** (em dashes, chatbot phrasing, the rest of that catalog):
  `ai-slop:audit` when the `ai-slop` plugin is enabled. This skill inherits
  that plugin's config and adds no punctuation rule of its own.
- **No detector script, no CI gate.** Judgment plus the word count.

## Boundary, the built-in `/output-style` command

"Be concise from now on" can land on this skill's bare posture or on `/output-style`.

- **`/output-style` (built-in command)**: sets Claude Code's output style; the person types it, and
  this skill never runs it. Records:
  [reference/native-output-style.md](reference/native-output-style.md).
- **This skill (marketplace plugin).** The bare posture lasts for this session only and covers all
  reader-facing prose (tickets, pull-request bodies, changelogs), not only replies; a target
  reshapes one text and guards its meaning.

**Native suggestions.** Resolve `native_suggestions` by walking these layers from highest to lowest and stopping at the first one that is set:

1. The personal `<home>/writing.local.yaml` value.
2. The team `<home>/writing.yaml` value.
3. `${user_config.native_suggestions}` (a literal unexpanded token means unset).
4. None set: `on`.

`<home>` is what `bash "${CLAUDE_PLUGIN_ROOT}/lib/resolve-convention-home.sh"` prints, `docs/conventions` on exit 1; on any other exit skip both files. If the layer you stop at holds a value other than `on` or `off`, name it and resolve `on`; never fall through to a lower layer. When the result is `off`, skip the offer below and write nothing in its place, not even a note that it was skipped or why.

**Routing.** After a bare call sets the posture, relay the line below to the person; it is
reserved for the person to run.

If /output-style is available in your session (gate basis: the records in [reference/native-output-style.md](reference/native-output-style.md)) and native suggestions are on (`native_suggestions`, [Configuration](../../README.md#configuration)), run it for a standing terse baseline, picking the style yourself.

When the caller passes `--unattended`, omit the offer, write
`Withheld suggestion (unattended): /output-style` in the output, and do not ask.

**Mutation gate.** `/output-style` changes the person's settings (where: the records above); this
skill never runs it on the person's behalf and writes no settings.

## Gotchas

- **Halving the words is not the goal on text that is already dense.** The
  target is a first draft. Re-running this on its own output cuts meaning.
- **Lists are for facts a reader scans, not reasoning a reader follows.**
  Bulleting an argument breaks its thread. Bold a few keywords per screen at
  most, and never bold a restatement of the line it sits on.
- **Bottom line first means first, not instead.** A reader who needs the
  detail is not served by a summary that hides it.

## Attribution

The rules paraphrase, never copy, Nielsen Norman Group's research on concise,
scannable and objective web writing, GOV.UK content design, the US federal
plain-language guidelines, Google's and Microsoft's style guides, and BLUF.
Each carries a drift stamp in [`reference/sources.md`](reference/sources.md).
No upstream article text is vendored here.
