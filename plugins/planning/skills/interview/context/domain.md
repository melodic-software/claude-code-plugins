# Domain terms

Read before writing the first question that relies on a domain term. It is the one home for the
glossaries, `domain_docs`, agreeing a term, and the domain probes. The probes run in any session;
the two writes (the inline vocabulary update and the ADR handoff) run in engineering sessions only,
so a general session never edits a project glossary or proposes an ADR.

**Three glossaries, and who writes each.** The *session shorthand* is the ledger's list of this
session's own codes and coinages ([`question-shape.md`](question-shape.md) "Plain names"); the
interview writes it and it goes with the ledger. The *project glossary* is the project's ubiquitous
language, owned by `/domain-driven-design:ubiquitous-language` (if enabled); the interview writes an
agreed term to it only through the inline vocabulary update below, never in batch at the end. The
confirmation's Terms and ADRs part lists what this session added to, renamed in or removed from it,
and a rename lands as its own reviewed change. The glossary read leaves one line under the ledger's
`## Glossary lookup` (the glossary and the terms it held or lacked, `none found` with the paths
searched, or `off (domain_docs)`), which the Step 4 cross-check requires.

**Whether the interview writes them (`domain_docs`).** Take it from SKILL.md's `## Pre-computed context` line, which
`setting.mjs` resolves per [`config.md`](../../../reference/config.md) "Convention-home keys" (no
`userConfig` layer; default `ask`); when it reads `unresolved`, walk those layers yourself.
Report the value and its layer in one line. `ask` (default) asks once per term or ADR-worthy
decision, as a registered question, before invoking the writer; `auto` writes the glossary entry
and hands decisions to the ADR skill; `off` writes neither and records the term or decision in the
resolving row's resolution. Unattended runs never write ADRs and always record candidates for owner
sign-off. A session request ("don't touch the glossary") overrides it.

**Agree a term where it first appears.** Nothing is asked about terms before round 1. The question
that first relies on a sourced term defines it in its Context with its source, and writing its
round adds the term's `proposed` row to `## Terminology matrix` ([`loop-decision-tree.md`](loop-decision-tree.md) "Terminology
matrix"). Once answers settle a term, restate it with its definition in one line atop the next
message ("Term: billing account, the household that pays for several members (your answer to Q3, who
pays). Confirm or correct it."): a question registered at ask-time
(`- Q<N> | open | round <N> | Agree the term billing account? |`); mark the matrix row `agreed` and
resolve the row only when the user confirms, so the register gate holds an unagreed term. A row still
`proposed` at Step 3 is confirmed under the confirmation's Terms and ADRs. A qualified name citing its
clash is a sourced term ([`term-clash.md`](term-clash.md)). A definition this session coins has
nothing to cite, so it gets no row and no `Basis:` claim: record it in the shorthand glossary and ask
the user to agree it in a withheld question in the round that first needs it, its `Withheld:` line
saying the definitions are the session's own, each Context line labeled `judgment`. Write a term only
once agreed: in an engineering session through the inline vocabulary update; otherwise the matrix
keeps it and the durable output carries it (the Brief's `### Constraints`, or the summary).

**Probes during the rounds:**

- **glossary challenge**. Two triggers share one response, a probe: any domain term the user uses two ways, and any term that collides with an existing definition
- **domain scenario exploration**. Test where one concept ends and the next begins with a concrete case of your own making ("a member returns one volume of a two-volume loan: is the loan open or closed?")
- **scenario comparison**. When two or more candidate terms or models compete for one question, or the user asks, put one in the question's Context: scenarios as rows, candidates as columns, the sentence each forces, then where each helps, where the choice makes no difference, and what each costs ([`scenario-comparison.md`](scenario-comparison.md))
- **scenario walk**. When the user calls something unclear, or a question rests on a term the glossary lacks or uses two ways, offer (never force) numbered scenarios inside one question's Context, each ending with its recommendation and the term or rule it forces, answered per scenario ([`scenario-comparison.md`](scenario-comparison.md) "Scenario walk")
- **inline vocabulary update** *(engineering, per `domain_docs`)*. When the user confirms a term's restatement, invoke `/domain-driven-design:ubiquitous-language curate` (if enabled); otherwise the matrix keeps the term. That skill owns placement, file shape, canonical terms and rejected synonyms; the interview resumes after it
- **ADR** *(engineering, per `domain_docs`)*. Each round's Decision record step ([`loop-decision-tree.md`](loop-decision-tree.md) "Rounds", item 8) hands every resolved decision about the system that weighed a real alternative to `/architecture:adr` (if enabled) via the Skill tool, which owns the admission test, convention discovery and the write; the interview carries no copy of the test. Without that plugin it is an ADR candidate in its register row. Either way each answered decision gets its `## ADR outcomes` line, which the Step 4 cross-check requires

**A term that clashes with an existing concept.** When a term the interview asks about clashes with
one the code or glossary already names, recommend a qualified name of your own, so the user never
adds the qualifier; once agreed it is written through the inline vocabulary update, under
`domain_docs` ([`term-clash.md`](term-clash.md)).
