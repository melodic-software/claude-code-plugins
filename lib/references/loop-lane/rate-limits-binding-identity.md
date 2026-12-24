# Rate-limits binding: drift checks and account identity

**What the [registry-and-scan pair](rate-limits-binding-contract.md) guarantees, stated exactly.**
Every tracked file carrying the floor is either a
registered consumer, compared on every run, or a member of the check's own `DATA_CARRIERS` list,
which is what a file holding the marker as test data or illustration goes on. Both lists live in the
check: `--list` prints every consumer and every carrier the scan finds, with data carriers marked
exempt and their reason; a passing `--check` run names every data carrier and counts the consumers
it compared; and both fail on an entry that has gone stale. So the checked set equals the carried
set minus a finite, enumerated, reviewed exception
list. It is deliberately not phrased as an equality, because an exception list exists and a claim of
"provably equal" would be an unbacked assurance.

**A file cannot excuse itself, and that is why the exception list is not an in-file annotation.**
An annotation on the shape `# lane-coverage-ok:` uses anchors to a syntactic site, a job key,
which bounds what it can excuse: `scripts/check-lane-coverage.sh` reads it only as a trailing
comment on the key line or inside the contiguous 2-space comment block directly above the key, where
a blank or any other line ends the block. A file has no such site, so any file mentioning the token anywhere, in prose or in a fixture string, would exempt its own floor
copy and drift unwatched. With the exception list in the check, a new data carrier costs an edit to
the gate, which is the review the exception needs.

**Neither half is optional, and path shape cannot supply either.**
`scripts/check-cross-plugin-source-drift.sh`, the repo's general copy-drift gate, cannot catch this
case: it skips `SKILL.md` by basename, and it clusters copies by identical
path-within-plugin, while these copies sit at unrelated paths. Copies can stay identical to each
other, which is the half a reviewer notices, while all of them drift from the reader contract, so
the check compares each copy against the contract. The scan exists because a registry alone can
miss a copy nobody registered.

**Single-account-per-machine is a known gap, not a safe assumption.** The snapshot file is
last-writer-wins: without an account identifier, a machine running lanes under more than one
account would feed one account's healthy windows to lanes running on the exhausted one, with no
way for the guard to detect it. Same-machine account rotation happens because the owner rotates accounts
by hand on the rate-limit alerts.

This is a **gap**, not an invariant. Assuming one account per machine describes how the guard is
built, not a rule, and it fails open in a contract that fails closed on every other unresolvable
input. It would also build a solo-operator assumption into a contract whose sibling "assumes no
machine, org size, or budget"
([`routines.md`](../../../plugins/autonomy/reference/routines.md) §Hosting stance): a
multi-account machine is an ordinary team and multi-tenant shape. Calling it a gap keeps anyone
from assuming nothing is missing.

**The resolution is account identity, which has three sides.** The snapshot file carries an
`account.email` field naming the account whose windows a snapshot describes, present whenever the
writer could attribute the observation and absent rather than wrong when it could not
(`plugins/rate-limits/reference/reader-contract.md`, "Snapshot file shape"). Reader-side
invalidation of latched state is **required** in the inlined floor's "Account switch" bullet: a paused
lane records the account of the snapshot that tripped the pause (not the account `.claude.json`
names at pause entry, because the snapshot can be as old as the floor's staleness rule allows), reads
`.oauthAccount.emailAddress` directly from `${CLAUDE_CONFIG_DIR:-$HOME}/.claude.json` at pause entry
and on every wake and Monitor tick, and on a change drops the latch and resumes when the new account is
below the pause threshold, or re-latches against the new account's `resets_at`. One branch goes
past "drop when the new account is below the threshold": when no fresh snapshot attributes the
new account, its windows are unknown, so the lane drops the latch and runs reactive-only, the
outcome the staleness rule already gives unknown windows. The lane-floor re-audit is the drift
gate's job: `scripts/check-loop-lane-floor-drift.sh` fails when any registered copy of the floor
block differs from the reader contract's.
