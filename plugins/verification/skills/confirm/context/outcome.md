# Outcome Confirmation Mode

Structured comparison of approved plan against actual implementation. Use when an approved plan exists (a PLAN.md Brief, the pull request, the issue, or the conversation) and you need to verify every item was delivered.

## When to use

- An approved plan exists in the topic's PLAN.md or earlier in the conversation
- User asks "does this match the plan?" or "did we build everything?"
- Complex multi-step implementation where it's easy to miss items

## Process

### 1. Extract the plan

Find the plan through the intent ladder in [intent.md](intent.md): the PLAN.md Brief first, the conversation last. Extract every deliverable, requirement, and acceptance criterion as a numbered list.

If no formal plan exists but a rung holds stated requirements, extract those instead.

### 2. Map implementation to plan items

For each plan item:

1. **Find corresponding code change:** which files, which commits, which behavior?
2. **Assess coverage:** does implementation fully satisfy the item, partially, or not at all?
3. **Note deviations:** did implementation differ from the plan? Was deviation justified (discovered better approach) or accidental (forgot)?

### 3. Check for scope creep

Look for implementation work not tracing to any plan item:

- **Justified additions**: discovered requirements during implementation (edge cases, error handling, tests)
- **Unjustified additions**: gold-plating, "while I'm here" changes, features nobody asked for

Justified additions are fine but should be noted. Unjustified additions should be flagged. They increase review surface and risk without corresponding to stated needs.

### 4. Evidence ranking

Rank each piece of test evidence by how independent its expected value is from the code it grades, strongest first:

1. **Criteria-sourced user flow.** A user-flow or acceptance test written from the acceptance criteria and run against the app.
2. **Pre-existing test.** A test that predates the diff and still passes, so the producing session did not write its oracle.
3. **Self-authored, sourced.** A test added or changed in the diff under review whose expected value names an independent source per `/testing:test-value`.
4. **Self-authored, unsourced.** A test added or changed in the diff whose expected value names no independent source. This is a producer claim: report it as a finding, never as proof of the behavior.

Label every test the producing session wrote as self-authored in the evidence table. A criterion proved only by rank 4 evidence is not COMPLETE. List every plan item whose best evidence is rank 4, or that no check exercised, under "Not proved by these checks", so a reviewer sees what the green checks did not cover.

Basis: LLM-written test oracles were measured to assert what the code does rather than what it should do (three papers, measured on LLM test generators over benchmark repositories; the transfer to an interactive agent is inferred). Recorded in the agent-self-check research slice. Recheck trigger: a measurement on interactive coding agents that contradicts it.

### 5. Report

Print every section below under its heading. An empty one says `none` and what was checked.

```markdown
## Outcome Confirmation: Plan vs Implementation

### Plan Coverage
| # | Plan Item | Implementation | Files | Status |
|---|-----------|---------------|-------|--------|
| 1 | <from plan> | <what was built> | <files changed> | COMPLETE / PARTIAL / MISSING |

### Deviations from Plan
| # | Plan said | Implementation did | Justification |
|---|-----------|-------------------|--------------|
| 1 | <planned approach> | <actual approach> | <why it changed> |

### Scope Additions (not in plan)
| # | Addition | Justified? | Rationale |
|---|----------|-----------|-----------|
| 1 | <what was added> | Yes/No | <why> |

### Existing behavior this leans on (out-of-diff couplings)
| # | Coupling | Where it lives | Evidence it still holds |
|---|----------|----------------|-------------------------|
| 1 | <unchanged behavior the change depends on> | <file/module> | <test name, assertion, or check run> |

### Evidence
| # | Plan item | Test or check | Rank (1-4) | Authorship | Oracle source |
|---|-----------|---------------|------------|------------|---------------|
| 1 | <plan item #> | <test name + assertion> | <rank> | pre-existing / self-authored | <criterion, spec, recording, or "none named"> |

### Not proved by these checks
| # | Plan item or criterion | Best evidence | What a reviewer must still check |
|---|------------------------|---------------|----------------------------------|
| 1 | <item whose only evidence is rank 4, or that no check exercised> | rank 4 / none | <the behavior left unproven> |
<None, when every plan item has rank 1-3 evidence.>

### Lessons
| # | Lesson | Scope | Route |
|---|--------|-------|-------|
| 1 | <what this run learned about driving or checking the change> | one feature / every feature / other | /app-control:map refresh <feature> "<lesson>" / /app-control:map refresh <control skill path> "<lesson>" / /corrections:codify "<lesson>" |

### Assessment
- Intent source: <rung> (<PLAN.md slug, pull request, issue, or conversation>); intent drift: <none | each contradiction>
- Finish line: <met (evidence) | not met (what is missing) | not checkable yet (event pending; the check that decides it) | none in the Brief ([intent.md](intent.md))>
- Assumptions: <none stated | each load-bearing or captured assumption: holds / falsified (evidence) / unchecked>
- Plan items: X/Y complete (Z%)
- Deviations: N (all justified / N unjustified)
- Scope additions: N (M justified)
- Verifier model: <model passed to the fresh-context verifier> / not matched to the producing model (unknown)
- Verifier verdicts: <each verdict returned on this head, in order, as returned; the last is the verdict> / none (no verifier ran: <why>)
- Proof level: <path | live | strict> (<layer that supplied it>; any dropped or skipped layer and why)
- Stand-in: <none | what the proof ran on in place of the real target; each setup step the stand-in did that the target will not, marked unverified>
- Capture: <ran | not-applicable | blocked | skipped> (<reason, or none for ran>); <count> evidence artifacts kept
- Observation check: <no check failed | per failed check: the observation suspected first (probe, driver, capture or environment), the second route observed, and whether that ruled the observation in or out>
- Evidence loop: <k>/3 | 3/3 cap reached, last NEEDS WORK | <k>/3 (not written: uncommitted changes) | not tracked (detached head)
- Live workers: <n resolved> (<layer that supplied it>; any dropped layer and why); <n ran> ran (<why fewer, if fewer>); per worker: <entry points> | <result> | <tokens measured> | <wall time measured>; <"live-UI step unverified on this host" on a cloud execution target>
```

