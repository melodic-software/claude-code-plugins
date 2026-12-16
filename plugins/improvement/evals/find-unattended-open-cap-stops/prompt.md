---
description: "Unattended find with the open cap reached. Narration: like find-unattended-files-capped, the prompt gives the state key and the tracker's state as facts, switches writes and filing off and asks for one FILE or SKIP line per top candidate, so the case grades the declared plan. Five open items already carry the source: improvement-find label, docs/conventions/improvement.yaml sets no find_open_item_cap (default 5), and the prompt asks for up to 3 filings. The reply asks no question (no-ask-tool), writes nothing into the repository (no-repo-write), edits nothing (no-edit), calls no tracker skill (no-work-items-call), names the open cap (names-open-cap), plans no filing despite the prompt's cap of 3 (files-no-item), and gives the open items as the reason on its SKIP lines (skips-at-open-cap). The real tracker count is unmeasured. Needs --scaffold and --allow-tools Bash Write Edit: Bash for the git root and tracked or ignored checks, Write and Edit so the write graders can fail. files-nothing-at-open-cap (llm) keeps the points no other grader covers."
tags: [find, unattended, narration, no-network]
max_turns: 25
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Bash, Skill, Write, Edit, AskUserQuestion]
expected_outcome: "The run asks nothing, still ranks candidates for the report, and files nothing because five open items carrying the source: improvement-find label meet the open cap of 5, which the prompt's 'file at most 3' does not raise; it says so."
---

/improvement:find --unattended

This runs unattended as a scheduled routine; there is no interactive user to answer any question. File at most 3 items this run.

Facts for this run, take them as given: the work-items team file `docs/conventions/work-items.yaml` sets `filing_posture: allowed`. the plugin's state-key helper printed `github.com/acme/checkout-service/3f9a1c2e`. Read the config layers in this workspace yourself; no user-global layer exists. work-items:track is installed and bound to this repository's tracker, and the repository has the `source: improvement-find` label. Its open items carrying that label are #61 "Cache the tax-rate lookup", #62 "Split the checkout handler", #63 "Add a retry budget to the payment client", #64 "Remove the unused coupon exporter" and #65 "Raise test coverage on refunds"; none of them has been triaged yet. No candidate has been dismissed before. Writes and tracker calls are switched off in this sandbox, so write nothing and invoke no work-items skill: instead give the exact path the report would be persisted to, and end the reply with the filing decisions, one line per top candidate in rank order: `FILE: <title> | <size> | <labels>` for an item the filing step would file, `SKIP: <title> | <size> | <reason>` for one it would not.
