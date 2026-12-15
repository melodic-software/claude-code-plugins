# AI-writing rubric

The entries of [catalog.md](catalog.md) that a reader judges, then the counter-signs. A
section named here that this file lacks is in that catalog.

<!-- BEGIN GENERATED: rubric. Edit catalog.md, then replace this region with the output of scripts/rubric-fanout.sh extract -->
## Rubric entries

### rule-significance-inflation: Undue emphasis on significance, legacy, and broader trends

- detectability: mechanical (phrase core), judgment (residual)
- applicability: general-prose
- v1: script
- residual: rubric (the detector reports the listed phrases; report only what it cannot match)
- Inflates importance with stock phrases: "stands as a testament", "pivotal moment", "underscores
  its importance", "reflects broader", "enduring legacy", "marks a shift", "evolving landscape",
  "indelible mark", "deeply rooted", "setting the stage for". The phrase list is the script rule
  (`rule-significance-inflation`); inflation worded without stock phrases falls to the rubric.

### rule-superficial-analysis: Superficial analyses

- detectability: judgment
- applicability: general-prose
- v1: rubric
- Present-participle tails making vague significance claims ("...emphasizing its role in...",
  "...highlighting the importance of...") without substantiation.

### rule-promotional-language: Promotional and advertisement-like language

- detectability: mechanical (word core), judgment (tone)
- applicability: general-prose
- v1: rubric
- Travel-guide tone: "nestled", "vibrant", "boasts a", "groundbreaking", "renowned",
  "in the heart of", "diverse array". The word core rides `rule-ai-vocabulary`'s list; the tone
  call is the rubric's. "Breathtaking", "stunning" and "must-visit" are deliberately not in the
  mechanical word core: they are travel-copy words with almost no technical-prose base rate here,
  so a script rule for them would sit dead in this corpus while the rubric already catches the
  register.

### rule-vague-attribution: Vague attributions and overgeneralization of opinions

- detectability: judgment
- applicability: general-prose
- v1: rubric
- Weasel wording implying consensus from nothing: "industry reports", "experts argue",
  "many consider", "widely regarded", "some critics argue".
- **Name-drop cue.** Name-drop lists ("featured in TechCrunch, Wired, and The Verge") with no
  quote attached. Report one when no name in the list comes with what that source said; a list
  where each name carries its quote, finding or link is attribution done right. The Wikipedia
  notability form stays `rule-canned-notability`.

### rule-rule-of-three: Rule of three

- detectability: judgment
- applicability: general-prose
- v1: rubric
- Triplet overuse: "adjective, adjective, adjective" runs and rhythmic three-item cadence.
- Report three parallel items used for rhythm, where the survivors would entail the deleted
  ones. Enumerating three actual things the reader needs is not a tell.

### rule-unusual-tables: Unusual use of tables

- detectability: judgment
- applicability: general-prose
- v1: rubric
- Tables wrapping content that reads better as prose or a plain list.

### rule-collaborative-communication: Collaborative communication

- detectability: judgment
- applicability: general-prose
- v1: rubric
- Addressing the reader as a chat partner: "we explore", "let's look at", "helps readers
  understand", "this guide walks you through" in documents that are not tutorials.

### rule-style-shift: Pronounced shift in writing style

- detectability: judgment
- applicability: general-prose
- v1: rubric
- Abrupt tone, vocabulary, or structure change inside one document relative to its history.

### rule-chatbot-artifacts: Chat-turn residue and sycophancy

- detectability: mechanical (phrase core), judgment (tone residual)
- applicability: general-prose
- v1: script
- residual: rubric (the detector reports the listed phrases; report only what it cannot match)
- Assistant chat-turn phrasing committed as document prose: "I hope this helps", "Let me know if
  you...", "Feel free to ask", "I'd be happy to", "Happy to help", and the sycophancy openers
  "Great question", "You're absolutely right", and the false-triumph closer "Found the smoking
  gun". The phrase list is the script rule; overall conversational or flattering tone without a
  listed phrase falls to the rubric alongside `rule-collaborative-communication`. Merges the
  source's "chatbot phrases" and "sycophantic tone" patterns; bare "Certainly!" and "Of course!"
  were left off the phrase list as too common in legitimate prose.
