# The local babysit lane: identity and risk

The babysit wrapper does not enforce these reads yet; until it does, the live config does not set
`local-babysit`.

The babysit wrapper (`babysit_merge.py` in the source-control plugin) may merge without a human
only when every read below allows it. Each read happens at one captured base SHA, and any read
that fails counts as a refusal. The `merge:` block and `babysit_loop_merge` are also read at the
default branch head, and each setting takes the stricter of the two values: the lower rung, any
true switch, the union of path lists (each side's `check-inputs` read in a diff of its own), the
smaller cap, the stricter Dependabot mode. Two settings are exceptions: `risk-escalation-minutes`
keeps the base's value, and `max-in-flight` is read at the default branch head alone, so a raised
cap applies at once. So a tightening on the default branch reaches pull requests opened before it,
a loosening waits until a pull request's base includes it, and a pull request still cannot drop its
base's declaration. A different authority, or an identity set on one side only, stops the lane
and its queued entries leave; two different identities, or an unreadable head config, refuse.
The pr-merge gate reads a Dependabot pull request's `.github/dependabot.yml` and Dependabot policy
at the default branch head too (read once per run-cache window, and again before an enqueue), by
the rules that only tighten in
[Dependabot pull requests](dependabot-tiers.md) and
[Review-only dependencies](merge-risk-review-only-dependencies.md).

- **Authority and identity.** `merge.authority` reads `local-babysit` and `merge.agent-identity`
  names the login the lane acts as. The schema rejects `local-babysit` without an identity. The
  identity must be the `[bot]` login of a GitHub App dedicated to this lane, and the schema rejects
  any other login: a machine user is a GitHub user and would pass every human test, and the shared
  `github-actions[bot]` and `dependabot[bot]` are refused in any letter case. With no `merge:` block,
  or no `authority`, the wrapper merges nothing.

- **Same repository.** The pull request's head is in this repository, never a fork.

- **Risk score.** A diff the risk scorer rates LOW merges, and so does a MEDIUM one whose every
  reason is a size or reported-finding reason (`lines-over`, `files-over`, `no-patch:*`,
  `findings:claude-review`, `findings:claude-security-review`, `cost-finding`). Every other MEDIUM reason
  (unbound or missing review evidence, an unread file listing) and every HIGH one refuse.
  `no-patch:` is an image, font or PDF, or a file whose blob ids show no unread content: a rename,
  mode change or modification that keeps its blob and does not gain execute, or an empty file added
  or removed. It is also a text file whose change the review lanes read from the git diff: the
  files API sends no patch for an over-size text diff, but both review lanes read
  `git diff --text <base>...<head>`, so when a local clone holding both commits counts the file's
  changed lines as text in that diff, the file counts as reviewed.
  Any other file the files API sends no patch for (a script with a NUL byte that git calls binary,
  a file whose git diff no clone could read, an unread blob id) no review read, so it holds for a
  person as `unreviewed-patch:<path>`.

- **Review flags.** A review flag holds only for a real new charge (`cost-review-required`), a
  trusted-actor widening (`trust-gate:trusted-actors`) or a CRITICAL security finding
  (`security-finding`), owner decisions Q25, Q33 and Q693. Every other open finding, from
  claude-review or a lower security one, is listed in the reasons and does not hold.

- **Review evidence.** For each review lane, the newest run of the lane's caller workflow on the
  pinned head SHA concluded success and carries the lane's completion record for that SHA.

- **Effective rung.** The lowest of `merge.rung`, the `babysit_loop_merge` key (the value in
  `docs/conventions/source-control.yaml`, `off` when it sets none or the wrapper cannot read or
  trust the file), the cap variable, and `off` while any demotion issue holds.

- **Cap variable.** `CLAUDE_LANES_MERGE_RUNG_CAP` (`off`, `merge` or `merge-reviewed`, or the
  aliases `C2` and `C3`) is a repository variable
  only a human sets, and it can only lower the rung. The wrapper never writes it, and the identity
  can read variables but not write them. A 404 after the variables listing proved readable means no
  cap; any other failure means `off`.

- **Kill switches.** The org variable `CLAUDE_LANES_DISABLED` and the repository variable
  `CLAUDE_LANES_REPO_DISABLED` must each read exactly `false`. A read error, or a repository-level
  variable named `CLAUDE_LANES_DISABLED` that shadows the org one, refuses.

- **Demotion issue.** A failed post-merge check files an issue whose body starts with
