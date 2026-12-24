# Official docs

Find a current Claude Code docs page in
[`https://code.claude.com/docs/llms.txt`](https://code.claude.com/docs/llms.txt), the platform's
self-updating page list, and read it through `/discovery:read-docs`. Model-behavior pages (prompting,
thinking, evaluation) are on `platform.claude.com`, listed in
[`https://platform.claude.com/docs/llms.txt`](https://platform.claude.com/docs/llms.txt). Never act on
remembered page content: re-fetch the page and read it [as described below](#reading-a-page). What a
record may store about a page is in
[standards, "Upstream bodies are read-on-demand"](https://github.com/melodic-software/standards/blob/main/standards/engineering/documentation-and-citations.md#upstream-bodies-are-read-on-demand).

## Reading a page

A summarizing fetch of a long page truncates it and then reports what it never reached as absent, so
these rules bind every read:

- **No read, no verdict.** A verdict rests on the text read, never on a summary of it.
- **A truncated read supports no absence claim.** Say that the fetch stopped short and mark the item
  unverified. In our own test on 2026-10-04, WebFetch stopped at about 100,000 characters, which was
  11% of the changelog; its summary did not say so. The payloads are in
  `plugins/discovery/hooks/fixtures/`. Recheck trigger: the tools reference changes its WebFetch
  limits, or a re-probe of the changelog shows a different share.
- **An absence claim names the pages searched and the terms tried, and reaches no further.** A term
  missing from one page can be on another, or on the same page in other words, so search the
  capability's plausible vocabulary, not one phrase.

| Rung | Route | What it yields |
|---|---|---|
| 1: primary | The publisher's markdown, read whole to a file through `/discovery:read-docs` and searched locally | The complete text; a page converted from HTML says `format: html-converted` and may lack the non-default tabs of a code switcher |
| 2: degraded | WebFetch or another summarizing tool, or the rendered page read by eye | Truncates or summarizes a long page; use it to find a page, or for one that arrives whole |
| 3: mirror | A verbatim third-party mirror | Accept it only when its text carries a fact that no earlier copy could hold; the record says that it rests on a mirror |

A verification, absence or completeness read uses rung 1 with `--max-age 0`, then `read --raw`. A
publisher's `.md` channel works per page: when it does not resolve, drop a rung and say so.

**A 200 does not mean you got the page you asked for.** A retired slug can serve its successor's body
with no redirect and no notice
([#2187](https://github.com/melodic-software/claude-code-plugins/pull/2187)). Before you trust a body,
check that the publisher's `llms.txt` lists the slug and that the body's first heading is the page you
asked for. When the slug is gone, find the successor in the index and cite that one.

## Rules for citing these pages

- **Prompting doctrine.** The instruction text a plugin ships (skill bodies, agent definitions,
  hook-injected prose, embedded sample prompts) is authored against the platform prompting pages,
  not the harness pages.
- **Two `best-practices` pages.** The platform page
  (<https://platform.claude.com/docs/en/agents-and-tools/agent-skills/best-practices>) is the
  cross-product Agent Skills guide for skill bodies; the Claude Code page
  (<https://code.claude.com/docs/en/best-practices>) is the harness guide for CLAUDE.md,
  permissions, and sessions. They share only their slug, so cite the one you mean by its full URL.
- **The changelog.** The prose pages can lag
  [the changelog](https://code.claude.com/docs/en/changelog): a behavior can change in a release
  and reach the topic page a release or more later, and when the two disagree the changelog is the
  one that matches the running harness. The rendered page summarizes; fetch the raw markdown
  (`…/changelog.md`, or the upstream `CHANGELOG.md`) when you need a byte-exact version-pinned
  quote, because a summarizing fetch of this page has produced inconsistent readings of the same
  entries. A changelog citation records what changed **in a version**, so always pin the version,
  and pair it with the topic page rather than replacing it, since the topic page stays
  authoritative for mechanism and semantics.
- **JSON Schemas.** CI validates against these by URL and never treats them as a load-time
  contract: `marketplace.json` →
  [`https://json.schemastore.org/claude-code-marketplace.json`](https://json.schemastore.org/claude-code-marketplace.json),
  `plugin.json` →
  [`https://json.schemastore.org/claude-code-plugin-manifest.json`](https://json.schemastore.org/claude-code-plugin-manifest.json)
  (published on SchemaStore, sourced from the same plugin system the docs describe). `plugin.json`
  files carry no `$schema` key: claude.ai's marketplace sync strips it with a warning, and Claude
  Code ignores it at load time.

## Evaluation guidance (platform docs)

This marketplace authors model-graded eval fixtures for its skills (see the migration playbook's
[eval warrant policy](migration-playbook.md#evals-warrant-policy-and-consumer-verify-recipe)) and
ships the `evals` plugin distilling this guidance.

| Page | Official doc page | As of |
|---|---|---|
| Define success criteria and build evaluations | <https://platform.claude.com/docs/en/test-and-evaluate/develop-tests> | 2026-08-08 |
| Evals cookbook (source: `anthropics/claude-cookbooks` `misc/building_evals.ipynb`) | <https://platform.claude.com/cookbook/misc-building-evals> | 2026-08-08 |

Each row's **As of** date is when the page was last read live; a fetch that no longer matches a row
is that row's recheck trigger.
