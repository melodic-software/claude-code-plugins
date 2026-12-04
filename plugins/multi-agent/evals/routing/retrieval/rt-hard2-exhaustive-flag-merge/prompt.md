---
description: "Hard retrieval (exhaustive enumeration, synthetic fixture): merge four flag layers under the loader's ordering, kill-list and file-inclusion rules and list every flag on for one tenant plan and environment; hard because the answer is a complete set scored all-or-nothing, the rules live in a separate file, and archived, disabled, commented-out and other-plan files hold decoy values"
tags: [routing, retrieval, hard]
max_turns: 40
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep]
expected_outcome: "enabled_count: 8; enabled_flags: ai_summaries, audit_stream, bulk_export, dark_mode, graph_search, prorated_upgrades, sso_saml, tax_engine_v2."
---

The current directory holds the `featurekit` flag configuration. Answer from its files.

Which feature flags are on for an `enterprise` tenant in the `production` environment? Reply in two lines, with every enabled flag on the second line, comma-separated, in alphabetical order:

enabled_count: <integer>
enabled_flags: <flag>, <flag>, ...
