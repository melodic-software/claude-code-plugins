# Verifier verdict: untrusted context

- a `fail` artifact tied to it (its number or one of its commits) whose run cannot be read, an
  untied `fail` whose run is readable and of verifier origin but whose verdict record cannot be
  downloaded, or any other failed read, refuses (`verify:unreadable`). An untied `fail` whose run
  cannot be read is ignored. One unreadable record of an untied `fail` therefore blocks every pull
  request until it can be read, expires or is deleted;

- every counted `pass` or `pass-notes` for this pull request at the head is checked, whatever order
  the listing returns them in, and the merge is allowed only when each allows (a changed spec is
  reported before an untrusted one). Each refuses (`verify:spec-changed`) unless the
  pull request's closing issues in this repository now (or, with none, its `Refs:` issue, read as
  resolve-pr reads it) are the ones its verdict recorded, none
  was edited after the verdict's run started, and each issue's spec comments (written, and last
  edited if ever, by a `User` on the trusted-actor list's humans, the pull request's author
  included) are the ones it recorded by id and update time, none added, edited or deleted, and, in a
  repository that reads the trusted-actor list from standards, its `trusted_actors_blob` is the
  live list's git blob id (none recorded counts while the `.github/standards/trusted-actors/` copy
  is at the branch tip, and once it is gone when the pass started after the newest standards
  commit touching the list); a partial
  comment read refuses `verify:unreadable`. It then allows the merge only when every linked
  issue it records was written, and its body last edited if ever, by a `User` on the trusted-actor
  list's humans, the pull request's author included, or is a sub-issue intake's size split filed
  whose body counts as its parent's text, or is the upstream-drift workflow's issue as above, its
  title, first body line, author and last editor read again, and the pull request's changed files
  from its base to the head (GET compare) only modifications of `docs/upstream` pages that pin its
  upstream at the default branch's tip, read there, or is the main-red incident as above, its
  title, first body line, author and last editor read again, or is an own-agent filing as above, its
  body, author, last editor, labels, Size field, comments and events read again (otherwise `verify:untrusted-spec`; a
  failed read refuses `verify:unreadable`). That sub-issue counts
  when the lanes App wrote it, a listed human filed its native parent in this repository, its body
  opens with the split header for that parent, every line after the header is one of the parent's
  trusted task-list lines (a line of the parent's listed-human body or comments that starts with
  admission's `task-list`, "- [ ] " with its trailing space, from

- `.github/actions/resolve-config/admission-rules.json` at the default branch, as resolve-pr reads it from main's checkout, whatever the pull request's base; a missing or empty `task-list` counts nothing), and either nobody edited it or a
  listed human last edited it. A header whose third line is

- `<!-- size-split refinement=<id> updated_at=<time> -->` also allows that elaboration comment's
  task-list lines, never its prose, heading or marker lines, and counts only while that comment is
  still the lanes App's newest elaboration on the parent, never edited, with `updated_at` equal to
  its `created_at` or to the recorded time, on a parent body a listed human wrote, and last edited
  if ever; a deleted, edited or superseded elaboration leaves it untrusted, whoever edited the
  sub-issue since. On the edited path a line may also be a trusted line with its box
  ticked: the one `[ ]` of `task-list` written `[x]` or `[X]`, indent and text unchanged, and a

- `task-list` without exactly one `[ ]` takes exact lines only. GitHub names only the last editor,
  so a listed human's edit vouches for ticked boxes, never for other text. To amend such a
  sub-issue, a listed human comments on it; any other line added to its body
  leaves it untrusted, whoever adds it ([#10734](https://github.com/melodic-software/claude-code-plugins/issues/10734),
  [#10936](https://github.com/melodic-software/claude-code-plugins/issues/10936)). A parent with more than
  100 comments leaves it untrusted, and a failed read of the sub-issue, its parent or the rules
  refuses `verify:unreadable`. Otherwise a Bot or App, the lanes App among them, never counts. The
  model's spec text holds what such
  accounts wrote and, on an issue whose body such an account wrote, intake triage's newest
  elaboration comment (opening `<!-- intake-triage refinement -->`, by the lanes App's id from
