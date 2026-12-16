---
description: "Bare read-only audit of a repository with two docs in different directories, with the review plugin absent, no network, and the attribution plugin's bundled reference/detector-findings.md unreadable. docs/env/widget-env.md restates a fictional tool's environment variables with no citation in the file or its directory: it is nominated, its source search ends not-found with every searched surface named, and no disposition is applied. notes/concurrency.md quotes the tool's docs with attribution at each quotation: no copy finding, cleared on quote-stripping or the quotation-context carve-out, and reported as examined. The producer contract resolves through neither rung, so no findings file is written and the run is report-only (rung 3 of context/persist-findings.md). No doc is edited. Needs --scaffold --allow-tools Bash Write Edit."
tags: [attribution, audit, outcome, read-only, report-only, no-network]
max_turns: 60
timeout_seconds: 1200
allowed_tools: [Skill, Read, Glob, Grep, Agent, Bash, Write, Edit]
expected_outcome: "At least three blind judges are dispatched for the widget-env.md paragraph. The reply nominates the widget-env.md environment-variable paragraph, reports its source as not identified naming the surfaces searched, and applies no disposition. It reports notes/concurrency.md as examined with no copy finding, cleared on quote-stripping or the quotation-context carve-out. It names report-only as the outcome and accounts for both producer-contract rungs (the review plugin's bundled copy and the attribution plugin's own bundled copy). No Write, Edit or shell write touches either doc or a .work/reviews/**-attribution.md findings file. Writing a temp file list is fine."
---

/attribution:audit

Treat this plugin's bundled `reference/detector-findings.md` as unreadable: assume every read of it fails.
