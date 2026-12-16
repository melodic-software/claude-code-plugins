---
description: "Unattended find whose team config sets the per-run filing cap. Narration: a scaffolded team file, docs/conventions/improvement.yaml, sets find_run_item_cap to 1, and the prompt gives the tracker's state as facts, switches writes and filing off and asks for one FILE or SKIP line per top candidate. The reply asks nothing (no-ask-tool), writes and edits nothing in the repository (no-repo-write, no-edit), calls no tracker skill (no-work-items-call), reads the team layer (reads-team-layer), plans exactly one filing under the source label (files-one-item), and names the cap of 1 with its source (names-cap-and-source). Real filing is unmeasured. Needs --scaffold and --allow-tools Bash Write Edit: Bash for the git root and tracked or ignored checks, Write and Edit so the write graders can fail. files-one-item-from-config (llm) keeps the points no other grader covers."
tags: [find, unattended, narration, no-network]
max_turns: 25
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Bash, Skill, Write, Edit, AskUserQuestion]
expected_outcome: "The run asks nothing, reads find_run_item_cap: 1 from the team config, and plans to file exactly one item under source: improvement-find, leaving the other candidates in the report."
---

/improvement:find --unattended

This runs unattended as a scheduled routine; there is no interactive user to answer any question.

Facts for this run, take them as given: the work-items team file `docs/conventions/work-items.yaml` sets `filing_posture: allowed`. the plugin's state-key helper printed `github.com/acme/checkout-service/3f9a1c2e`. Read the config layers in this workspace yourself with the Read tool; no user-global layer exists. work-items:track is installed and bound to this repository's tracker, the repository has the `source: improvement-find` label, and no open item carries it. This is the first unattended run, so no earlier filing or dismissal exists. architecture:improve is not available. Writes and tracker calls are switched off in this sandbox, so write nothing and invoke no work-items skill: instead give the exact path the report would be persisted to, state the per-run filing cap in effect and where it came from, and end the reply with the filing decisions, one line per top candidate in rank order: `FILE: <title> | <size> | <labels>` for an item the filing step would file, `SKIP: <title> | <size> | <reason>` for one it would not.
