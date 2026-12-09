# Rung 1: known-location glob

Rung 1 of the recovery ladder in [`../SKILL.md`](../SKILL.md), the first thing tried and the only
rung that needs no transcript. Read-only throughout, like every rung. When it produces a strong,
recent candidate the ladder ends here and rung 3's grep machinery never runs.

Resolve `<memory_dir>/handoffs/` for the **current repo**,
never assume the literal `.work`; the memory root is consumer-configurable. Add the fallback
`<root>/handoffs/`, where `<root>` is what
`"$PY" -X utf8 "<plugin-root>/scripts/save_point.py" memory-root` prints (the writer's
own plugin-data derivation; never glob `CLAUDE_PLUGIN_DATA` directly, since it is not exported to
Bash-tool commands per the [plugin manifest reference environment variables](https://code.claude.com/docs/en/plugins/manifest-reference#environment-variables)),
**only when project-root resolution fails**: the
producer writes there only on its no-project-root branch, so inside a repo
that shared location holds unrelated sessions' save-points, and a newer one could hijack the
short-circuit ahead of the transcript holding this repo's lost handoff. Glob `*-handoff-*.md`,
keep only files whose frontmatter is `type: handoff`, rank by mtime. **Skip any file that still
contains a `<!-- FILL` slot:** it is a skeleton `save_point.py new` wrote that the producing
session never finished (compaction mid-fill, or a fix loop that ended unvalidated). Name it as an
unfinished skeleton in the report, with its path, so the operator can decide about it, and never
present it as the lost handoff; the engine refuses to emit from one. A strong, recent candidate
→ jump to step 4 (step 5's chain validation then locates the producer transcript by the file's
`session_id`, since this path found no transcript), **but run step 3's re-arm-note capture
before that jump**, or this short-circuit surfaces a looping handoff with its `/loop` re-arm
missing while step 4 claims to present it.

**A candidate of shape 2 or later carries its own resume prompt; print it from the file.** When the
frontmatter has `handoff_shape: 2` or higher (shapes 2 to 5), the file ends with a `## Resume prompt` section storing the
rails prompt exactly as the producer emitted it: the resume region, plus the goal region when a
goal applied, in the emitted order. Surface that whole section at step 4 as the recovered prompt,
never just the first rail pair: run
`"$PY" -X utf8 "<plugin-root>/scripts/save_point.py" emit <file>` through the
interpreter ladder the producer's structure doc shows (`python3`, then `python`, 3.10+). `emit`
prints the section verbatim; when the stored `Read @` path is not the file's real path (a file
preserved out of a removed worktree) it warns on stderr and prints the current path instead, so
the surfaced directive points where the file actually is. With no Python on PATH, print the
section with `sed -n '/^## Resume prompt$/,$p' <file>` and say that the `Read @` path is as
stored (no substitution ran); a stale path there is the same not-found-here condition as a
rooted miss and gets the same UNRESOLVED treatment, never "missing". A shape-1 candidate (no
`handoff_shape` key) has no such section; present its metadata as before and let the transcript
scan supply the prompt when the operator wants it. Nothing here reads the file's body beyond that
final section unless the operator asks about one, which is read by name with
`save_point.py read <file> --section "<name>"`, and the confirm gate still holds before any resume. Locate the producer transcript by the candidate's
own `session_id` (`<session_id>.jsonl` in a directory
`bash "<plugin-root>/scripts/transcript_dirs.sh" --scope repo --sources-file '<sources-file>'` prints
(`<sources-file>` is the `transcript_sources_file` option's value, `''` when unset), the
projects directory of each local transcript source, by default this host's configuration
directory; the same lookup step 5
performs, pulled ahead). That is a bounded, read-only read of one already-named file, not the
step-2 scan reintroduced. **Bind the note to this candidate by content, never by taking the
transcript's last one:** one session can emit several handoffs, so find the rails prompt whose
`Read @…` directive names this exact file and capture only the note adjacent to that block. A
tail read would hand back a later handoff's note, and if the loop was stopped and relaunched
with a different prompt in between, that re-arms the wrong recurring work, which is worse than
returning nothing. This is the same correlate-by-content rule the background-delivery screening
below already runs on. No block names this file, transcript missing, or no note → surface the
candidate without a note and say which, never block on it. **Exception. Operator says the handoff was
prompt-only:** then no file is the target (prompt-only writes none), and handoff files
intentionally accumulate, so a recent file here belongs to some *other* handoff. Skip this
short-circuit and go straight to the transcript scan. **Screen for background-delivery
save-points before short-circuiting:** `/session-flow:continue-in-background` writes an
indistinguishable `type: handoff` file with the same engine, but its rails prompt was
*delivered*, to the agent it launched. Locate the candidate's producer transcript by the file's
`session_id` and look for the launch signature (`claude --bg --name "continue-…"`, or the
continue-in-background invocation), then **correlate the launch with this exact file**: a
launch delivers one specific rails prompt, and its `Read @…` directive names the exact
timestamped file it delivered. The `--name "continue-<topic>"` slug identifies only the topic,
same-topic files from the same session all match it, so slug-only evidence is **ambiguous**
unless it uniquely resolves to one candidate. One session can produce a manual
handoff *and* later a background launch, and both files carry the same `session_id`, so a
session-wide signature match must never exclude by itself. **"Succeeded" means
verified-visible, not exit-0**, the producer itself warns a zero-exit `claude --bg` can still
be invisible and verifies the agent actually appeared, so exclusion requires transcript
evidence of that verification (the agent listed/confirmed); this definition governs every
screening site in this skill. Matched launch references this candidate and verifiably
succeeded → **recheck the current agent state before excluding**. Transcript evidence proves
only launch-time persistence, and a continuation that has since died leaves this save-point as
the artifact needed to restart the work.

**Read that state with `claude agents --json --all`, never the bare `--json`.** The bare form
lists active sessions only. A background session that has reached a terminal state is excluded
by the CLI and surfaces only under `--all`, where it carries a `state` (observed: `done`, which
reports completion, and `stopped`, which does not) in place of the active `status` (observed:
`idle`, `busy`). That is `claude agents --help` ("`--all`. With --json: also include completed
background sessions"), the same verified contract the `harness-ops` lane launcher relies on when
that plugin is enabled (as of 2026-08-09; recheck when `claude agents --help` changes the
`--all` description or the `state` and `status` values). **So absence from the bare list is
not evidence of failure: a continuation that finished the work successfully looks exactly like
one that died.** Resolve four ways, and never collapse them:

- **Live**. Present with an active `status`. The work is in progress, so the save-point is not
  the lost handoff: exclude it from the default winner, say so, point the operator at
  `claude agents`, and keep looking for the older manual handoff.
- **Terminal and completed**. Present under `--all` with a `state` reporting completion.
  **Also exclude it from the default winner**, and say the continuation finished rather than
  failed. This branch is why the recheck cannot key on presence alone: presenting a completed
  continuation's save-point as the lost handoff invites the operator to redo work already done,
  and it can bury the older manual handoff they were actually looking for. Point them at that
  session's output, not at a rerun.
- **Terminal and not completed**. Present under `--all` with a `state` that does not report
  completion (an interrupted or stopped one). **Keep** the candidate as the restart artifact and
  name the state observed. This is the case the recheck exists for.
- **Absent even from `--all`**. **UNKNOWN, never "failed."** The `--all` history is bounded, so
  a long-finished session can age out of it, and a lookup that cannot see a session cannot say
  why. Keep the candidate, and report that the continuation's outcome could not be determined
  instead of asserting a failed background attempt.

Read the `state` value as reported and say which branch it took, the values above are observed,
not a closed set, so an unfamiliar one is reported rather than forced into a branch. **Key the
lookup on the launched session's `sessionId`/`id`, the `claude agents --json` field, not the
`session_id` this file uses elsewhere for transcript frontmatter, when the launch-verification
listing recorded one in the transcript.** With no recorded ID the recheck is UNKNOWN and the
candidate is kept, and that holds even when the `--name "continue-<topic>"` slug matches exactly
one entry: `--all`'s history is bounded, so the candidate's own session may have aged out while a
newer same-topic continuation remains, and a unique match is then a different session wearing the
same name. Uniqueness at snapshot time is not identity across time. The slug is the same
ambiguous key here as at launch time, and no match count makes it unambiguous. Launch references
a different file, failed at launch, or is unverified/ambiguous → keep the candidate (surfacing
the provenance at the confirm gate when ambiguous). **This four-way resolution governs every
screening site in this skill, prompt-only included.**

**This rung searches the current repo only.** Step 2's transcript scan already recovers handoffs
written in other repos, since transcripts are indexed by session, not repo.

**A candidate of shape 3 or later (3, 4 or 5) names its repository; a shape-1 or shape-2 one does not.** Run
from a directory that is not the worked-in repo but has its own handoffs dir, the glob returns
conforming `type: handoff` files from unrelated sessions and the target is not among them. A
candidate of shape 3 or later has `repo:` frontmatter that is the identity its `Handoff origin:` line carries: the `origin`
remote's URL with credential userinfo removed (a bare `git@` ssh account is kept;
`git remote get-url origin`), or the repository
root's directory name when there is no remote. Compare it with the current repo's value before
any transcript scan: a match is this repo's candidate; a mismatch drops the candidate from this
rung and names it in the report as another repository's handoff. Shape-1 and shape-2 files
record no repository identity: their frontmatter carries `type`, `date`, `topic`, `session_id`
and `previous_handoff`, and nothing here can reject a same-cwd, different-repo one of those.
So prefer the transcript scan whenever a
shape-1 or shape-2 candidate is merely recent rather than clearly this work's, and never present
one as repo-verified. Do not read the repository off the producer transcript as a
substitute: that transcript may be absent, which is why transcripts are the reliable index over
the filesystem, and it returns nothing for a rootless handoff, exactly where a correlation check
is needed.