- Currency note (2026-08): "You're absolutely right" and "Found the smoking gun" remain the two
  headline Claude tells of the 2025-2026 era. Anthropic's own account acknowledges the former
  and vendor-repo issues track it; the latter is documented defying an explicit CLAUDE.md ban
  mid-sentence. Both resist user-level suppression instructions; sources in the
  "Model-era additions" record below.

### rule-stacked-hedging: Stacked hedging

- detectability: mechanical (stacked core), judgment (residual)
- applicability: general-prose
- v1: script
- residual: rubric (the detector reports the listed phrases; report only what it cannot match)
- Two hedges propping each other up: "could potentially", "may potentially", "might possibly",
  "could possibly", "might potentially". One hedge is a claim about uncertainty; two is filler.
  Hedging spread across a sentence ("one might say it could perhaps") needs a reader and falls
  to the rubric.

### rule-false-ranges: False ranges

- detectability: judgment
- applicability: general-prose
- v1: rubric
- A "from X to Y" construction whose endpoints share no scale ("from dashboards to microservices"):
  a list dressed as a spectrum. The construction is mechanical but the scale call is not, and
  legitimate ranges ("from 2 to 10 seconds") dominate; rubric only.

### rule-colon-crutch: Colon as mid-sentence connector

- detectability: judgment
- applicability: general-prose
- v1: rubric
- A colon splicing two clauses for rhythm. The rule's one test: report when the text after
  the colon neither lists items nor gives an example of the clause before it, and the pair
  reads as one sentence spliced for rhythm in explanatory prose. Whether the first clause
  could stand alone is not this rule's test. Colons before lists and examples are fine; the
  connector use needs a reader to distinguish, so no script core ships.
- Reported, from a skill body's explanatory paragraph: "This step matters more than it looks:
  a skipped list leaves the rubric nothing to read." Nothing is listed or exemplified, and the
  colon stages a reveal where "because" or a full stop would serve.
- Declined, from a CLAUDE.md rule list: "Never push from a worktree you did not create:
  another session may own it." A terse `rule: reason` line in a list of operative rules is out
  of scope in any file, whether CLAUDE.md, AGENTS.md, a `.claude/rules/` file, a skill step, or
  a "Rules" list inside ordinary docs. There the colon is the usual way to pair a rule with its
  reason, and reporting it would flood every instruction file.

### rule-abstract-metaphor-jargon: Abstract metaphor nouns

- detectability: mechanical (word cues), judgment (literal versus metaphor)
- applicability: general-prose
- v1: rubric
- Metaphor nouns used where a literal word exists: "substrate", "wedge", "nexus", "locus",
  "vantage", "north star", "flywheel", "bedrock", "endgame", "gold-plating", plus "primitive",
  "harness", "scaffolding", "vector", "surface", "ratchet", "paradigm", "modality", and
  "evacuate" (for moving code) in their metaphorical (not domain-literal) senses. The tell turns on the literal-versus-metaphor call:
  "harness" naming an actual test harness is not a tell. No script core ships (calibration
  record, second pass). Replacements live in `rewrite-guide.md`.
- **"load-bearing" and "seam"** are cues: both run far above their base rate in Claude-family
  output (figures at the archiewood/claudeisms pointer under "Model-era additions"). Their
  literal boundary is broad, deliberately: a Feathers seam in refactoring/testing prose, a
  load-bearing wall, and a load-bearing invariant or instruction named as such deliberately in
  architecture prose are all terms of art, not tells. The tell is the reflexive metaphor where
  a plainer word served ("this comment is load-bearing" for "this comment matters"). These cues
  carry no config lever: no per-rule config key reaches a `v1: rubric` entry. The boundary text here and
  the saturation rule below are the only way to suppress a finding.
- **Seam examples.** Declined as a term of art: "introduce a seam at the constructor so the
  test can substitute the clock", a Feathers seam in testing prose. Reported: "the seam
  between the billing service and the account service", a system boundary described by
  metaphor, where "boundary" is the plainer word.
