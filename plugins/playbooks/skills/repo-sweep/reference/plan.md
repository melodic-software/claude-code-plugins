# plan

Recommend what to run in this repository, let the user choose on the selection page, then create
the sweep branch, worktree, and draft PR. `S` below is `<skill-dir>/scripts`, `C` is
`<skill-dir>/catalogs/hygiene.md`, and `W` is `.work/repo-sweep/` in the repository root
(create it). Run from the repository's main checkout or any worktree of it.

Sweeps run in worktree-isolated sessions. Call each script in `S` by its path (`S/state.sh`, not
`bash S/state.sh`; the scripts are executable). Run each git command as its own Bash invocation,
never combined with `&&` or other commands in one call. The record for these shapes is in
`SKILL.md`.

## 1. Check for an existing sweep

Run `S/state.sh` and act on its exit code:

- 0, 12, or 13: this branch is already a sweep with an open PR. Say so and point to
  `/playbooks:repo-sweep next` (13: every step is done; point to `/source-control:pull-request
  ready`). Stop.
- 14: one open sweep exists on another branch. Show its `pr` and `branch` lines and point to
  `next`, which resumes it. Stop.
- 15: several open sweeps exist. List the `sweep <n> <branch>` lines, ask which to resume, and
  point to `next` on that branch. Stop.
- 10 or 11: no open sweep. Continue.
- Anything else: show the error and stop.

## 2. Recommend

1. Run `S/history.sh C` and write its stdout to `W/recs.tsv` with the Write tool, not a shell
   redirect. A stderr warning that `gh` failed means history came from trailers only; say so.
2. For every entry, judge its `applies-when` (column 7 of `S/catalog.sh C`) against this
   repository with cheap evidence: `git ls-files`, file globs, `ls`. When it does not hold, set
   that row's recommendation in `W/recs.tsv` to `not-applicable` and the reason to the evidence
   (for example `no tracked *.test.* files`). Keep reasons to one line with no tabs.
3. For every entry with an `issue`, run `gh issue view <n> -R <plugin-repo>
   --json state -q .state` (`<plugin-repo>`: SKILL.md, Scripts). `CLOSED` means the skill no longer needs its override: add
   `override removable: #<n> closed` to the reason and list it at the end of the report.
4. Resolve arguments in angle brackets (`<human-facing markdown files>`, `<eval suite paths>`,
   `<instruction roots>`, `<area>` as one focus area, a comma list, or `all` expanded to focus
   area names) to concrete values for this repository and show them. `next` resolves them again
   when the step runs.

## 3. Show and select

1. Print a table in chat with every catalog id in catalog order: id, recommendation, reason,
   default checked (`checked` column, false for `not-applicable`). Every id appears, so a
   headless run still shows the full plan.
2. Run `S/render.sh --page C W/recs.tsv` and write its stdout to `W/plan-page.html` with the Write
   tool, not a shell redirect. Open it with
   `node "<plugin-root>/lib/open-file.mjs" "W/plan-page.html"` and give the absolute path it
   prints (when it finds no opener, the user opens that path). An unattended or headless run (loop,
   lane, CI, background, `dontAsk`) skips the helper and gives the path only; the rest of when to
   open is in [rendered-views, "Opening a rendered file"](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/rendered-views/README.md#opening-a-rendered-file). When the
   `SendUserFile` tool resolves in this session, also send the page with it, as SKILL.md's
   Boundary section says. The page
   lets the user tick, untick, and drag entries, add an optional comment, and copy the
   `repo-sweep-selection:` line (followed by an optional `comment:` line).
3. Fallback when the page cannot be opened: print the output of `S/render.sh --checklist C
   "repo-sweep-selection: <default checked ids, comma-separated>" W/recs.tsv` and ask the user to
   edit it in chat; convert their edited list back to a selection line.
4. Wait for the selection line (and any `comment:` line, which carries user feedback to address
   before creating the sweep). Validate the selection with `S/render.sh --checklist C "<line>"
   W/recs.tsv` (it reads the first `repo-sweep-selection:` line), then write its stdout to
   `W/checklist.md` with the Write tool, not a shell redirect; exit 1 names the bad id.

## 4. Create the sweep (after user approval)

Show the checklist and the branch name, and ask for approval to create the branch, push, and
open the draft PR. Then:

1. Branch: `chore/repo-sweep-hygiene-<yyyymmdd>`. When that name exists locally or on origin
   (`git ls-remote --heads origin '<name>'`), append `-2`, `-3`, and so on.
2. Worktree: invoke `/source-control:worktree` via the Skill tool to create a worktree for that
   exact branch off the up-to-date default branch. If the `source-control` plugin is not enabled or
   the skill cannot take an exact branch name, run
   `git fetch origin`, then `git worktree add -b '<branch>' '<path>' 'origin/<default-branch>'`
   at the path it would have used, and say once that the `source-control` plugin would create and claim it. All later commands run in that worktree.
3. Seed commit, since GitHub refuses a PR with no commits: `git commit --allow-empty -m
   "chore(repo-sweep): seed hygiene sweep"`, then `git push -u origin '<branch>'`.
4. PR body in `W/pr-body.md`, per the repository's PR body convention when it has one, else:

   ```markdown
   No related issue: repo hygiene sweep

   ## Summary

   <contents of W/checklist.md>

   ## Fix

   Runs the hygiene playbook one step per commit. Each step commit carries a `Scope decisions:`
   section and `Playbook-Step:` trailers naming the skill versions that ran.

   ## Verification

   The last step runs verification:confirm. Each step's findings were reviewed before its fix.

   ## Related

   Playbook: /playbooks:repo-sweep, catalog hygiene.
   ```

5. `gh pr create --draft --base <default-branch> --head <branch> --title "chore: repo hygiene
   sweep <yyyy-mm-dd>" --body-file W/pr-body.md`. Confirm with `gh pr view --json body -q .body |
   grep -c 'repo-sweep:begin'` printing 1.

## 5. Hand off

Print the PR URL and the worktree path, then: open a session in the worktree, `/clear` between
steps, and run `/playbooks:repo-sweep next` (or `/playbooks:repo-sweep next --from-audit <run-dir>`
when consuming outputs from an earlier `/playbooks:repo-sweep audit` fleet pass). Writes stay one
worktree and one PR per repository.
