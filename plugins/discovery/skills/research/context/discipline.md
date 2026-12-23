# Research discipline: sources, recency, falsification, broad topics

Recipes and rationale behind the bars stated in the research skill's SKILL.md body. Companion file [`discipline-protocols.md`](discipline-protocols.md) covers the primary-source-first protocol, doc-index discovery, source-quality red flags, graceful degradation, confidence calibration, single-publisher facts, the joint-inference check, and observed failure patterns.
`<plugin-root>` below is the plugin directory that prefixes the `scripts/` paths in the research skill's SKILL.md body; write it out as that absolute path before running a command or writing a brief.

## Contents

- [Source tiers (canonical for this plugin)](#source-tiers-canonical-for-this-plugin)
- [Source-tier ratio (per claim)](#source-tier-ratio-per-claim)
- [Single-source first-party content claims](#single-source-first-party-content-claims)
- [Recency gate (for libraries, tools, CLIs, APIs)](#recency-gate-for-libraries-tools-clis-apis)
- [Falsification step (mandatory Phase 2 query)](#falsification-step-mandatory-phase-2-query)
- [Broad-topic auto-detect](#broad-topic-auto-detect)
- [Effort, source breadth](#effort-source-breadth)
- [Query scaling: floors are not targets](#query-scaling-floors-are-not-targets)
- [Per-gap fan-out (Phase 2)](#per-gap-fan-out-phase-2)
- [Corpus enumeration (Phase 0 recipe)](#corpus-enumeration-phase-0-recipe)
- [Tool-ecosystem Phase 3 fallback](#tool-ecosystem-phase-3-fallback)
- [Read-only `gh` forms](#read-only-gh-forms)

## Source tiers (canonical for this plugin)

| Tier | Source | Counts as |
|---|---|---|
| Tier 0 | Direct tool output captured this turn (`<bin> --help`, file Read, `gh api`, MCP tool result) | Strongest. Primary |
| Tier 1 | Official documentation **fetched this turn** with URL captured (vendor docs, GitHub source, language spec, RFC, upstream changelog; for a design pattern's definition, the canonical catalog page that defines it) | Primary |
| Tier 2 | Secondary synthesized (AI-synthesis answers, Stack Overflow, recognized author blog, vetted vendor blog) | Secondary, corroborator only |
| Tier 3 | Synthesis without grounding (training-data recall, vague "I remember reading," subagent return without primary citation) | Not acceptable for claim acceptance. Must promote to Tier 0/1 first |

**Canonical pattern sources.** For what a design pattern is, the primary is the source that defines it, not a vendor's docs and not the most-used template that applies it. A canonical catalog page fetched this turn with its URL captured (for example under `https://martinfowler.com/eaaCatalog/` or `https://www.enterpriseintegrationpatterns.com/patterns/`) is Tier 1 for the pattern's definition. The book behind it (the Gang of Four's *Design Patterns*, *Patterns of Enterprise Application Architecture*, *Enterprise Integration Patterns*, the DDD books by Evans, Vernon and Khononov) cited from training-data recall with no captured page is Tier 3 like any other recall. How many templates, samples or repositories use a pattern is evidence of adoption, never of correctness, and earns no tier. A recommendation built on the research follows the [recommendation-basis contract](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/recommendation-basis/README.md#grounding-bar).

**Scoped exception: a dispatched run of the research skill is not a Tier-3 subagent return.** The Tier-3 rule targets an ad-hoc subagent handing back synthesis with no captured primaries, and it stays in force for that. It does not reach a `discovery:researcher` run that executed this discipline and wrote every primary URL into the artifact: **the tier attaches to the artifact and the sources captured in it, never to the transport that carried the pointer.** Read literally without this exception, dispatch-by-default would demote every run to the tier criterion 1 refuses, and the skill's routing section would contradict its own gate. The exception is exactly as wide as its evidence: a return whose artifact does not carry the fetched primaries is Tier 3 like any other summary, and a missing or mismatched `preload_token` means the discipline never ran at all, so that run is discarded rather than tiered. A matching token is file-identity only. It does not prove preload fired; that is the `preload:` field.

## Source-tier ratio (per claim)

Every accepted claim has at least one Tier 0/1 source plus `research_corroborators` (default two; SKILL.md "Tunable defaults") independent corroborators of any tier. That is the floor criterion 4 checks; acceptance also needs HIGH (criterion 7), per ["Confidence calibration"](discipline-protocols.md#confidence-calibration) in `discipline-protocols.md`. The one exception to the floor is the next section.

**Anti-pattern:** three AI-synthesis citations of three different secondary blogs = 1 Tier 2 source, not 3. They're synthesizing from the same upstream pool. Count independent primary sources, not citation count.

**Track tool diversity per topic in the evidence table.** Two sources both from one synthesis tool / both from one search engine / both from one author's blog network = 1 corroborator, not 2.

## Single-source first-party content claims

Some claims can have only one publisher. A **first-party content claim** states what a vendor's or maintainer's own official page, file, changelog or help text says about its own product, or what a paper it published reports about that product (see "A paper's reported result can be a content claim" below). The content exists in one place, so searching for an independent second source finds only copies of it. Such a claim passes criterion 4 with no counted corroborator when all of these hold:

- **The claim states why only one publisher exists**, in the sidecar header's `single_source:` field. The verifier grades that reason; one that does not hold fails criterion 4 like any other uncorroborated claim.
- **A repost is not a second source.** A blog post, forum answer, mirror or synthesis answer that quotes or restates the page shares its pool. Record it with the page's `pool`, never count it, and keep the flag: a repost does not turn the claim into a corroborated one.
- **The primary is the named artifact itself, fetched this turn**, and it passes every run-owned row as any other primary does.

**A paper's reported result can be a content claim.** "Paper P reports X under conditions Y" states what P says, so it is a first-party content claim when P comes from the publisher authoritative on its topic: the publisher owns the product or system the result measures, such as an Anthropic paper on how Claude or its agents behave. The claim names P and carries the conditions Y as P states them (the model, setup and measure behind the result), and the `single_source:` reason also names P's publisher and the product it owns that P measured. A paper whose publisher does not own what it measured, such as one party's paper on another vendor's product, gets no flag: P is then one source for X, which needs two independent corroborators like any other claim, and a paper restating P's result is a repost under P's `pool`, not one of them. Either way, X stated as a fact about the publisher or its product is a separate claim, held to the behavior-claim rule below and ["Single-publisher facts"](discipline-protocols.md#single-publisher-facts) in `discipline-protocols.md`.

The claim's confidence is `HIGH (single source)` (see ["Confidence calibration"](discipline-protocols.md#confidence-calibration) in `discipline-protocols.md`), and the flag stays visible wherever the claim goes: the evidence table's Confidence cell, the sidecar header, the answer, and any synthesis built from it. A flagged claim may ground a code edit, and the record written beside that edit carries the flag. Inside the artifact, a restatement cites the claim's `id:` with the label beside it, and `<plugin-root>/scripts/check-restatement-labels.py` reports each line that names the ID without it (the artifact-shape file's "Restatements cite; they do not restate").

**A behavior claim is not a content claim.** What a product does when it runs (a default that takes effect, a limit it enforces, an error it raises) can be checked by a live probe or found in an issue report, so it still needs the full corroborator floor, whatever its docs page says. A content claim about a page and a behavior claim drawn from that page are two claims: split them, and only the content claim can carry the flag.

**A content claim is not a single-publisher fact.** Its subject is the named artifact, not the publisher, so it carries no `subject_pool` and the cap in ["Single-publisher facts"](discipline-protocols.md#single-publisher-facts) does not apply to it, even though its one source is the publisher's. When the artifact states the publisher's own pricing, roadmap, internal metrics, or how its product behaves or performs, "the artifact says X" can carry the flag, while X as a fact about the publisher or its product is a separate claim under ["Single-publisher facts"](discipline-protocols.md#single-publisher-facts) and is never accepted on the publisher's word alone.

## Recency gate (for libraries, tools, CLIs, APIs)

When the topic touches a library, tool, CLI, API or framework that ships releases, one Phase 1 or Phase 2 query fetches the latest upstream changelog or release notes this turn and confirms the claims are current as of it. Acceptable forms: `gh api repos/<owner>/<repo>/releases/latest`, `<plugin-root>/scripts/fetch-docs.sh --cache --profile generic` on a raw `CHANGELOG.md` URL, the vendor's "What's New" page. When the changelog or release notes are a docs page, read the page itself through the docs lookup, `<plugin-root>/scripts/fetch-docs.sh --cache` per `<plugin-root>/reference/docs-lookup-procedure.md`, not a WebFetch summary of it. The windows below bound how stale a cited doc may be before this cross-check is required; each is a default the run resolves from its key (SKILL.md "Tunable defaults"); a dispatched run takes the values from the envelope's `Research config:` line. A stable project whose latest release is older than the window still passes once that release is confirmed to be the current one.

**Tightening tiers:**

| Topic class | Recency gate |
|---|---|
| Very active project (weekly releases, breaking changes, security-sensitive) | 14 days (`research_recency_active_days`) |
| Standard library / tool / CLI / API | 30 days (`research_recency_standard_days`) |
| Tool- or vendor-specific architecture guide (a cloud provider's reference architecture, a framework's architecture docs) | 90 days (`research_recency_guide_days`) |
| Pattern definition or canonical pattern book (GoF, PoEAA, EIP, DDD, SOLID, Hexagonal) | No recency gate, since a definition doesn't drift. Tool-specific advice built on it does, and takes its own row |

**Major version bump invalidates prior docs.** When the upstream repo moved `x.y.z` → `(x+1).0.0` since the doc was last updated, treat all prior docs as suspect, including first-party docs, which routinely lag a major release. Re-verify every behavior claim against the new release notes regardless of doc age.

**This gate dates claims, not sources.** A current claim passes it however old the sources behind it are. The source side is criterion 13: every source records `published:` and `applies_to:`, and a source that does not cover the claim's target version is `historical` and not counted. Recipe: the artifact-shape file's sidecar header.

## Falsification step (mandatory Phase 2 query)

Exactly one Phase 2 query attempts to falsify the leading hypothesis from Phase 1.

**Falsification query patterns:**

- For a claim "X is canonical": query `"X deprecated"` or `"X replaced by"` or `"X removed in version"` or `"alternative to X"`
- For a claim "X supports Y": query `"X does NOT support Y"` or `"X Y incompatible"` or the upstream issue tracker for Y limitations
- For a claim "use X for Y": query `"why X is bad for Y"` or `"X anti-pattern"` or a recognized author's critique
- For a claim "the convention is X": fetch the upstream maintainer's own latest writing or the project's own CHANGELOG to check whether the convention shifted

**Why mandatory, not advisory:** without an explicit "try to break it" step, every Phase 2 query confirms Phase 1 by accident. Confirmation bias is the default behavior, so falsification has to be enforced. Falsification cannot be retroactive: it must be a deliberate "try to break this" query, not a query that happens to surface contradicting evidence.

## Broad-topic auto-detect

When the research topic matches any trigger below, double all phase minimums:

| Trigger | Example topic |
|---|---|
| 2+ vendors / 2+ tools / 2+ products named | "tool A vs tool B vs tool C memory conventions" |
| 3+ proper-noun product names in topic | "ORM + event store + messaging library integration" |
| Comparison topic ("X vs Y", "X or Y", "best of X/Y/Z") | "identity server A vs identity server B" |
| Multi-platform topic ("works on Windows, macOS, Linux") | "polyglot version manager comparison" |
| Migration / rebrand / convention-change topic ("from X to Y", "replaces X", "deprecates X") | "config format X replaces format Y" |

**Doubled minimums:** 6+ queries per phase (standard: 3+), 12+ queries total (standard: 9+), 5+ distinct tool types across the topic (standard: 4+ across the topic, 3+ per phase), 4+ independent Tier 0/1 sources per claim (standard: 1+).

**Why:** multi-vendor topics have N times more drift surface. Each vendor ships its own changelog cadence, docs site, and naming-convention shifts. Single-vendor minimums under-cover the cross-vendor edges where hallucinations concentrate.

## Effort, source breadth

Effort scales **source breadth**, not outcome-gate honesty. Default `high` (and `xhigh` / `max`)
is the current full Phase 0 through Phase 3 workflow, plus conditional Phase 4. Task size never
trims phases; only the Effort table in the skill body does.

Criteria that need a skipped phase are N/A at that effort. Criteria that still apply still bite,
including the coverage-ledger script verdict when Phase 0 wrote a ledger, and Phase 2
falsification at every level that runs Phase 2. Name skipped phases in the artifact and report so
a narrower run is not mistaken for a complete one.

**The Effort row is the ceiling over [Broad-topic auto-detect](#broad-topic-auto-detect).**
Doubling still applies to a phase the table actually runs at its floor (Phase 1 at every
level that runs it; Phase 2 at `medium` and above). Skipped phases stay skipped, and Phase 2
at `low` stays the one falsification query, even when the topic would otherwise double every
phase to 6+ queries.

## Query scaling: floors are not targets

The per-phase minimums (3+ standard, 6+ broad-topic) are floors to start from, not targets to stop at. The query count is a function of the open-question count: a flat per-phase number would stop a run while numbered gaps are still open.

| Phase | Query count |
|---|---|
| Phase 1 | ≥3, a broad seed; the floor genuinely applies because you don't yet know the gaps |
| Phase 2 | one per numbered gap + one per numbered conflict + the mandatory falsification query (≥3, no cap) |
| Phase 3 | one per remaining gap after Phase 2, against preferred-source / tool-ecosystem authorities (≥3) |
| Phase 4 | one per still-open gap or LOW-confidence claim, until all reach HIGH |

Depth scales to the topic's actual open-question surface, not to a higher flat floor. A simple topic with 3 gaps runs ~3 Phase 2 queries; a gnarly one with 9 gaps runs 9.

## Per-gap fan-out (Phase 2)

A single topic with many gaps otherwise runs them one after another against one worker's turn
limit. The research deep tier splits only topics that share no claims, so gaps that share a
source stay in one run by design. This step is where those gaps fan out.

**When.** All three hold: the dispatch prompt says `Capability flags: nested spawning available`,
the `Agent` tool is actually present, and the Phase 1 list (or the brief) carries two or more
numbered gaps. Otherwise run the gaps one after another: slower, same coverage.

1. **Group, then assign.** Gaps that point at the same primary go to one worker; every other gap
   gets its own. Cap the fan-out at 5 workers, grouping further past that. Done when every numbered
   gap has exactly one worker.
2. **Brief each worker to gather, not to judge.** Use a generic subagent, not another
   `discovery:researcher`, whose preload would rerun the whole discipline under its own `maxTurns: 100`
   backstop. The brief carries its gap numbers and text verbatim, the leading hypothesis, the target
   version, the source categories to try, and the fetch recipe under ["Primary-source-first protocol"](discipline-protocols.md#primary-source-first-protocol) in `discipline-protocols.md`, with `<scratch>` set to a directory inside this run's memory slice. It returns, per
   gap, each source's URL, its on-disk artifact path, the quoted span, and what the source measures.
   It returns no verdict. The brief also carries one line: `Credentials: verify presence only, never
   read or print a value; rule and forbidden commands: <plugin-root>/reference/parent-contract.md,
   Credentials stay unread`, with `<plugin-root>` written out as an absolute path. Done when every worker is dispatched in one turn.
3. **Keep the falsification query yourself.** It tests the leading hypothesis the whole run rests
   on, so it never goes to a gap worker.
4. **Merge, then confirm.** Append each worker's fetches to the fetch log. A worker's return is
   Tier 3 until you confirm it (see "Subagent return = Tier 3 by default" under ["Observed failure patterns"](discipline-protocols.md#observed-failure-patterns)): read each cited primary's
   on-disk artifact yourself before counting it as Tier 0/1. Done when every cited primary is
   either confirmed or recorded as unconfirmed.
5. **An empty return leaves the gap open.** A worker that found nothing for a gap leaves that gap
   in the Phase 2 output; the merge never closes a gap its worker did not answer.

Phases stay sequential ("Phases must be sequential" under ["Observed failure patterns"](discipline-protocols.md#observed-failure-patterns)); this is parallelism inside Phase 2.

## Corpus enumeration (Phase 0 recipe)

Query scaling above answers *how deep*. This answers *how wide*, and it is the other half: a run can hit every query floor, close every numbered gap, and still have silently covered eleven of a plugin's thirty-nine skills. Gaps are found by searching; a bounded corpus is knowable before searching, and anything knowable up front that is discovered late was skipped.

**Step 1: decide whether the corpus is bounded.** Bounded means finite and enumerable *before* the first query: every skill in a plugin, every endpoint in an API reference, every rule in a linter catalogue, every release between two versions, every vendor named in a comparison. Unbounded means there is no such set: "is this approach sound?", "what are the tradeoffs". Record the verdict in one line either way; an unrecorded verdict becomes an unexamined assumption that the corpus was unbounded, which is the convenient answer.

**Step 2: enumerate from an exhaustive surface.** The enumeration source decides the ledger's ceiling, so it must be complete by construction, not by luck:

| Corpus | Exhaustive surface | NOT exhaustive |
|---|---|---|
| Pages of a doc site | `sitemap.xml` / `sitemap_index.xml` | `llms.txt` (curated, deliberately partial), site search |
| Files in a repo | `git ls-tree`, `gh api .../contents` | a code-search hit list |
| Releases / versions | `gh api repos/<o>/<r>/releases`, tag list | a changelog page's visible entries |
| API surface | the reference's own index or an OpenAPI document | search results for endpoint names |
| A named finite set (vendors, options) | the naming source itself: the prompt, the comparison, the spec | "top N" listicles |

A ledger built from search results inherits exactly the blind spot the ledger exists to close. When no exhaustive surface exists, say so in the ledger. The corpus is then *unbounded in practice*, and coverage is reported as a Gap rather than claimed.

**Step 3: write the ledger before the first query**, into the same memory slice as the artifact, as `research-checklist.md`:

```markdown
| # | Corpus item | Depth criterion | Done |
|---|-------------|-----------------|------|
| 1 | skills/foo/SKILL.md | frontmatter + routing section read end to end | [ ] |
| 2 | skills/bar/SKILL.md | frontmatter + routing section read end to end | [ ] |
```

**The depth criterion is per-item and fixed at enumeration time.** Per-item, because "covered" differs across a corpus: a config reference needs its defaults table read; a 900-line spec needs one section. Fixed up front, because a criterion written after the results are in drifts down to whatever the run managed, which is self-certification with extra steps. Write criteria you can grade from the artifact: "its `frontmatter` section read end to end", never "researched" or "understood".

**Step 4: mark rows as their own criterion is met**, and let the script grade the ledger: `<plugin-root>/scripts/check-coverage-complete.sh <ledger>` (or the `.py` twin) exits 0 only when every row is marked, non-zero otherwise, and 2 when the ledger cannot be parsed at all. Outcome-gate criterion 11 cites that exit status rather than a reading of the table, because the context most motivated to call the table finished is the one that would be reading it. A checker that could not run is a FAIL, never a hand-grade.

**Narrowing is legitimate; quiet narrowing is not.** If enumeration turns up more than the budget covers, cut the corpus explicitly and record what was cut and why. A 12-row ledger over a 40-item corpus is a scoped answer a reader can act on, while 40 rows with 28 unmarked is an unfinished one. Enumerating only what you already intended to reach produces a ledger that passes the gate and means nothing.

## Tool-ecosystem Phase 3 fallback

When no preferred-source author covers the topic's domain (typical for tool-ecosystem topics: AI coding tools, MCP servers, CI-platform specifics), Phase 3 cites all three:

1. **Official maintainer**: the vendor's own social / GitHub / blog
2. **Upstream repo changelog or releases**: `gh api repos/<owner>/<repo>/releases` or a raw `CHANGELOG.md` fetch this turn
3. **One recognized industry authority**: a named practitioner recognized in the domain for their own work (a canonical book or catalog, a maintained project). Votes, stars and search rank make a post popular, not authoritative

## Read-only `gh` forms

Search and read GitHub with forms that cannot write: `gh search issues`, `gh search prs`, `gh search code`, `gh search repos`, `gh issue view`, `gh pr view`, and `gh api` with the query in the URL and no `-X`, `-f` or `-F` flag (`gh api 'search/issues?q=<terms>'`, `gh api repos/<owner>/<repo>/releases`). The reason is the operator's permission list, not the API: `gh api -X GET search/issues -f q=...` reads nothing more than the URL form does, but it matches ask rules such as `Bash(gh api -X *)` and `Bash(gh api * -f *)` written to catch API writes, so every search prompts the operator.