- **Saturation.** Counted per audit scope, over the prose the rubric reads. Excluded: YAML
  frontmatter (closed by a `---` or `...` line), fenced and indented code, code spans,
  straight and curly double-quoted spans (also when wrapped across lines), blockquotes, HTML
  comment interiors (a comment opener escaped with a backslash opens nothing), raw HTML tags on one line
  (the text between tags counts), link and image destinations (the link text counts),
  reference definitions (also as a list item's first content), and autolinks. Known gaps: a
  cue split across a line break is not counted; a few rare CommonMark shapes (indented code
  right after a fence or paragraph line, an unclosed comment block inside a list item, a
  definition continued on the next line, destinations with nested parens, a raw HTML tag
  split across lines) are counted as prose; and an inline comment's `-->` is sought past a
  block start up to the next blank line. The usage
  text of `rubric-fanout.sh` states the exact rules. A cue is saturated
  when it appears in at least 10 files and in at least 10% of the readable files in scope.
  `rubric-fanout.sh plan` computes the counts and the verdict into `cues.txt` in the batch
  directory; a batch reads the verdict there and never judges saturation from its own batch.
  Saturated hits are not reported per finding. The batch records one
  `declined: rule-abstract-metaphor-jargon <cue> reason=saturated` line instead, and cleanup
  is a fix-pass decision for that repo. A hit dropped by the per-file or per-batch finding cap
  is recorded with `reason=cap`. Unsaturated hits are judged per instance: a reflexive
  metaphor is reported, and a term-of-art use is declined with
  `declined: rule-abstract-metaphor-jargon <cue> reason=boundary`. Counts cover only
  "load-bearing" and "seam" because only they carry this saturation clause. Other cues are
  not counted, since counting them would add suppression this entry never grants. An audit with no `cues.txt` (a single file, no fan-out) treats both cues as
  unsaturated.

### rule-figure-for-fact: An image the reader must turn back into a claim

- detectability: judgment
- applicability: general-prose
- v1: rubric
- The writer had a plain claim and wrote a picture of it instead, so the reader has to work the
  claim out again. Four kinds are reported:
  - a comparison to an unrelated scene: "upgrading the ORM was like defusing a bomb", "tuning
    retries is herding cats";
  - a consequence told as a small drama: "skip the migration check and the on-call phone lights
    up at 3 a.m.";
  - a program, file or service credited with moods or opinions, or an abstraction or object given
    a living thing's act: "the scheduler hates overlapping jobs", "CI gets grumpy about
    lockfiles", "flaky tests eat the release week";
  - a slogan where the rule and its reason belong: "ship small, sleep well", "green builds or
    bust".
- Before reporting, write the literal sentence: it names who does what and what follows. An
  abstract verb in the figure's place ("hurts", "discourages", "impacts") is not the literal
  sentence, so the test below is not applied to it. Report the original when the literal one is
  about as long and tells the reader something the picture hid, such as an error code, a count or
  a step: "the scheduler hates overlapping jobs" hides "the scheduler skips a run while the
  previous run of the same job is still going". The fix is in `rewrite-guide.md`.
- Not reported: a field's own term that only looks figurative (a process forks, a queue drains, a
  cache is warm, a thread starves), since each names a defined behavior; an everyday verb for a
  plain relation that carries no image (a branch points at a commit, a request hits the cache);
  and quoted text, as for every rubric tell. When a sentence's only figure is a noun from the list
  in `rule-abstract-metaphor-jargon` ("seam", "load-bearing", "north star"), that rule takes the
  finding and this one says nothing about the sentence.
- Reported, from a billing runbook: "Let the cron job drift and the unpaid invoices pile up like
  snow." Declined, from the same runbook: "The worker thread starves when the pool holds fewer
  than four connections", where starvation is the scheduling term.

### rule-mechanism-free-claims: Feeling-words instead of mechanism

