# unhobble: Phase 4, readd

1. Group ledger rows by suspected missing instruction. The gate: **at least two rows, same
   underlying cause.** One-off failures do not reopen a standing line; retry the task first.
   The grammar is shared with the Deletion watch: a row is one ledger line, rows that share an
   underlying cause form one group, and the commit that acts cites the rows. The watch defines no second
   grammar, only its own threshold: one attributed group ends a watch, where restoring
   here takes two rows in one group. That asymmetry is this skill's rule, not the spec's: restoring is cheap and
   reversible, and the removal is the risky act.

   **Ledger grouping.** No script parses `stumbles.md` (`instruction-files.sh` handles instruction
   files only), so read the table and cluster it by hand. Put each row under its suspected missing
   instruction, then merge groups whose rows share one underlying cause. Report every group as:
   the instruction, its row dates, and `clears` (two or more rows) or `below the gate` (one row).
   Rows marked `improvement` never count toward a group. Present the report and stop; restoring
   goes through steps 2 to 5.
2. For a root instruction file being restored whole,
   `<skill-dir>/scripts/instruction-files.sh restore <root> <pre-strip-commit> <name>…` puts back the names it
   is given, and only those. **Name the file the ledger defended; never restore the set.** A
   restore that returned every stripped file would hand back the instructions the ledger did not
   defend, which is the whole result this phase exists to protect. **`--all` is the abandon path,
   never the close path.** Closing an experiment normally leaves the undefended editorial surfaces
   retired, per steps 4 and 5 below; that is the finding, so a close never calls it. It is for walking the
   whole experiment back to its pre-strip state and discarding the result: it overwrites what is on
   disk rather than skipping it, and it removes an instruction file the pre-strip state did not have
   **and git tracks**. One that was never tracked it names and leaves, since git cannot tell a file
   the experiment created from one that predated it and was never committed, and deleting the
   second is unrecoverable; an abandon can therefore leave an untracked file of the experiment's own
   behind, named on stderr for the operator to remove.
   For each group that clears the gate, restore the narrowest instruction that addresses the cause,
   a single line or rule file rather than the whole pre-experiment surface, and cite the ledger rows in
   the restoring commit or an adjacent comment.
3. For instructions being rewritten rather than restored verbatim, route the text-level judgment to
   `audit-instructions` (same plugin), which owns instruction-content-vs-doctrine analysis.
4. Everything the ledger did not defend and that is editorial stays deleted. A consequential rule
   (the tier is defined in the first paragraph of [watch.md](watch.md); read it) the ledger did not defend is not left deleted on this ledger:
   restore it, or restore it and open a Deletion watch or run an eval of the governed behavior: only
   one of those makes its removal permanent.
   A rule matching a protected class in the [instruction exception
   register](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/instruction-exception-register/README.md)
   is restored regardless of whether the ledger logged a stumble against it. The strip itself
   is fine: it is reversible and branch-local, which is why the experiment may run over a protected
   rail at all. What the register forbids is leaving one deleted on the evidence of silence. A rail
   whose absence is unrecoverable will not usually announce itself inside one experiment window;
   "no stumble was observed" is the weakest evidence available against it, and the register exists
   because that inference is the one this phase would otherwise make. Restoring a protected rule
   this way is not a failed deletion, so do not count it as a retained surface in the ledger's
   defense tally; record it as a register hold with its class.
5. Close the experiment: final manifest update (`phase: closed`, surfaces restored vs retired
   counts, register holds and consequential rules sent to a watch listed separately), and merge or
   fold the experiment branch per the repo's normal PR flow. The register hold covers only protected rules, so before that merge run
   `/review:security-review` (if enabled) against the pull request. Its
   instruction-surface lens checks every rule the merge leaves deleted for a guardrail nothing else
   enforces. Without the plugin, record in the pull request body that the retired rules got no
   security pass.
