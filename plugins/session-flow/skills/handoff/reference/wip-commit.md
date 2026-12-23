# WIP commit: refusal checks, staging and record

Read this once `wip_commit` resolves `true` for a handoff that qualifies ("WIP commit on an
explicit pause" in `SKILL.md`).

**Refuse, commit nothing, and say why in the save-point** when any of these holds. Read each
from git, one command per call:

- A sequencer operation is in progress: `git rev-parse --git-path <name>` names an existing path
  for `MERGE_HEAD`, `REBASE_HEAD`, `CHERRY_PICK_HEAD` or `REVERT_HEAD`, or for the `rebase-merge`
  or `rebase-apply` directory. A commit now would conclude that operation under a pause subject.
- HEAD is detached: `git symbolic-ref -q HEAD` prints nothing.
- HEAD is the default branch: `git symbolic-ref refs/remotes/origin/HEAD` names the same branch
  as HEAD. When that command fails (no origin HEAD), the default branch is unknown: refuse.
- A path is partially staged: it appears in both `git diff --cached --no-renames --ignore-submodules=none --name-only -z` and
  `git diff --no-renames --ignore-submodules=dirty --name-only -z`. The unstaged hunks are a choice the user made; staging them undoes it.
- A path outside this work holds staged changes. A commit takes the whole index, so it would
  carry that path along.

**Before you stage.** Run every git command here from the root of the checkout you commit in, and pass
`<list>`, the file of paths below, as a quoted absolute path, since the save-point folder can be in
another checkout. The paths inside the list are relative to that root.

The list is temporary. Write it in the save-point folder (`.work/handoffs/` by default), on the
prompt-only path too, because a temp directory can refuse the write. Name it `<TS>-wip-paths.txt`.
Before the write, run steps 1 to 3 of the full-path write procedure
([structure.md](../../../reference/structure.md)) in the checkout that holds that folder, so the file
never shows as untracked. When step 2 refuses the memory root, or a write there fails, refuse the
commit and go on with the handoff. Delete the list before you write the save-point or the resume
prompt, whatever the outcome. If the delete fails, name the file there.

Before the `git add` below, drop each list entry that the check before it does not name. When the list
is empty, then or from the start, this step stages nothing: skip the `git add` and every unstage, and when
nothing was staged before either, make no commit and record "nothing to commit".

When none of the refusals above holds, go on:

**Otherwise commit.** The paths are the tracked files this work changed. Paths are data: never type one
into a command line.
Write the list NUL-separated to a file with the Write tool, check each entry against
`git diff --no-renames --ignore-submodules=dirty --name-only -z` output, and stage with
`git --literal-pathspecs add -u --pathspec-from-file=<list> --pathspec-file-nul`, which never picks up an untracked
file. A tracked file changed outside this work stays out of the commit, and the save-point lists it
as left uncommitted.
**When that `git add` exits non-zero, refuse.** It has staged some paths and skipped others, and what git
suggests next is not for this step: never add `--sparse` or `--force`, stage the skipped path another way,
or change the sparse checkout. The user set that limit, and saying that the files belong together does not
lift it. Unstage what this step staged, commit nothing, and give the user the command that would stage the
skipped path, in the save-point: `git --literal-pathspecs add`, any flag it needs, `--`, then the path in
single quotes, run from the checkout root. A path is untrusted text: when it holds a single quote, a
newline or another control character, name it there and give no command.
When the user had already staged a dropped file whole, it is still committed. When it is a submodule whose
changes are all uncommitted inside it, it is not, and the save-point lists it as left uncommitted.
Stage, check and commit in three separate Bash calls, and read each result before the next one: a script
that does all three commits whatever did stage.
After staging and before the commit, check that
`git diff --cached --no-renames --ignore-submodules=none --name-only -z` names every listed path, and
that each file it names belongs to this work. If either fails, unstage what this step staged and refuse.
Commit with the subject `chore(wip): <one-line state of the work>` and the
repository's usual body and trailer rules, with every commit hook running. When a hook rejects the
commit, do not retry it with hooks skipped and do not reword it to get past the hook: unstage the
paths this step staged (`git --literal-pathspecs restore --staged --pathspec-from-file=<list> --pathspec-file-nul`, the
list holding only the paths that had no staged change before), leave the work in the working tree,
and state the hook's message in the save-point. Never push.

**Record it.** In the file `save_point.py new` writes, put the commit SHA and subject on the `did:`
line of "This session", or the refusal and its reason there instead, and list every path left
uncommitted, untracked ones included, under "Environment to re-establish", since the commit left
them out. A file written by hand in shape 2 has its own sections for these: "Side effects already
applied" and "File roles in this work". On the prompt-only path, which writes no handoff file, the
same facts go into the resume prompt as one bullet.
Keep the `did:` text on one line and write `/` for any `|` in it: `validate` rejects a `|` there.
