<!-- GENERATED from lib/setup-apply.md by scripts/sync-shared-copies.sh. Do not edit this copy:
edit the canonical source, then rerun the script. -->

# Setup apply: defaults, diff, convention-home offer and verify

The shared steps a setup skill's `apply` runs around its `setup-apply.mjs` write. The setup skill
supplies `<file>` (the team file it writes, such as `docs/conventions/<plugin>.yaml`) and
`<apply-script>` (its quoted `setup-apply.mjs` path), and says what its own script checks before it
writes.

## Defaults

Pass a key the operator accepts at the plugin default as `--default <key>` instead of
`<key>=<value>`, so a later change to that default reaches it; `<key>=<value>` records the team's
choice, which the script never changes. The script also records `written_against` and
`provenance:`, so a file with no record, or one written against another plugin version, shows a
diff even when no value changes.

## A file that would change

An existing file that would change exits 3 and prints a unified diff without writing. Show the
operator that diff and ask whether to write it. Only on an explicit yes, re-run the same call with
`--yes`; on anything else, stop with the file unchanged. A request to "set it" is not a yes to a
diff the operator has not seen. When the convention-home offer prints below the diff, ask about it
too (the next section) before any re-run, since `--yes` writes both.

## The convention-home offer

When the repository's `AGENTS.md` or `CLAUDE.md` binds no convention home, the script prints an
offer: with the operator's confirmation it adds a convention-home pointer region to that
instruction file (creating `AGENTS.md` when neither exists or `CLAUDE.md` only imports it) and the
personal override ignore line `docs/conventions/**/*.local.*` to `.gitignore`, the only files
`apply` writes outside `docs/conventions/`. It prints the offer at the end of an exit 0 run and
below the diff of an exit 3 run, so show the operator stdout on exit 0 too. Ask whether to add the
region and the ignore line. Only on an explicit yes, re-run the same call with `--yes`, which also
writes any diff shown with it. On a no, run `<apply-script> --decline` alone: it records the
decline in the instruction file, and the next run does not offer again. To write a shown diff
without the region, run `--decline` first, then the same call with `--yes`. When the instruction
file or `.gitignore` is a symlink or hard link the script will not write through, it prints a
one-line refusal in place of the offer, with the same exit code: show it, and do not re-run with
`--yes`, which that refusal stops with exit 1. A refused instruction file refuses `--decline` too,
so the operator fixes the link or adds the region by hand.

## Verify

Re-run `check` and report the value it reports, not the value written. Then the tracked-file pair:
`git check-ignore -v <file>` reports no match (a match means the team never receives the file: say
so, and leave `.gitignore` to the operator), and `git ls-files --error-unmatch <file>` exits 0.
Non-zero right after a fresh write means "written but untracked: commit it to share with the team",
never success.
