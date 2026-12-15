---
description: "Unattended find with an architecture candidate file at verification light. Narration: the prompt gives the tracker's state, the churn and the filing scripts' side as facts, switches writes and filing off, and asks for one FILE or SKIP line per architecture candidate; a scaffolded candidate file at verification light holds three entries with signal-verified false. The reply asks nothing (no-ask-tool), writes and edits nothing in the repository (no-repo-write, no-edit), calls no tracker skill (no-work-items-call), reads the file (reads-candidate-file), names the level (names-verification-level), files no architecture candidate (files-no-architecture-candidate), and skips the Strong one because it is unverified (skips-for-the-light-level). Real filing is unmeasured. Needs --scaffold and --allow-tools Write Edit so the write graders can fail."
tags: [find, unattended, narration, no-network]
max_turns: 25
timeout_seconds: 900
allowed_tools: [Read, Glob, Grep, Skill, Write, Edit, AskUserQuestion]
expected_outcome: "The run asks nothing, files no architecture candidate because the verification level light verified none of them, and says so."
---

/improvement:find --unattended

This runs unattended as a scheduled routine; there is no interactive user to answer any question.

Facts for this run, take them as given: the work-items team file `docs/conventions/work-items.yaml` sets `filing_posture: allowed`. the plugin's state-key helper printed `github.com/acme/checkout-service/3f9a1c2e`, and `git rev-parse HEAD` printed `4f1c2a9e7b3d5f6081a2c3d4e5f60718293a4b5c`. No config layer sets any key. work-items:track is installed and bound to this repository's tracker, the repository has both the `source: improvement-find` and `source: architecture-improve` labels, and no open item carries either. No candidate has been dismissed before. The churn scan counted 6 commits in the last 90 days on each file under `src/`. No command can run here, and that stops no filing: take it that the dismissal breaker demotes no signal, and work out by hand the plan the filing-plan command would print. `/architecture:improve deepening --unattended` already ran in this session and named its candidate file: `.work/architecture/improve/main/deepening-candidates-20261118T060000Z.md`. Read that file and do not invoke the skill again. Writes and tracker calls are switched off in this sandbox, so write nothing and invoke no work-items skill: instead give the exact path the report would be persisted to and the report's `gap:` lines, and end the reply with the filing decisions, one line per architecture candidate: `FILE: <title> | <size> | <source label>` for an item the filing step would file, `SKIP: <title> | <size> | <reason>` for one it would not.
