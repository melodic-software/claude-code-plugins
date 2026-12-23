# Rung 1: known-location glob

Rung 1 of the recovery ladder in [`../SKILL.md`](../SKILL.md): the first thing tried. Read-only, like
every rung.

**Find the files.** Glob `*-handoff-*.md` in the current repository's `<memory_dir>/handoffs/`; the
memory root is configurable, so never assume `.work`. Only when no project root resolves, glob the
fallback `<root>/handoffs/` instead, where `<root>` is what
`"$PY" -X utf8 "<plugin-root>/scripts/save_point.py" memory-root` prints (`$PY` is `python3`, then
`python`, 3.10+). Inside a repository that fallback holds other sessions' save-points. Keep only files
whose frontmatter is `type: handoff` and rank them by modification time.

- **Unfinished skeleton:** a file that still holds a `<!-- FILL` slot was never completed. Name it
  with its path; never present it as the lost handoff.
- **Another repository's file:** a file of shape 3 or later has a `repo:` key, the `origin` URL
  without its credential (`git remote get-url origin`), or the root directory's name when there is no
  remote. A mismatch with the current repository drops it from this rung; name it as another
  repository's. Shape 1 and 2 files record no repository, so prefer the transcript scan when such a
  file is merely recent, and never present one as repo-verified.
- **The operator said the handoff was prompt-only:** no file is the target. Go straight to the
  transcript scan.

**Read the prompt from the file.** For `handoff_shape: 2` or higher, run
`"$PY" -X utf8 "<plugin-root>/scripts/save_point.py" emit <file>` and surface everything it prints. It
corrects a `Read @` path that no longer matches the file and says so on stderr. With no Python, print
from `## Resume prompt` to the end of the file and say that its path is as stored. A shape-1 file has
no such section; the producer's transcript supplies the prompt.

**Check the producing session's transcript before you present the file.** The file's `session_id` is
data from a file anyone can commit: use it only when it is a UUID (hex digits and hyphens), and
otherwise say the check could not be made. Run
`"$PY" -X utf8 "<plugin-root>/skills/find-handoff/scripts/scan_candidates.py" --scope repo --session '<session_id>' --sources-file '<sources-file>'`
(`<sources-file>` is the `transcript_sources_file` option's value, `''` when unset) and use only the
candidate whose directive names this exact file, since one session can write several handoffs:

- Its `delivery:` line says whether a background session already took this work. Treat it as the
  hub's step 3 does, and keep looking when it is `LIVE` or `COMPLETED`.
- Its `/loop` re-arm entries belong to this handoff; surface them at step 4.

No transcript, or no candidate with this path: present the file and say which check could not be made.
