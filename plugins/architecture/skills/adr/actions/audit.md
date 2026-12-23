# audit

List the records the code, a later decision or the admission test no longer backs, and those whose
text has gone stale. Read-only: writes, deletes, moves and commits nothing; acting on a candidate is
[`prune`](prune.md)'s. Done when `git status --porcelain` is exactly what it was before the invocation.

## Steps

1. Discover the convention ([record Step 1](record.md#step-1-discover-the-convention)). With none,
   report the rungs searched and stop. Skip records in the archive folder, and, only when
   `adr_retirement` resolves to `supersede`, records whose status says wholly superseded or
   withdrawn, since that is where the setting leaves them. Every other record is judged whatever its
   status says. Done when the records to check are listed.
2. Check each record against the code, its history and the
   [admission test](record.md#admission-test-advisory), done when every listed record has one verdict,
   the first that fits:
   - **Already retired**: its status says superseded, retired or withdrawn as a whole. Evidence: the
     status line, and the successor if it names one.
   - **Gone**: what it decided (a library, service, folder, setting or pattern) no longer exists in
     the code. Evidence: the search that found nothing, and the commit that removed it.
   - **Contradicted**: a later commit or record decides otherwise, in whole, or in part where no
     later record holds the changed part (name the part). Evidence: the commit, or the record's
     `file:line`.
   - **Fails admission**: one of the test's three parts fails (name it), or the decision is still
     provisional on a prototype that has not run. Evidence: the record's `file:line`. When the third
     part fails because the reason is stated elsewhere, name the live file and line that states it; a
     file that is itself a retire candidate does not count.
   - **Same decision**: another record here holds the same decision. Evidence: both identifiers, and
     which one already states it.
   - **Stale text**: in force, but the text is wrong in places, layered with amendments, or marked
     amended or superseded in part where a later record already holds the changed part and what is
     left passes the admission test. Evidence: the stale lines.
3. Run [record Step 3](record.md#step-3-retire-a-record)'s searches, reasons with no other home and
   the citation sweep, for each record its [life cycle](record.md#life-cycle) would retire. The new
   record is the one that replaces it; with none the proposal is drop. A Stale text record keeps its
   number and file name, so it needs neither. Done when every such candidate has its hits listed, or
   none.
4. Report the candidates grouped by those verdicts, in that order, each with identifier, title,
   evidence, what the life cycle does with it, and its reasons to move and citation hits, then the
   count of records still backed. Done when the report is delivered.

## Several repositories

With no target form, the audit covers this repository, exactly as above. A target form resolves,
counts and fans out the repositories as target-scope.md says, and steps 1 to 3 run once per
repository with its root anchored, reading it at `origin/HEAD` as target-scope.md "Resolving
repositories" says: each walks its own ADR ladder from its root and sweeps its own citations with
`git -C <root> grep -n <pattern> origin/HEAD`. Every candidate carries its repository
(`owner/name`), and the report merges them as target-scope.md "Merging findings" says.

The report adds a last group, **Recorded in several repositories**: one decision held as a record
in two or more repositories, one row listing each. Its proposal keeps one record, in the repository
whose code enforces the decision, retires the others under the [life cycle](record.md#life-cycle),
and points their citations at the kept record by full URL. When none or several enforce it, the
repository the instructions name for cross-repository decisions (an `AGENTS.md`, `CLAUDE.md` or ADR
convention of a repository in scope) keeps it; with none named, the row asks.