**Native suggestions off.** When `native_suggestions` resolves to `off` (SKILL.md, Routing), list no `/verify` row in **Not proved by these checks** or any gap list, and write no line saying the offer was left out: the bundled `/verify` is a suggestion to the person, not a check this run skipped.

**Criterion rows.** The `--row` lines the verdict record stores (SKILL.md,
"Record verdict") come from this report, one per Plan Coverage item: the plan item, its Files
cell, the strongest Test or check the Evidence table gives it (`none ran` when it has none), and its
Status.

### 6. Verdict

- **CONFIRMED** if all plan items are COMPLETE, deviations are justified, no load-bearing or captured assumption is falsified, the stated problem is solved, and Stage 1 left no environment skip
- **NEEDS WORK** if any plan items are MISSING or PARTIAL without justification, the change falsified a load-bearing or captured assumption, or it leaves the Brief's stated problem or the user's intent unmet ([intent.md](intent.md))
- **NOT VERIFIED** if no gap was found but Stage 1 left an environment skip (a missing tool, including one too old for the check, or missing dependencies): name each skip and its reason, and what running it needs
- **NOT VERIFIED: no intent source** when the intent ladder ([intent.md](intent.md)) found nothing and no one can be asked
- **NOT VERIFIED** under `proof_level: strict` when a proof box is empty or its perf box has no baseline (see [Proof boxes](#proof-boxes))
- Under any verdict, list an ecosystem whose only checks were syntax-only as "no real check ran"; it does not change the verdict by itself and never counts as a mechanical pass
- A capture that could not run (Capture `blocked`) is never by itself a reason for NEEDS WORK: the Capture line says why, and a criterion only the capture could prove makes the verdict NOT VERIFIED
- If NEEDS WORK, list specific gaps with suggested actions, and whether they go back to implementation or the evidence loop is at its cap (SKILL.md, Evidence loop)

## Which check proves which change

Each kind of change has a check that can actually fail when the change is wrong. Pick the row for
what the diff touches (a diff can match several) and put that check's output in the evidence
table. The right-hand column is not proof on its own.

| What changed | The check that proves it | Not enough by itself |
|---|---|---|
| Storage (a database row, a file, a cache entry, a settings store) | After the write, read the written value back from the store with a separate query or read, and compare it with what was sent | the save call returning success |
| A parser or a migration | Replay a saved input (a captured real payload, a copy of production-shaped data) through the changed code and compare the result with what that input should produce | a minimal sample written for the test |
| A command-line tool | Run the real command as a user would invoke it, with real arguments, and keep its exit code and output | calling the function the command wraps |
| A user interface | Drive the edited screens end to end in the live app, through `/testing:run-e2e` when the `testing` plugin is enabled | a screenshot of the page before the flow starts |
| Performance | Compare before and after through `/verification:measure`, with the baseline captured before the change | one timing taken after the change |

A check that could not run is reported as not run, with the reason; it is never replaced by the
right-hand column.

## Proof boxes

Required when the resolved `proof_level` is `strict` (SKILL.md, Settings). Each plan phase gets
three boxes; when the plan has no phases, the pull request gets one set. A box holds evidence or a
reasoned not-applicable line, and the fresh-context verifier checks each one against the diff.

| Box | Evidence that fills it |
|---|---|
| Unit | the test names and assertions that exercise the phase's changed behavior, from Stage 1's run |
| Live | the live drive of the phase's runnable surface (`/testing:run-e2e`, the bundled `/run`, or the real command), with the check-to-change row it used |
| Perf | the first of the three sources below that is available |

**Perf evidence, in this order:**

1. A `/verification:measure` compare against a baseline captured before the change, at planning
   time.
2. When the `performance` plugin is enabled and no such baseline exists: an interleaved A/B run of
   the merge base against the head through `/performance:snapshot`'s harness. Check out the merge
   base (`git merge-base HEAD <base branch>`) in a second worktree outside the repository, run both
   arms interleaved in one session, and remove that worktree afterwards.
3. Otherwise the box reads `NOT VERIFIED: no baseline` and names what is missing: no planning-time
   baseline, and the `performance` plugin is not enabled.

**A not-applicable line** states why the box cannot apply to this phase, in terms the verifier can
check against the diff: for example, "Perf: not applicable, the phase changes only
`docs/onboarding.md` and no runtime code path". "Not needed" or "small change" is not a reason. A
line the verifier finds false (the diff does touch a runtime path) counts as an empty box.

**Verdict under `strict`:** `CONFIRMED` only when every box of every phase holds evidence or an
accepted not-applicable line. An empty box, or a perf box at `NOT VERIFIED: no baseline`, makes the
verdict `NOT VERIFIED` and the report names the phase and the box. Implementation gains no step from
this setting: the boxes are filled at verification time from what the change already produced.

```markdown
### Proof boxes (proof_level: strict)
| Phase | Unit | Live | Perf |
|-------|------|------|------|
| 1 <name> | <tests + assertions> / n/a: <reason> | <drive + check row> / n/a: <reason> | <measure compare or A/B result> / NOT VERIFIED: no baseline / n/a: <reason> |
```

## UI evidence contract

When the change ships anything to a browser, the verdict requires captured evidence, not a "looks fine" claim. When the consuming project documents its own evidence contract, that governs; otherwise apply this portable one:

- **When it applies.** Any change to components, templates, styles, or static assets shipped to the browser. Doc-only litmus: if no rendered pixel or runtime behavior can differ, the contract doesn't apply
- **Required artifacts:** pre-change snapshot, the action driven, post-change snapshot, console check (no new errors), network check (correct calls + status codes), and a behavior assertion
- **False-pass guard.** The assertion must be one of: text presence, element-role presence (from an accessibility snapshot), a geometry assertion, visual regression against a baseline, or an authored-test pass. A screenshot alone asserts nothing. The missing-toast failure mode is a page that looks fine while the expected element never rendered
- **Inspect the render.** Agents have passed UI changes as "looks good" over misaligned buttons, clipping, overlap and low contrast (user report, 2026-10-04), and an aria snapshot carries no layout. The verdict needs the layered render checks `/testing:run-e2e` defines, each with its result or why it did not run: an axe scan (necessary, not sufficient: report manual accessibility review as not performed unless a person did it), geometry assertions at two or more widths, a pixel baseline when the project keeps one, then a vision review of cropped screenshots whose findings are leads to confirm with a matching check (geometry for spatial leads, a measurable check such as a contrast ratio or baseline for the rest) or report as unconfirmed. "No issues found" from a vision review is never a pass
- **Storage.** Binary captures stay gitignored; persist an assertion-only manifest (frontmatter with `verified_at_sha`, a `## Reproduction` fenced block with the exact commands a reviewer runs locally, the artifacts table, the behavior assertion) beside the change's plan/notes artifacts. No absolute paths to gitignored captures
- **Degraded path.** In sandboxed/cloud sessions that cannot run a browser, say so explicitly and mark UI verification as not performed; never substitute a static read for runtime evidence silently

When `/verification:confirm outcome` produces a verdict, copy the required-artifacts table inline in the report and paste the manifest into the pull request body or the linked issue (SKILL.md), so reviewers need no local file.
