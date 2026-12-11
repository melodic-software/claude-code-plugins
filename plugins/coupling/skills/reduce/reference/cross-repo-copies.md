# Copies between repositories

Phase B's scan of what two or more repositories in scope copy from each other: the repository
altitude's "copied code or prose that must track its source" in
[coupling-model.md](coupling-model.md). It runs only when the target names two or more
repositories.

1. **Exclude what a mechanism owns.** Read each repository for a mechanism that already owns
   copies: a sync manifest that pushes files into other repositories, or a vendoring registry that
   lists each copied file and its source. Write the paths each declares, one per line, to a file
   with the Write tool: `owner/name:path` for one repository, a bare path for every one.
2. **Measure.** Run `cross-repo-dups.py` once, with every repository root, in the command SKILL.md
   phase B gives. It reads each repository at `origin/HEAD` (else `HEAD`) from its object store, so a dirty or
   stale working tree changes nothing, and prints:
   - an `exact` row per file blob tracked in two or more repositories;
   - a `diverged` row per file name whose content differs between repositories, with the lowest
     line similarity between variants; `--min-similarity` (default `0.35`) drops unrelated filename
     collisions below that floor while keeping drifted copies and unknown-similarity (`?`) rows;
   - `excluded` counts for managed copies, files whose header says they are generated,
     eval, test, fixture, vendor and snapshot paths, and empty files;
   - `--json` emits the same rows as a JSON array of objects.

   The script's docstring has the full row format.
3. **Measure co-change.** Run `cross-repo-cochange.py` once, with the same repository roots, in
   the command SKILL.md phase B gives. It reads each repository's history at the same ref, from
   its object store only, and prints a `cochange` row per repository pair whose commits change
   together: the same author within `--window-hours` (default `48`), or the same issue or PR
   cited, over `--since` (default `90 days ago`). Each row carries both commit counts, the
   co-changing count, the coupling ratio (co-changing / the smaller count), shared references and
   lockstep pin bumps. Bot authors are left out unless `--all-authors`; pairs under
   `--min-commits` (default `5`) or `--min-coupling` (default `0.30`) print as `below` rows. A
   shallow clone prints a `gap` row. No row names a person. `--json` prints a
   `candidate-handoff/v1` envelope of Rung 2 candidates. The script's docstring has the full row
   format. A copy from step 2 in a pair that also co-changes is evidence the copies really must
   track each other; a pair that co-changes with no copy is a coupling between the repositories
   for phase C to explain (a shared contract, a pinned dependency, one person's habit).
4. **Verify in phase C.** Each row is a candidate. Identical bytes can still encode different
   knowledge (a stock license header, a `.gitignore`): a row is a finding only when the copies
   must change together. A managed copy that differs from its source is a finding for the
   mechanism that owns it, not a new copy.
5. **Route.** A confirmed copy is a route-step entry whose remediation is "Point, don't copy" in
   [remediations.md](remediations.md), ledgered and filed in the repository that holds the
   source. The copies change to point at it in their own repositories' pull requests.