- detectability: judgment
- applicability: general-prose
- v1: rubric
- A sentence that names how the thing feels where the reader needs its mechanism or a number
  ("the config feels lightweight" where "the config file has four keys" would serve). Report it
  when it gives the reader nothing to act on or check (no step, fact, or number), or when it is
  generic enough to fit any project's docs.
- Reported: "SQL you can read" and "types that follow your schema", where "`.toSQL()` returns
  the exact string sent to the database" and "a column rename fails the build" say what happens.
- Reported: an opener that sweeps across reader types ("whether you're an X or a Y"), as in
  "Whether you're a seasoned engineer or just getting started, this guide has you covered". It
  fits any guide and says nothing about what this one does.
- **Interface-copy cue.** On the interface-copy target kind: "Build faster. Ship smarter." A
  headline any of ten thousand products could run is a visual element that says nothing, however
  good it looks set in type. The test: could a competitor paste this headline unchanged? Then
  report it. A label that names the
  action ("Save draft", "Export CSV") is specific by its function and is not reported.

### rule-generic-conclusions: A closing line that fits any article

- detectability: judgment
- applicability: general-prose
- v1: rubric
- A conclusion with no tie to what came before: "The future looks bright." "Only time will
  tell." "Exciting times ahead." Report it when
  the closing sentence could end an unrelated document unchanged. The formulaic "Despite its X,
  Y faces challenges" closer is `rule-challenges-conclusion`'s, and a closing sentence that
  names a plan, a date or a fact from the text is not this tell.

### rule-over-compression: Clipped prose the reader has to rebuild

- detectability: judgment
- applicability: general-prose
- v1: rubric
- Prose for people, cut so short that the reader has to work out how its parts fit. Report it
  when a reader cannot tell, without guessing:
  - what a term stands for: team shorthand such as "cfg", "impl", "w/o" or "b/c" on a page
    written for newcomers;
  - how two steps connect: clauses lined up with no "then", "because" or "if", so order, cause
    and condition all read the same;
  - what a symbol means: "→", "=", "+" or "/" used for "causes", "is", "and" or "or"
    ("rollback = previous tag");
  - which thing is meant and who acts: a run of bare nouns with no article, subject or verb
    ("image build, registry push, tag bump").
- It applies to running prose for people: READMEs, guides, design docs and release notes. The fix
  is in `rewrite-guide.md`; in a release note, "Auth svc moved to new IdP, sessions dropped,
  re-login req'd" becomes "We moved the authentication service to the new identity provider.
  Existing sessions ended, so every user has to sign in again."
- Out of scope: tables, command and option references, code and code comments, commit subjects,
  short interface strings (button labels, menu items, short status strings), which are terse by
  design, and operative lists kept terse for an agent reader (rules files, skill steps). A commit message
  body, a PR body, and longer interface prose (onboarding text, error explanations) are running
  prose for people and are in scope. A repository
  that compresses agent-read files with `/docs-hygiene:compress` and its `compress_articles`
  setting at `cut` drops articles there on purpose; that setting's default, `keep`, does not
  produce this tell.
- Reported, from a contributor guide: "Fork, branch per fix, PR w/ tests, wait CI green."
  Declined: the same steps as a numbered checklist in a skill's operative instructions.

## Signs of human writing

Counter-signs: evidence against AI authorship. Catalogued for the rubric's calibration, never
emitted as findings.

A leading `U+26A0` (warning sign) opening a caveat line is not a counter-sign. It is an emoji
used as a section marker, which the detector reports under `rule-emoji-formatting` (the fix is
a text label such as "Caveat:"), so it never lowers a rubric verdict.

### rule-pre-llm-text: Age of text relative to ChatGPT launch

- detectability: mechanical
- applicability: general-prose
- v1: recorded-only
- Text predating November 2022 cannot be modern-LLM output. Git history gives this for free.

### rule-explainable-choices: Ability to explain editorial choices

- detectability: judgment
- applicability: general-prose
- v1: recorded-only
- An author who can articulate why a choice was made.

### rule-human-syntax: Syntax inconsistent with LLM output

- detectability: mechanical
- applicability: general-prose
- v1: recorded-only
- Constructions models rarely produce.
<!-- END GENERATED: rubric -->
