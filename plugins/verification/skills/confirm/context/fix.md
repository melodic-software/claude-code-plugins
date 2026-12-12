# Fix Confirmation Mode

Structured confirmation that a bug fix actually resolves the reported issue. Core question: "Is the original symptom gone, and did the fix introduce anything new?"

## When to use

- A bug was reported and a fix was implemented
- User asks "is this fixed?" or "does this resolve the issue?"
- `/testing:fix-failing` (reproduce-fix-retest-regression) cycle completed and needs summary evidence

## Process

### 1. Restate the original problem

Find the bug report, error message, or symptom description through the intent ladder in [intent.md](intent.md). Restate clearly:

- **What was happening?** (symptom)
- **What should have been happening?** (expected behavior)
- **Under what conditions?** (reproduction steps)

If the original problem description is vague, ask user to clarify before proceeding.

### 2. Confirm the fix addresses the root cause

The fix should address root cause, not the symptom:

- **Root cause fix**: "Null check was missing because the query returned null for deleted users" → added null handling in the query
- **Symptom fix**: "Added a try-catch around the null reference exception" → exception is suppressed but underlying issue persists

If the fix appears to be a symptom fix rather than a root cause fix, flag it.

### 3. Evidence checklist

| Evidence type | Source | Status |
|--------------|--------|--------|
| **Reproduction test** | A test that fails on the pre-fix code and passes on the fix | Required |
| **User-flow reproduction** | When the symptom was reported at user level (a UI, an API response), a user-flow test through that surface, not only a unit test at the guessed root | Recommended (NOT VERIFIED without it) |
| **Regression tests** | All existing tests still pass | Required |
| **Root cause identified** | Explanation of why the bug occurred | Required |
| **Fix is minimal** | Only the necessary change was made, no unrelated changes | Recommended |
| **Sibling check** | Similar code paths checked for the same bug pattern | Recommended |

### 4. Verify the reproduction test

Gold standard for fix confirmation is a test that:

1. **Fails** when run against pre-fix code (proves the bug exists)
2. **Passes** when run against fixed code (proves the fix works)

If `/testing:fix-failing` was used, this test should already exist. Reference it by name:

```text
Reproduction test: returns_null_when_user_is_deleted  # name it per your framework's convention
- Fails on commit abc1234 (pre-fix): the reported failure (e.g. a null-dereference crash)
- Passes on commit def5678 (post-fix): returns null as expected
```

If no reproduction test exists, flag this as a gap.

**Reproduce at the level the symptom was reported.** When the report came from a user-facing surface (a UI, an API response), the reproduction is a user-flow test through that surface that fails on the pre-fix code. A unit test at the guessed root cause proves the guessed code changed; if the guess was wrong, it passes while the reported symptom remains. Keep the unit test as well when it pins the root cause. When no user-flow test can run here (no browser, no running app), say so and mark the user-level reproduction NOT VERIFIED rather than counting the unit test in its place. Basis: the end-to-end slice of the agent-self-check research (repo gap; the external guidance behind it is held there as a Gap, not settled). Recheck trigger: that slice's Gap row is graded.

### 5. Verify regression

All existing tests must still pass. Reference the Stage 1 mechanical-prerequisite results from `/verification:confirm`.

Pay special attention to tests in same module or feature area as the fix. These are most likely affected by unintended side effects.

### 6. Report

```markdown
## Fix Confirmation

### Original Problem
- **Symptom**: <what was happening>
- **Expected**: <what should have been happening>
- **Conditions**: <reproduction steps>
- **Intent source**: <rung> (<PLAN.md slug, pull request, issue, or conversation>); intent drift: <none | each contradiction>

### Root Cause
<what caused the bug and why>

### Fix Applied
- **Files changed**: <list>
- **Approach**: <what the fix does>
- **Root cause vs symptom**: ROOT CAUSE / SYMPTOM ONLY

### Evidence
| Check | Status | Details |
|-------|--------|---------|
| Reproduction test exists | PASS/FAIL | <test name> |
| Reproduction at the reported level | PASS/FAIL/NOT VERIFIED/N/A | <user-flow test name, or why none ran; N/A when the symptom was not user-facing> |
| Reproduction test fails pre-fix | PASS/FAIL/NOT VERIFIED | <evidence> |
| Reproduction test passes post-fix | PASS/FAIL | <evidence> |
| All existing tests pass | PASS/FAIL | <from Stage 1 results> |
| Fix is minimal (no unrelated changes) | PASS/FAIL | <assessment> |
| Sibling code paths checked | PASS/SKIP | <findings> |
| Observation check | RULED OUT/RULED IN/NOT VERIFIED/N/A | <per failed check: the observation suspected first, the second route observed, and whether that ruled the observation in or out; N/A when no check failed> |
| Verifier model | <model> / NOT MATCHED | <model passed to the fresh-context verifier, or: producing model unknown> |
| Verifier verdicts | <each, in order> / none | <each verdict returned on this head, as returned; the last is the verdict; or why no verifier ran> |

### Sibling Check
<did the same pattern exist elsewhere? If so, were those instances fixed too?>
```

**Criterion rows.** The first `--row` the verdict record stores (SKILL.md, "Record the verdict for
the head it judged") is the reported symptom: the Symptom, the Files changed, the reproduction test,
and its result on both commits, such as `fails on base, passes on head`. A second row covers
regression: `existing tests still pass`, the suite Stage 1 ran, and its result. Any other
acceptance criterion the bug report states gets a row of its own.

### 7. Verdict

- **CONFIRMED** if the reproduction test passes, regressions pass, the root cause is addressed, sibling code paths were checked, and a user-level symptom has a user-level reproduction
- **NEEDS WORK** if no reproduction test exists, existing tests fail, or the fix is symptom-only
- **NOT VERIFIED** if the symptom is resolved but the root cause is uncertain, sibling code paths were not checked, or a user-level symptom has only a unit-level reproduction; name each gap
- **NOT VERIFIED: no intent source** if the intent ladder ([intent.md](intent.md)) found no bug report and no one can be asked
