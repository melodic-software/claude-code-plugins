# firecrawl commands: full reference

Per-command flag detail for the `/firecrawl:firecrawl` skill. SKILL.md carries the command summary table + Core pattern; this file is the complete construction reference. Run `firecrawl <cmd> --help` for the full flag set when a use case requires something advanced.

## Contents

- [scrape](#scrape-single-url--content)
- [batch-scrape](#batch-scrape-many-known-urls-as-one-job)
- [search](#search-query--ranked-urls--optional-scrape)
- [crawl](#crawl-follow-links-from-a-seed-url)
- [map](#map-fast-url-discovery-no-content)
- [parse](#parse-local-file--markdownjson)
- [interact](#interact-run-promptscode-against-a-prior-scrape)
- [agent](#agent-natural-language-web-research-task)
- [monitor](#monitor-scheduled-scrapes--change-tracking)
- [developer](#developer-search-an-index-built-for-coding-agents)
- [research](#research-paper-index)
- [doctor](#doctor-diagnose-a-failed-job)
- [search-feedback](#search-feedback-refund-credits-on-bad-search-results)
- [credit-usage](#credit-usage-check-remaining-quota)
- [alexandria](#alexandria-catalogued-data-providers)

## scrape: single URL → content

```bash
firecrawl scrape <url> --format <markdown|html|rawHtml|screenshot|json|summary> -o <path>
```

Default `--format markdown`. Use `--format json` for structured output (title, metadata, links, content in one file). Use `--format screenshot` for PNG to `-o path.png`. Combine multiple formats with comma-separated values. Output becomes JSON containing each format. Main-content extraction is the default; add `--full-page` to keep navigation, headers and footers (the same flag works on `batch-scrape`, `search --scrape` and `parse`).

## batch-scrape: many known URLs as one job

```bash
# Block until complete (URLs from a file, one per line):
firecrawl batch-scrape --urls-file <file> --format <formats> --wait -o <path>

# Or start the job and get a job-id back (non-blocking):
firecrawl batch-scrape <url1> <url2> -o <path>

# Read the results so far, or cancel:
firecrawl batch-scrape <job-id> -o <path>
firecrawl batch-scrape <job-id> --cancel
```

Use when the URLs are already known; `crawl` finds them by following links. Results come back as JSON, so `-o` writes one JSON file. Skip `--webhook`: like a `monitor` notification, it reports through a side channel instead of the spill file. `firecrawl batch-scrape --help` lists the extraction and concurrency flags.

## search: query → ranked URLs (+ optional scrape)

```bash
# URLs + metadata only (cheap):
firecrawl search "<query>" --limit <N> --json -o <path>

# URLs + scraped content in one call (costs more credits):
firecrawl search "<query>" --limit <N> --scrape --scrape-formats markdown --json -o <path>
```

`--limit 5` suffices for research (the default and maximum: [Search Options](https://github.com/firecrawl/cli#search-options)). `--scrape` is a **boolean** enabling result scraping; `--scrape-formats` controls which scrape formats are included (markdown/html/links/etc., comma-separated). No `--format` or `--pretty` flag. Use `--json` for structured output, pipe through `jq` for pretty-printing.

## crawl: follow links from a seed URL

```bash
# Kick off a crawl and get a job-id (non-blocking):
firecrawl crawl <url> --limit <N> --max-depth <D> -o <path>

# Block until complete:
firecrawl crawl <url> --limit <N> --max-depth <D> --wait -o <path>

# Poll an existing job:
firecrawl crawl <job-id> --status -o <path>

# Block on an existing job:
firecrawl crawl <job-id> --wait -o <path>
```

`-o <path>` writes a **single JSON file** with all page results inside, not a directory of per-page files. Bulk and expensive; set `--limit` to cap total pages and `--max-depth` to stop runaway crawls. Prefer `map` first to estimate scope. Use `--wait` for simple scripts; for long crawls capture the job-id and check on it or block on it as `firecrawl crawl --help` says, keeping `-o` so results reach the spill file; read that help before relying on an exit code or on what `--status` returns (as of 2026-11-07, CLI 1.29.0; recheck when `/firecrawl:update` reports a CLI release).

## map: fast URL discovery, no content

```bash
firecrawl map <url> -o <path>
```

Cheap. Returns a list of URLs the site exposes. Use before `crawl` to estimate scope and choose `--limit`.

## parse: local file → markdown/json

```bash
firecrawl parse <file> --format <markdown|html|rawHtml|links|images|summary|json|attributes> -o <path>
```

Which file types `parse` accepts and how large a file it takes are upstream's to state: check `firecrawl parse --help` before parsing an unusual or large file. Multiple formats with commas produce a JSON wrapper; single format produces raw content. Boilerplate is stripped by default; `--full-page` keeps it. `-Q "<question>"` runs a Q&A pass over the parsed content in one call. Use this instead of WebFetch when the artifact is a binary doc already on disk (downloaded PDF, exported DOCX). No separate text-extraction step needed.

## interact: run prompts/code against a prior scrape

`firecrawl interact` operates on a **scrape session**, not on a URL directly. The CLI caches the last scrape's ID, so the usual flow is scrape-then-interact:

```bash
# 1. Scrape the page (session ID cached by the CLI):
firecrawl scrape <url> --format markdown -o <path>

# 2. Run a prompt against the last scrape:
firecrawl interact "<natural-language prompt>" -o <path>

# Or pass an explicit scrape-id (also works as positional):
firecrawl interact -s <scrape-id> "<prompt>" -o <path>

# Code execution in the browser sandbox (Node/Playwright default; --python / --bash alternatives):
firecrawl interact -c "await page.title()" -o <path>

# Stop the interactive browser session when done:
firecrawl interact stop
```

Flags: `-p/--prompt` is the long form of the positional prompt; `-c/--code` switches to code execution; `-s/--scrape-id` overrides the cached last-scrape. There is no `<url>` positional and no `--instructions`/`--format` flags.

## agent: natural-language web research task

```bash
firecrawl agent "<prompt>" [--model <model>] -o <path>
```

Hosted agent (different from the Anthropic model running this conversation). Use for "find me the latest X and summarize" tasks where Firecrawl plans the browse path. Which models it takes and which is the default: [Agent Options](https://github.com/firecrawl/cli#agent-options).

## monitor: scheduled scrapes + change tracking

```bash
# Create a monitor (flags form):
firecrawl monitor create --name "<label>" --schedule "<natural-language>" \
  --scrape-urls <url1>,<url2> --email <addr>

# Or from a JSON spec:
firecrawl monitor create monitor.json

# List / inspect / control:
firecrawl monitor list --limit <N>
firecrawl monitor get <monitorId>
firecrawl monitor update <monitorId> --state paused
firecrawl monitor run <monitorId>                  # trigger immediately
firecrawl monitor checks <monitorId> --limit <N>
firecrawl monitor check <monitorId> <checkId> --page-status changed
firecrawl monitor delete <monitorId>
```

Out-of-band scheduled scraping with email alerts on content changes. Lives server-side at Firecrawl, not in this repo. Use sparingly. A Claude Code scheduled task may fit better: see [Compare scheduling options](https://code.claude.com/docs/en/scheduled-tasks#compare-scheduling-options). Firecrawl monitors carry their own credit cost and a notification side channel that bypasses CC observability. Reach for it only when the alert recipient should be a human inbox rather than a Claude Code scheduled task.

## developer: search an index built for coding agents

```bash
firecrawl developer "<question or search phrase>" --limit <N> --json -o <path>
```

Searches public repositories, GitHub issues, merged pull requests, READMEs, and curated documentation sites. Put every scoping intent (repository, language, topic) in the query text; the command takes no filter flags beyond `--limit`.

## research: paper index

```bash
firecrawl research search-papers "<natural-language topic>" --limit <N> -o <path>
firecrawl research inspect-paper <paperId>
firecrawl research related-papers <seedId>... --intent "<what you want>" -o <path>
firecrawl research read-paper <paperId> --question "<question>" -o <path>
```

A scientific paper index (mostly biomedical, plus arXiv) with citation expansion. For GitHub issue, PR, and README history use `developer`; the CLI has no `research search-github` subcommand. `search-papers --sort date_desc` returns the newest of the most relevant matches. Use `research` instead of scraping PubMed, bioRxiv, or Google Scholar. Paper ids take `pmid:`, `pmcid:`, `doi:`, or `arxiv:` forms. `firecrawl research <sub> --help` lists each subcommand's filters.

## doctor: diagnose a failed job

```bash
firecrawl doctor                 # environment health check
firecrawl doctor <job-id> --json # why a specific run failed
```

When a Firecrawl job fails or returns unexpected output, run `doctor` with its job id before changing flags by guesswork. `--query "<text>"` replaces the default question. It exits 1 when any environment check fails.

## search-feedback: refund credits on bad search results

```bash
firecrawl search-feedback <searchId> --rating <good|bad|partial> [...]
```

`<searchId>` is returned by `firecrawl search ... --json` in the response payload. **Refunds credit on first submission** when the search was unsatisfactory; the amount is upstream's to state (`firecrawl search-feedback --help`). Optional `--valuable-results` (useful results the search returned, as `source:position`), `--valuable-sources` (useful URLs it did not return), `--missing-content`, `--query-suggestions` train future ranking. Worth doing whenever a `search` call returned junk. It recovers credit and improves the API.

## credit-usage: check remaining quota

```bash
firecrawl credit-usage
```

Pre-computed in the skill's context block via `firecrawl --status`. Watch the running number. When credits dip low, prefer WebFetch or Ref over Firecrawl unless the work requires anti-bot handling or JS rendering. The CLI reads no `FIRECRAWL_CREDIT_*_THRESHOLD` env vars (`configuration.md`).

## alexandria: catalogued data providers

```bash
# Discover matching data providers (free; plain `firecrawl search` also surfaces tool matches):
firecrawl search alexandria "<data needed>" -o <path>
firecrawl find-tools <url> -o <path>

# Inspect the selected provider contract (free):
firecrawl list <provider> <capability> --pretty -o <path>

# Execute the tool with JSON matching the declared contract (billed at listed price):
firecrawl scrape <provider>/<capability> --options '<JSON>' -o <path>
```

Alexandria returns typed, sourced records from catalogued data providers through published contracts. Prefer it over scraping when a task needs consistent fields across several entities, exact figures or timestamps, provenance, or bulk records. Requires a signed-in connection (`FIRECRAWL_API_KEY`; not covered by keyless free tier). Discovery returns provider and capability IDs rather than executed data; inspect each `data.alexandria[]` entry for errors rather than relying only on the outer success flag. On `THIRD_PARTY_DATA_TERMS_REQUIRED`, pass `requiresAction.url` to an organization admin rather than accepting terms on their behalf. Reference: <https://docs.firecrawl.dev/features/alexandria>.
