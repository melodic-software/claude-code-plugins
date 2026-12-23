# Derivability rubric: scoring the four factors

## Contents

- [The core question, precisely](#the-core-question-precisely)
- [Factor 1: Derivable?](#factor-1-derivable)
- [Factor 2: Re-derivation cost](#factor-2-re-derivation-cost)
- [Factor 3: Drift risk](#factor-3-drift-risk)
- [Factor 4: Fact ownership (the trump card)](#factor-4-fact-ownership-the-trump-card)
- [Audience: agent-facing vs human-facing](#audience-agent-facing-vs-human-facing)
- [The empirical spot-test protocol](#the-empirical-spot-test-protocol)
- [Keep-sample protocol](#keep-sample-protocol)
- [Worked examples](#worked-examples)

Scoring detail, fact-ownership mapping and worked examples for
`/docs-hygiene:audit-derivability`; SKILL.md carries the verdict contract. Load
it when a verdict is close or contested.

## The core question, precisely

> Could a fresh agent that has not seen this document reconstruct its
> substantive conclusions by natively exploring the repository (reading code,
> config, metadata, directory structure, build files, tests), without external
> knowledge the repository does not contain?

"Derivable" means re-derivable from **the repository's own primary sources**,
not from another prose document. A document that only restates another
*document* is duplication, owned by `/docs-hygiene:extract-ssot`. One that only
restates the *code/config/structure* is what this skill audits.

**Before applying any factor, check the file is a document at all.** A file a
component consumes or copies at runtime (a checklist template a skill instructs
agents to copy and tick, an eval fixture, a scaffold) is a functional artifact
with no claims to derive, so the four factors do not apply. Record it
`out-of-scope: functional artifact` with no verdict. The test: is this file an
input a tool or skill consumes, rather than prose a reader learns from?

## Factor 1: Derivable?

Classify each substantive claim by where its truth actually lives:

| Claim's truth lives in… | Derivable? | Example |
|---|---|---|
| Code, config, schema, build files, tests, directory layout | Yes | "The service listens on port 8080" (a config value) |
| Metadata the tooling exposes (git history, manifests, lockfiles) | Yes, with effort. Mechanical history is derivable; a decision or rationale stated in a commit message is an owned fact (Factor 4), not derivable | "This module depends on X" (a manifest) |
| Another tracked markdown document | No: this is duplication, not derivability | route to `/docs-hygiene:extract-ssot` |
| Agent routing index, where to look, not what to do | Exception: graded on this row, not as derivable | `convert-to-pointer (already satisfied)` when the body is pointers only; not actionable |
| Nowhere else, so the document is the only record | No: owned fact | "We chose X over Y because Acme's rate limit…" |

The routing row is a named exception: a routing claim ("fact X lives at Y") is
neither a code restatement nor doc-to-doc duplication, so it is graded on its
own row. A routing-only doc that loads at session start (root `CLAUDE.md`,
`AGENTS.md`, an unscoped `.claude/rules` file) is what tells the agent where to
look, so the verdict is never `delete`: it stays
`convert-to-pointer (already satisfied)`, not actionable, and counts in the
aggregate. The deliberate-state precondition below does not apply: that verdict
recommends no change, so it reverses no recorded decision.

A document is *fully* derivable only when every substantive claim sits in the
top two rows. One claim in the "owned fact" row flips the whole document to
`keep-owns-facts` (Factor 4).

## Factor 2: Re-derivation cost

If the document were deleted, what does the next reader pay to rebuild its
conclusions?

| Cost | Shape | Verdict pull |
|---|---|---|
| Cheap | A single grep, one file read, an obvious `--help` | `delete`, because the doc saves nothing worth its tax |
| Moderate | A few files, some tracing, but a competent reader gets there | `convert-to-pointer`, because a pointer to the entry point beats a copy |
| Expensive | Synthesizing many files, non-obvious relationships, a wide sweep | `keep-as-derivation-cache`, but only with drift control (Factor 3) |

Derivable-and-cheap is dead weight; derivable-but-expensive is a cache
*candidate* that still has to clear the drift-control gate.

## Factor 3: Drift risk

Every restatement can fall out of sync with its source, silently, the moment the
source changes. Drift risk is (how fast the source moves) x (how silently the
doc rots when it does).

- **High drift**: the doc mirrors code/config that changes often and nothing
  fails when the doc goes stale, so it will mislead a reader with confidence.
  Push toward `delete` or `convert-to-pointer`.
- **Low drift**: the source is stable (a settled architecture, a rarely-touched
  contract). A cache is safer here.

**Drift control is the gate on the cache verdict.** `keep-as-derivation-cache`
is legitimate only when the cache cannot silently rot, i.e. there is:

- a **regeneration path**: the doc is (or can be) generated from its source by a
  command, so refreshing it is mechanical and diffable; or
- a **recorded recheck trigger**: an explicit condition ("when the OpenAPI spec
  changes, regenerate this") that a future maintainer or a `recheck-against-upstream`
  pass can act on.

With neither, the "cache" is an unmaintained copy waiting to drift. **Demote
it** to `convert-to-pointer` (point at the live source) or `delete`.

A pointer is its own drift control: it holds no copy, a link check catches a
dead one, and whoever fetches it sees what changed. Never require an as-of date
or a recheck trigger on a pointer, a `convert-to-pointer` result included; the
recorded recheck trigger above is drift control for a cache, which stores what
its source says.

## Factor 4: Fact ownership (the trump card)

Some content is not derivable at any cost because the repository does not
contain it. A document owning such a fact earns `keep-owns-facts` outright,
however derivable the rest is. The non-derivable fact classes:

| Class | Why exploration can't recover it | Example |
|---|---|---|
| **Rationale / the "why"** | Code shows *what*, never *why this and not the alternative* | "Retry count is 3, not 5, because a retry storm once tripped a rate limit" |
| **Decisions** | A chosen option erases the record of the options rejected and the reason | "We evaluated gRPC and REST; picked REST for browser reach" |
| **Constraints** | External limits, contracts, compliance, SLAs that no code line states | "Acme Pay rate-limits us at 10 req/s per account" |
| **External facts** | Truth that lives outside the repo entirely | vendor behavior, org policy, historical incidents |
| **Cross-cutting invariants** | A relationship no *single* file states, that only emerges across many | "This count must stay below the breaker threshold or the breaker is dead code" |

This maps onto **Diátaxis** (https://diataxis.fr): its **explanation** mode
holds what the other modes and the code do not: the *why*, the background, the
design context. **Reference** describes the machinery and is the most derivable
mode (in the limit, generatable from the code). **Tutorials** and **how-to
guides** are human-facing and carry authored value in their curation and
sequencing (high Factor 2 cost for a human), even when each step is derivable.

When a document owns a fact but is *mostly* derivable, the verdict is still
`keep-owns-facts`: **salvage the owned fact and route the derivable remainder**
to the trimming siblings (`/docs-hygiene:audit-noise`,
`/docs-hygiene:extract-ssot`). Never delete-and-lose.

## Audience: agent-facing vs human-facing

Factor 2 is paid by the reader, and the two reader classes pay very differently.

- **Agent-facing** (`CLAUDE.md`, `AGENTS.md`, `.claude/rules/`, skill bodies,
  agent prompts): an agent re-derives by exploring on demand, so retrieval is
  cheap, while a finite context budget makes low-signal, derivable context a
  standing tax on every session that loads it. The deletion bar is low;
  "an agent could just look" is usually decisive.
- **Human-facing** (onboarding, READMEs, tutorials, architecture explainers): a
  human cannot grep the whole codebase in a second; a good explainer or curated
  path saves every future reader real cost. The deletion bar is higher; weigh
  human derivation cost, not agent cost.

A document serving both audiences is classified for each; take the more
conservative (keep-leaning) verdict, and name the audience in the output.

## The empirical spot-test protocol

For a high-stakes or contested `delete` / `convert-to-pointer`, do not trust
this context's judgment of derivability: having read the document, it will
overestimate how re-derivable the answers were (a self-grade). Use a context
that never saw the document.

1. Spawn a **fresh-context, non-fork subagent**. When the audited file loads at
   launch (root `CLAUDE.md`, `AGENTS.md`, an unscoped `.claude/rules` file), it
   must be an `Explore` or `Plan` agent, the subagent types we rely on to start
   without those files, so the "fresh" run is not graded by an agent that has
   read the answer. A custom subagent with `omitClaudeMd` is not a substitute.
   Any other audited file may use any non-fork subagent.
   The subagent must not be shown the document and must not be spawned as the Agent tool's
   `fork` subagent type, which would carry this context's answers into the
   test. A skill's own `context: fork` frontmatter is a different mechanism and
   is not ruled out by this step.

   - **Pointer**: for which subagent types load which instruction files, and
     what a fork inherits, fetch
     <https://code.claude.com/docs/en/sub-agents#what-loads-at-startup> and
     <https://code.claude.com/docs/en/sub-agents#fork-the-current-conversation>
     live; the record is also in SKILL.md "Sources".
2. Give it the questions the document answers, or ask it to produce the
   document's key conclusions, using **only** native repository exploration. For a routing-only
   doc (pointers to other files), do **not** ask the fresh agent the doc's own trigger question
   (e.g. "what does this file tell you to read?"); ask for the substantive conclusions the
   downstream targets own.
3. Compare its output to the document:
   - **Converged** (it reproduced the conclusions from the code): derivable, so
     the `delete`/`pointer` verdict holds.
   - **Diverged or failed** (it could not get there, or got it wrong): the
     document owns something exploration could not recover, so **keep it**, and
     record what it owns.

Gate the spot-test by stakes: skip it for an obviously trivial derivable file
(a verbatim config restatement, an auto-generated index); run it whenever being
wrong about the deletion would cost a reader something real.

For a `convert-to-pointer` verdict, spot-tested or not, verify the recommended
pointer target exists before the verdict ships: one `ls` (or URL check) per
anchor, recorded in the rationale. A pointer at a nonexistent anchor is worse
than the doc it replaces.

**Deliberate-state precondition, every `delete` and `convert-to-pointer` that
recommends a change** (`convert-to-pointer (already satisfied)` is exempt). Run
`git log` on the file before the verdict ships, not only for empty files. A
commit that records a decision about the doc (a deliberate creation, an emptying,
a reset) is an owned fact (Factor 4). Where the recorded decision is the file's
state itself, the verdict is `keep-owns-facts`. Otherwise the verdict ships
provisional with the text `reverses a recorded decision`, is excluded from the
actionable subset, and the author decides.

### Inbound-reference precondition

This applies to the same verdicts as the deliberate-state precondition: every
`delete` and `convert-to-pointer` that recommends a change. Before the verdict
ships, search every tracked file for links to the audited doc, not only markdown:

```bash
git grep -n -F -e '<repo-relative path>' -e '<basename>'
```

Give no pathspec: a `'*.md'` pathspec would hide exactly the links this check
exists to find. When the basename is too common to search usefully (`README.md`),
search the repo-relative path and the parent directory plus basename instead, and
say so in the rationale.

- **List every hit** outside the audited file on the verdict's
  `Inbound references:` line, as `<path>:<line>`. Write `none` when nothing
  matched, so the line shows the check ran.
- **Non-markdown hit + `delete`**: the verdict ships provisional with the text
  `inbound references from non-markdown files`, and it is left out of the
  actionable subset. A systemd unit's `Documentation=` line, a script's usage
  text, a config value, or a code comment would break silently, because markdown
  link checks never read those files. The author decides whether to repoint each
  hit first.
- **Markdown-only hits + `delete`**: the verdict stays actionable, and the listed
  hits are the links the author must update or remove with the deletion.
- **`convert-to-pointer`**: the file stays at its path, so inbound links still
  resolve. List the hits; the verdict stays actionable.

## Keep-sample protocol

The spot-test above bounds false-deletes. A keep verdict can be wrong too, and
a sweep cannot spot-test every keep, so it samples.

- **Size and choice.** Draw every tenth `keep-owns-facts` verdict in lexical
  filename order, and at least one per batch ledger. The ten is a judgment
  number, not a measured one. `keep-as-derivation-cache` verdicts are not
  sampled: they are derivable by definition, so convergence there is expected.
- **Test.** Run the spot-test protocol above on each sampled doc.
- **Diverged** (the agent could not reproduce the conclusions): the keep is
  confirmed.
- **Converged** (the agent reproduced them): the doc goes back through the four
  factors with that result as evidence. If the re-grade is actionable
  (`delete` or `convert-to-pointer`), the verdict ships provisional, never
  confirmed-actionable, and the sample counts as overturned.
- **Record.** Write the sampled file list and each outcome beside the batch
  ledger when the sample is drawn, and report `<s>` sampled and `<o>` overturned
  in the aggregate line. A sample set that was not recorded is not reconstructed
  later.

## Worked examples

| Document | Factors | Verdict |
|---|---|---|
| A `.claude/rules/` file listing the public methods of a well-named class | Derivable (code); cheap; high drift (methods change); owns nothing | `delete` (agent-facing, full axe) |
| A root `CLAUDE.md` that only routes to `README.md`, CI headers, and rules files | Routing index (Factor 1 exception); launch-loaded, so it is what tells the agent where to look | `convert-to-pointer (already satisfied)`. Not actionable; count in aggregate |
| A doc whose `git log` shows a commit recording a decision about it. Case 1: an empty root `CLAUDE.md` deliberately emptied as an instruction-baseline reset. Case 2: a `docs/deploy-notes.md` restating config values, whose creating commit says it was kept on purpose | `git log` is checked before every `delete`/`convert-to-pointer` that recommends a change. The decision in the commit message is an owned fact (Factor 4 "decisions" class), though the file's mechanical history is derivable | Case 1: `keep-owns-facts`, the emptiness is the decision. Case 2: the verdict ships provisional, `reverses a recorded decision` |
| A `worker-notes.md` restating the values in `worker.env`, named by a tracked systemd unit's `Documentation=file:///opt/acme-worker/worker-notes.md` line | Derivable (config); cheap; high drift; owns nothing. `git grep -n -F -e worker-notes.md` across all tracked files finds the `.service` hit, which a markdown-only search would miss | `delete` ships provisional, `inbound references from non-markdown files`, with the `.service` hit listed |
| A skill's `templates/checklist.md` that the skill instructs agents to copy and tick | Runtime scaffold a component consumes, not a document; the four factors do not apply | `out-of-scope: functional artifact` (no verdict) |
| A hand-kept table restating a large generated OpenAPI spec, no regen script, no recheck trigger | Derivable; expensive; high drift; owns nothing; **no drift control** | `keep-as-derivation-cache` **demotes** → `convert-to-pointer` (point at the spec) |
| A doc explaining *why* the retry count is 3 (rate limit, past incident, breaker invariant) | Bare value derivable, but owns rationale + constraint + cross-cutting invariant | `keep-owns-facts` |
| An onboarding tutorial whose individual steps are each derivable but whose curated ordering teaches a newcomer the system | Steps derivable; human re-derivation cost high (curation is the value) | keep / `convert-to-pointer` (human-facing, higher bar) |
| A doc that repeats, near-verbatim, a section already living in another markdown doc | Not code-derivable, but doc-to-doc duplication | route to `/docs-hygiene:extract-ssot`, not a `delete` here |
