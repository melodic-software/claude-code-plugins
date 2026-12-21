# Research discipline: primary-source protocol, calibration, and inference

Protocols, calibration rules, and observed failure patterns behind the bars stated in the research skill's SKILL.md body. Companion file [`discipline.md`](discipline.md) covers source tiers, source-tier ratio, single-source first-party content claims, the recency gate, falsification, broad-topic auto-detect, effort breadth, query scaling, per-gap fan-out, corpus enumeration, tool-ecosystem fallback, and read-only `gh` forms.
`<plugin-root>` below is the plugin directory that prefixes the `scripts/` paths in the research skill's SKILL.md body; write it out as that absolute path before running a command or writing a brief.

## Contents

- [Primary-source-first protocol](#primary-source-first-protocol)
- [Machine-readable doc-index discovery](#machine-readable-doc-index-discovery)
- [Source-quality red flags](#source-quality-red-flags)
- [Graceful degradation (missing tools)](#graceful-degradation-missing-tools)
- [Confidence calibration](#confidence-calibration)
- [Single-publisher facts](#single-publisher-facts)
- [Joint-inference check](#joint-inference-check)
- [Observed failure patterns](#observed-failure-patterns)

## Primary-source-first protocol

The "top of Google" is a ranking artifact, not an authority signal. SEO content farms outrank authoritative sources. The defense: never let the SERP be the source. Three steps per claim.

1. **Name the canonical home before searching**: the official docs site / repo / spec / changelog that owns the answer. If the consuming project ships a per-ecosystem source mapping or preferred-sources roster (check its `CLAUDE.md` and rules), use it; otherwise identify the ecosystem's official docs site, package registry, and upstream changelog yourself. Probe for a published doc-index first per "Machine-readable doc-index discovery" below, and walk the artifact ladder below before concluding the answer is not there.
2. **Fetch it directly**, with whatever direct-fetch tool is connected this session. Discover what's available from your tool list, the injected MCP server-instruction blocks, and the project's MCP registry; don't hard-depend on a specific server. Fetching the canonical home directly bypasses ranking entirely.
3. **Synthesis + SERP discover and corroborate only**: find the canonical home when unknown, surface independent corroborators. A synthesized answer points you at the source; it is never the terminal source for an accepted claim.

**The same claim is published at several depths, so walk the artifact ladder top-down.** A search order for locating a claim's specifics, not an authority order: the [source-tier table](discipline.md#source-tiers-canonical-for-this-plugin) in `discipline.md` ranks authority, and the [recency gate](discipline.md#recency-gate-for-libraries-tools-clis-apis)'s changelog cross-check stays unconditional at every rung. (The doc-index probe below enumerates *pages*; this ranks *artifact classes*.) Step 1 is not satisfied until the topmost rung that exists for the claim has been fetched. Descend past a rung on exactly three grounds, each recorded: the probe showed **the rung does not exist** for this claim class (rung 1 is routinely absent, see the rung list below); the rung exists and was **fetched and searched** and does not carry the claim; or the escalation ladder below failed on it, which makes it an enumerated Gap, not a silent descent. **A probe locates a rung; it does not grade one.** A title, an index entry, or a search snippet is enough to establish that a rung is *there* and never enough to conclude it lacks the claim. The section you were chasing is exactly what a snippet omits, so probe-only descent is how a system card gets walked past with every gate still passing.

**Nonexistence needs an exhaustive surface, not a no-hit.** A search that returned nothing, a curated `llms.txt`, and a guessed URL are all deliberately non-exhaustive, and the doc-index table below says so of `llms.txt` in as many words, so a miss on any of them is silence, not evidence. **But an exhaustive surface is exhaustive only for the artifact class it indexes and the host it covers, and one of them is rarely the whole inventory.** A docs `sitemap.xml` enumerates that host's *pages*, which is exactly what the table below says, while the ladder is ranking artifact *classes*, so a publisher that ships model cards as PDFs its sitemap omits, parks them on an asset or download host, or keeps them outside the docs tree leaves a clean scan of any one surface **silent** about rung 1 rather than negative on it. `probed-and-not-existing` is therefore earned two ways and no others. Either the surfaces checked **together** cover every first-party surface where an artifact of *that class* plausibly lives, namely the docs `sitemap.xml` (or its index), the in-repo docs tree, a releases or asset listing, the download/asset host, and a sibling first-party domain the publisher itself links to, or **the publisher declares its own chosen inventory complete** for that class. *Plausibly, for that class* is the bound and it is a real one: this is the surfaces the class actually uses, never every surface imaginable, so a claim class a publisher only ever ships in-repo is settled by the tree alone. Short of either, the rung is **unresolved**, which is a Gap carrying the discovery surfaces checked and the ones left unchecked, the same enumeration any absence claim owes. Recording unresolved as nonexistent is the shallow walk wearing the new vocabulary, and it is the one substitution that would make this outcome worse than the two-value version it replaced. **"No deeper artifact exists" is an absence claim like any other.** Unprobed, it is the assumption that produces the shallow walk this ladder exists to prevent, and it lets a landing page pass itself off as the top. Discovering a deeper rung and sourcing from a shallower one anyway is the same failure with a receipt attached. The ladder applies to every publisher's own artifacts: a vendor's, an OSS maintainer's, a standards body's.

1. The deepest technical artifact the vendor ships for that claim class. For a model / benchmark / eval claim, the **system or model card**, often a PDF; for a library-behavior claim, the source itself (per "Source code as spec"). Carries methodology, conditions, and per-run numbers. Many claim classes have no such artifact, and then rung 2 is the top
2. Platform / API reference: normative behavior, parameters, limits
3. Product docs: feature-level description
4. Changelog / release notes: what changed, when
5. Announcement / news post: the **headline** number only
6. Third-party

**An announcement is the shallowest rung that still carries the claim.** It states the headline figure; the specific run, its conditions, and its methodology live at rung 1. Checking an announcement, an intro page, and a couple of searches, then reporting the figure as unsourced, is a ladder that was never walked.

**Authoritative is not a waiver for corroboration.** Even the canonical doc still needs the full corroborator floor and a freshness check; the one exception is a claim about what the doc itself says, or what a paper reports about its own publisher's product, under ["Single-source first-party content claims"](discipline.md#single-source-first-party-content-claims) in `discipline.md`. First-party docs routinely lag major releases. When the topic post-dates a major version, cross-check the canonical doc against the upstream changelog/release and treat any lag as a conflict to resolve. A fact only the publisher itself can state has no independent corroborator to find, so it is reported as "Single-publisher facts" below sets out, never accepted.

**Escalate on block, never downgrade.** A direct-fetch 403/429 means wrong fetcher, not vanished source. Escalation order: (1) a headless-browser URL reader if connected; (2) a managed scraping tool if available; (3) a synthesis tool forced to the blocked domain (domain-filter option). Only after those fail, fall back to secondary sources, and document the gap.

**A size failure is the same trigger.** Rung-1 artifacts can be large, whether a model card or spec PDF, a long HTML specification, an API reference, or a source file, and an in-context fetcher may reject one for its size or return only part of it. Escalate by moving the fetch out of context.

- **Pointer**: when deciding whether a WebFetch result covers the whole page, fetch [tools reference: WebFetch tool behavior](https://code.claude.com/docs/en/tools-reference#webfetch-tool-behavior) live.

**An upstream docs page goes through the docs lookup**: `<plugin-root>/scripts/fetch-docs.sh --cache` per `<plugin-root>/reference/docs-lookup-procedure.md`. It writes the page to a file, checks it is the page asked for, records a page it cannot read whole as `unread` with a reason, and caches the bytes for other sessions. Cite the manifest's `validated` and `age_seconds` with the source. An `unread` page is a block: walk the escalation order above. A negative claim or any other verification read takes `--max-age 0` and the raw reads in the procedure's step 6, because cached bytes are not a fetch this turn. Every other artifact (a PDF, a spec, a source file) takes the three steps below.

1. **Download** to the session's scratch dir with any available downloader, failing loudly on an HTTP error instead of saving the error body as the document:

   ```bash
   dir=$(mktemp -d "<scratch>/fetch-XXXXXX")
   url='<url>'
   curl -fsSLg -D "$dir/headers" -o "$dir/<claim-slug>-<url-digest>" "$url"
   ```

   Four properties of that recipe are required, and each one is a failure someone has already shipped.

   **The URL is data, never command source, so single-quote it.** `$(…)` and backticks are legal characters in a URL path, and inside *double* quotes the shell expands both before `curl` ever runs, so pasting a discovered link into a double-quoted string executes whatever a hostile page put in it. Single quotes suppress every expansion, which also covers the `&` that would otherwise be a control operator truncating the URL and running the remainder. Single quoting cannot carry a literal `'`, so percent-encode that one character as `%27` before the URL goes in the string. Never interpolate the raw link into the `curl` line itself. **`curl` needs the same treatment separately**: `{}` and `[]` are legal URL characters that `curl` reads as its own sequence-and-range syntax, and shell quoting does nothing about that. It would expand one URL into several requests writing over a single `-o` path, leaving a plausible artifact fetched from the wrong expanded URL. `-g` (`--globoff`) turns that off, so the URL is data to `curl` as well as to Bash (pointer: [curl man page: --globoff](https://curl.se/docs/manpage.html#--globoff)).

   **Download extensionless; settle the type afterwards.** Naming the file by type up front is circular. The path has to exist before `curl` runs, but the type is only known from the response that same command produces, and `-D` writes headers, it cannot retroactively rename an already-chosen output path. Guessing `.pdf` mislabels an HTML spec or a source file and sends step 3 down the wrong branch; re-fetching to learn the type costs a second full transfer of a large or single-use signed download. So the artifact lands with no extension, `-D "$dir/headers"` captures the response headers from the one transfer, and step 2 branches on what the completed download actually is. Nothing needs renaming.

   **Uniqueness rides the directory, not the filename.** Phases launch queries in parallel against a shared filesystem, so a fixed `doc` name lets one worker overwrite another's artifact mid-validation and cite the wrong document; a claim slug alone collides the moment one claim is chased across two URLs; and the full claim-plus-URL stem still collides when two parallel queries chase the same claim to the same URL. A per-invocation `mktemp -d` closes all three at once. It has to be the directory because this recipe always ends a `mktemp` template with its `X`s: a suffix after them (`…-XXXXXX.<ext>`) is not portable, and under `&&` chaining a rejected template means `curl` never runs, so a directly downloadable artifact gets escalated or filed as a Gap on the strength of a shell error. The stem survives on the filename for diagnosis only: it is what tells a later reader which claim and which URL a scratch directory holds.

   - **Pointer**: when deciding where the `X`s of a `mktemp` template may sit, fetch [FreeBSD mktemp(1): DESCRIPTION](https://man.freebsd.org/cgi/man.cgi?query=mktemp&sektion=1#DESCRIPTION) live.

   **`--fail` (`-f`) is not optional.** Without it a 4xx/5xx body lands as a "downloaded" file that then fails extraction and reads as an unreadable primary.

   Carry that exact allocated path through steps 2 and 3.
2. **Confirm the file is the artifact before parsing it.** `--fail` cannot catch a protected endpoint that answers 200 with a login, consent, or bot-challenge page. **The recorded `Content-Type` is corroborating evidence, never the confirmation itself, and its absence is never a rejection.** It cannot confirm, because a login wall, a consent interstitial, a bot challenge, and the spec you wanted are all `text/html`. Accepting the type as confirmation is exactly how a challenge page gets grepped as a reached source and yields a false absence. It equally cannot *refuse*: servers routinely ship a valid PDF or source archive as `application/octet-stream` or with no useful type at all, and treating that as a failed confirmation throws away a complete local download and sends the run back through fallbacks that will fail on the same large file, reporting as unreachable an artifact already sitting on disk. **A strong signature or artifact-specific marker confirms on its own**, whatever the server said the type was. Confirm against markers specific to the artifact. For a binary type, its magic bytes (a PDF starts `%PDF-`); for a text-shaped one, content the real document must carry and a challenge page cannot: its expected title or top-level headings, the section the claim is being chased into. Then reject the challenge shapes affirmatively: a `<form>` asking for credentials, a consent **interstitial** standing in place of the artifact, a CAPTCHA or bot-check body, a payload a small fraction of the artifact's plausible size. **A cookie or consent banner sitting alongside a document whose expected title, headings, and body are all present is not a challenge shape**. It is furniture on the real page, the confirmation already succeeded, and rejecting on the banner alone sends a complete document back through fallbacks that return the same banner and ends in "unreachable" for a page you have already read. The test is whether the consent surface *replaces or gates* the artifact, not whether it appears in the markup. A mismatch, or a confirmation you cannot make, is a block, not a size failure: route it back through the escalation order above, all of it, in order, and do not count this recipe as having run.
3. **Extract, confirm the text is searchable, then cite**, branching on the type step 2 confirmed. An HTML, plain-text, or source artifact is **already searchable on disk**: grep it directly, and strip tags only if the markup drowns the match. Treating one as an unreadable binary is how a run reports "unreachable" about a complete document it already has. A binary artifact needs text out with whatever the machine has (for a PDF, probe for a local extractor such as `pdftotext`; else a PDF library in an available interpreter; else a connected parse/scrape tool that extracts server-side). An extractor exits 0 on a scanned or image-only PDF and returns nothing: **empty or garbled output is a failed extraction, not an empty document.** Check the text is usable before searching it: a plausible length for the artifact's size, expected headings present. If it is not, try another extractor, then OCR, then the escalation order above; grepping unusable text manufactures a false "not found" about a source nobody read. Only then grep and cite the section the claim lands in.

**"Unreachable" is reserved for exhaustion, and there are two ways to exhaust.** Extraction that failed after the escalation rungs also failed is one. Acquisition that failed through every rung is the other: a source that answers the direct fetch and every escalation fallback with a login, challenge, or block never yields an artifact to confirm, and once that full walk is recorded it is unreachable too, which is what lets criterion 9 descend past a genuinely protected rung and the Gap row name it. An unconfirmed download alone proves neither: it says nothing about the source until the escalation order has actually been walked. And the opposite mistake costs just as much: an artifact that was confirmed, extracted into usable text, and searched is a reached source even when the claim is not in it. It belongs in the checked set of the enumeration, and the finding is *"not found in [that artifact]"*, never "unreachable", which would file a source you read as one you never opened.

**Negative claims need the primary fetched this turn, and ship their enumeration.** "X is undocumented / removed / unsupported" requires fetching the canonical doc this turn and confirming absence. Absence in training data ≠ absence in current docs. Never publish "unsourced" / "unsupported" / "not found" bare: publish the enumeration, *"not found in [the sources actually checked]; unchecked: [the sources not reached]"*. An absence claim is only as strong as the set it was checked against, and naming the unchecked set is what lets a reader close the gap in one step instead of a round trip.

## Machine-readable doc-index discovery

When the topic centers on a specific library / framework / site, probe for a published index before crawling by hand. **Probe-if-present**: absence is normal; fall through to the next. Each is a `{base}`-relative path on the canonical home.

| Probe | Path | Nature | Use for |
|---|---|---|---|
| `llms.txt` | `/llms.txt` (or `/.well-known/llms.txt`) | The site's own markdown index for LLMs; what it holds: [llms.txt: proposal](https://llmstxt.org/#proposal) | Try first: fast orientation + page prioritization; not completeness |
| `llms-full.txt` | `/llms-full.txt` | Full doc content inlined | One fetch for a deep read of the whole curated set |
| `sitemap.xml` | `/sitemap.xml` | **Exhaustive for that host's listed pages**, every URL it carries; silent about assets it omits and about any sibling first-party host. Per-file limits: [sitemaps protocol: index files](https://www.sitemaps.org/protocol.html#index) | Completeness over one host's pages, enumerate them all. Not an artifact inventory: see the absence rule above |
| `sitemap_index.xml` | root | Index of child sitemaps, for a site split across several files | Large sites: follow the index to each child |
| `robots.txt` `Sitemap:` directive | `/robots.txt` | Names the sitemap location when non-default | Locating a non-default sitemap |
| `.md` page variant | append `.md` to a page URL | **Platform-specific**, native on some doc platforms; absent elsewhere | Markdown of one page without an HTML parse. Probe first |
| In-repo docs tree | `gh api repos/<owner>/<repo>/contents/docs` or `git ls-tree` | Tier-0 enumeration when docs live in a Git repo | Doc source is a repo, not a site |
| Changelog feed | RSS/Atom, or `CHANGELOG.md` / releases | Release/change stream | Feeds the [Recency gate](discipline.md#recency-gate-for-libraries-tools-clis-apis) in `discipline.md` |

**Curated ≠ exhaustive: the completeness trap.** Treat `llms.txt` as a selection, never a full list; using it alone for "go through every page" silently drops whatever was omitted. For full coverage, **sitemap enumerates, llms.txt prioritizes**.

## Source-quality red flags

Down-rank or refuse to cite:

- Domain names that aggregate / repackage other content (sites that summarize without primary research)
- "Top 10 best X" listicles with no author named
- Articles where every claim links to other listicles (no terminal primary source)
- Vendor-comparison pages on a vendor's own marketing site (marketing copy, not technical doc)
- A source with a material connection to what it recommends (employed by, paid by, sponsored by, or selling what it recommends): label it `incentive` in its Sources cell. It corroborates; it is cited as the authority only when independent outcome evidence backs the claim. Official docs, source code and changelogs take no such label for how their own product behaves and stay Tier 1; a first-party content claim is judged under [Single-source first-party content claims](discipline.md#single-source-first-party-content-claims)
- "AI-generated content" markers / disclaimers: treat as Tier 3 unless verified against Tier 0/1

Prefer: the vendor's own `/docs` subdomain, GitHub source code, RFCs, language specs, vendor changelogs, recognized author personal blogs with author name + bio.

## Graceful degradation (missing tools)

If a required tool category is unavailable this session (no synthesis MCP server, no web access), don't lower the bar. Substitute and document:

- Lost synthesis tool → substitute WebSearch + WebFetch + `gh api` for equivalent coverage. WebFetch only finds which page to read; read the page itself by the [fetch-route rungs](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/upstream-drift/README.md#the-rungs). For a docs page that is `<plugin-root>/scripts/fetch-docs.sh --cache`
- Lost web access → flag the topic as `verification: incomplete — offline session`; do not edit code based on Tier 3 recall
- Document the gap in RESEARCH.md's `Gaps` section: which tool was unavailable, what alternative was used, residual risk

## Confidence calibration

The evidence-table `Confidence` column must be set per claim:

- **HIGH**: 3+ independent Tier 0/1 sources agree; recency gate passed; falsification query failed to find counter-evidence
- **HIGH (single source)**: a first-party content claim whose one publisher is its primary, fetched this turn, with a `single_source:` reason that holds; recency gate passed; falsification query failed to find counter-evidence. The flag is part of the level and is never dropped (see ["Single-source first-party content claims"](discipline.md#single-source-first-party-content-claims))
- **MEDIUM**: 3+ sources agree but mix of Tier 0/1 + Tier 2; or 2 Tier 0/1 + open falsification gap; or primary source > 30d old without changelog cross-check
- **LOW**: fewer than 3 sources; or sources conflict; or Tier 2-only consensus; or primary source > 90d old

The `> 30d` and `> 90d` age clauses do not apply to a version-independent pattern-definition claim, whose primary is the canonical source however old it is (see "Canonical pattern sources" in [`discipline.md`](discipline.md#source-tiers-canonical-for-this-plugin)).

`<plugin-root>/scripts/check-claim-eligibility.py` checks the header side of these levels before hand-back: a HIGH claim with fewer than three `current` Tier 0/1 sources in distinct pools, and a HIGH (single source) claim whose `claim_kind:` is not `content` or whose primary's pool is not its `source_owner:` (the artifact-shape file's sidecar header).

Only HIGH and HIGH (single source) claims are accepted (the outcome gate enforces this). A MEDIUM or LOW claim is a **Gap**: return to Phase 4 follow-up and iterate until HIGH, or report it as a gap; never a basis for code edits.

## Single-publisher facts

Some facts only their publisher can state: its own pricing, roadmap, internal metrics, or how its own product behaves. Two sources sharing a `pool` are one corroborator (`artifact-shape.md`), so the publisher's own pages count once toward criterion 4 however many repeat the fact, and such a fact never reaches criterion 7 or counts as independently corroborated.

A claim is single-publisher when every Tier 0/1 source behind it shares one `pool` and that pool is the claim's subject: the publisher speaking about itself. A flagged first-party content claim never fits this definition: its subject is the artifact, and it is graded under ["Single-source first-party content claims"](discipline.md#single-source-first-party-content-claims) in `discipline.md`. A claim carries `single_source:` or `subject_pool:`, never both. Carry a single-publisher claim this way:

- **Worded as an attribution.** The claim reads "`<publisher>` states ...", never as a bare fact, in the sidecar, the evidence table and the answer.
- **`subject_pool:` on the claim** names the subject publisher and equals the one `pool` its Tier 0/1 sources share (schema: `artifact-shape.md`). A claim that fits the definition and carries no `subject_pool` is unlabeled, and the verifier fails it on criterion 4.
- **At most MEDIUM, never accepted.** Report it under Gaps labeled `single-publisher (<pool>)`, with its fetch-log entry and date. More of the publisher's own pages cannot close it; an
  independent Tier 0/1 source outside the subject pool (your own run of the tool, a third party's
  measurement) can, because the claim then no longer fits the definition.
- **Independent measurements sit beside it.** A Tier 2 third party that measured the same thing is listed next to it, and a disagreement between them is a Conflicts entry.

## Joint-inference check

Every other criterion grades provenance or process. This one grades whether the claim follows from its sources. A claim can have a Tier 0/1 primary fetched this turn, two independent corroborators, a confirmed changelog, and quotes that match their sources word for word, and still assert something none of those sources measured. A quote can match its source exactly while the claim does not follow from it: re-fetching the quotes grades the first, and only this check grades the second.

**The pass bar, one rule: the claim's primary source measures the claim's variable and population.** The primary is the one `sources[]` entry marked `role: primary` in the sidecar header, and there is exactly one per accepted claim. Every cited source is checked on its own, not only when sources conflict. A corroborator that measured a different variable or population is recorded, not counted toward criterion 4's two independent corroborators; if that leaves fewer than two, the claim fails criterion 4 as well.

For each accepted claim, name what each cited source actually measures: the variable it manipulated or observed, the population it measured, and the era or question it answered. Then state in one line why the claim follows from those sources **jointly**. Record both in the sidecar header (`measures:` per source, `inference:` and `qualifiers:` per claim, per the artifact-shape file) so the check can be graded off disk.

Run the variable, population, era, and scenario checks on **every cited source**, the primary and each corroborator alike. On the primary a failure fails the claim; on a corroborator it means the source is recorded and not counted.

- **Variable check.** Does the source manipulate or observe the variable the claim is about? Papers that varied context or generation order do not support a claim about model identity, however authoritative each is.
- **Population check.** Is the source's measured population the one the claim generalizes to? Single-function completions with no security prompting do not describe guardrailed agent pull requests.
- **Era check.** Does the source describe the product and versions the claim is about? Its `applies_to:` and `published:` say which, and criterion 13's script derives `standing:` from them. The verifier checks what the script cannot: that the product string names the claim's product line (a book about a runtime's predecessor framework is another product, not an older version of the same one), and that the recorded date and range match the page. A `historical` source never counts.
- **Scenario check.** Does the source describe the claim's specific situation, or only the general mechanism the situation uses? A reference that says a primitive never blocks does not show that a particular retry loop built on it keeps the latest value. A source that states only the mechanism measures a different question from the claim, so it is recorded with that scope in `measures:` and not counted, in every evidence-use mode. The claim may still cite it to explain the mechanism.
- **Hedge-survival check.** Every MEDIUM, "unmeasured", scope limit, or population qualifier a source or sub-slice records stays attached wherever the claim is used. The failure shape is a figure repeated without the qualifier its source attached.

**Counter-evidence already read is resolved in the artifact, not omitted from it.** That includes a source's own headline or aggregate result. Citing a study's demographics table while its aggregate result runs the other way is a claim the study contradicts. Promoting a free-text comment over the result the source itself reports is the same failure.

A claim whose primary measures a different variable, a different population, a different era, or a different question, or whose qualifier did not survive, is a Gap or a Conflicts entry. It is not accepted and not HIGH.

**Evidence the user will publish.** When the index records `evidence_use: publish`, meaning the parent said the output will be quoted outside this session (a pull-request review reply, an issue, a design document, a message to a third party), two rules tighten. An undated source is always `historical`; the `version-independent` exception for undated corroborators does not apply, and criterion 13's script grades that. And the published answer quotes only `current` sources as support: a `historical` source may appear only in a note that labels it historical, never as evidence for the claim. The verifier grades both, and in this mode it grades every cited source for applicability, meaning product line, version range, and scenario, not only whether the quote sits at its link.

**Why the run cannot grade this itself.** Judging whether its own inference holds is judging the quality of its own choices, the same reason the corroboration and HIGH-confidence rows go to a verifier. Outcome-gate criterion 12 is verifier-owned: a fresh context reads the header's `measures:`, `inference:`, and `qualifiers:` against the cited sources and grades each accepted claim.

## Observed failure patterns

- **Synthesis tools give wrong versions.** AI-synthesis tools routinely assert wrong version numbers and hallucinate canonical conventions (a config path that "is canonical" but isn't). Always verify version-specific features empirically (`gh api repos/<owner>/<repo>/releases/latest`, an actual import/call test) rather than trusting secondary sources for version claims. A single direct fetch of the canonical doc falsifies this class.
- **Agent consensus can be unanimously wrong.** Multiple subagents agreeing is one source, not N, because they share training priors. Verify claims empirically before shipping, especially env-var / tool-behavior claims.
- **Two sources can both be wrong.** Two sources parroting the same incorrect information is common. Count independent primary sources, not citation count.
- **Phases must be sequential.** Phase 2 must analyze Phase 1 results before launching. Running all phases in parallel produces redundant queries that miss the gaps Phase 1 would have revealed. Parallelism inside a phase is a different thing and is expected: see ["Per-gap fan-out (Phase 2)"](discipline.md#per-gap-fan-out-phase-2).
- **No parallel MCP calls to the same stdio server.** stdio transport serializes. Run queries sequentially within a server; parallelize across different servers/tools.
- **Subagent return = Tier 3 by default.** Even when a subagent's prompt mandates citation, the return is synthesis. Cited primary sources inside the return promote to Tier 1 once fetched/confirmed; bare claims stay Tier 3.
- **Cached doc URLs from prior turns are Tier 3, not Tier 1.** A fetch result from months ago that's now in the model's assumption set has aged out. Re-fetch on every research pass for the topic.
- **Convention / naming decisions need primary sources read directly.** Synthesis summaries are insufficient when deciding on folder names, config patterns, or naming conventions; read 3+ primary sources.
