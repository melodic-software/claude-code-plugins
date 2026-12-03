# Dependabot pull requests: provenance and caps

- **Commits.** Every commit is a GitHub-verified Dependabot commit; any other commit, a
  `github-actions[bot]` one included, is `commit-not-dependabot:<sha>`. On a reviewed pull request the lanes App's
  verified `[dependabot skip]` fix commits count too, each only after it passes the fix rule. The commits listing must hold the pull
  request's whole commit count, else the reason is `commits-listed:<listed>-of:<total>` (the
  listing stops at 250). A lanes App commit must pass the fix rule against its one parent, read
  from the commit's files, tree modes and both sides' text, else the reason is
  `dependabot-fix-content:<why>`. A commit's author is text whoever creates it
  chooses, so two more checks bind the pull request to Dependabot:
  - **Pushes.** The repository activity API for the head branch, read back to Dependabot's newest
    branch creation or force push, shows every push by `dependabot[bot]`, or, after a review, by
    the lanes App pushing a commit of the pull request, and the newest push is the head. Each commit a push brought (its `after` and the
    ancestors its `before` lacks) is its pusher's own: a commit with Dependabot's author arrives
    in a `dependabot[bot]` push and a lanes App commit in a lanes App push, else the reason is `pushed-by:<login>`. A commit no
    push in reach brought is `push-history-incomplete`. The pr-unblock verdict job runs the same
    check before it posts a merge marker.
  - **Content.** Every changed path, either side of a rename, is a manifest or lock file of an
    ecosystem and directory `.github/dependabot.yml` lists at both the base and the default branch
    head, matched literally (a pair only one side lists covers nothing, so neither side widens the
    other) (npm `package.json`,
    `package-lock.json` and the like; pip `requirements*.txt`/`.in`, `pyproject.toml`, `uv.lock`
    and the like), or a workflow or action file of a `github-actions` entry whose diff changes only
    `uses:` lines (`/` covers `.github/workflows/` and the action files under `.github/actions/`).
    A directory holding `*` or `?` is a glob, read the same way in both lanes: `*` and `?` stay
    inside one path segment, `**/` is zero or more whole segments (so `**/*` covers the root and
    every layer below), any other `**` crosses segments, and everything else is literal. A path the version-bump or lanes App fix
    commit touched counts as checked; a fix commit may touch only npm or pip manifest and lock files
    outside `.github/` in a listed directory (the pr-unblock lane enforces this at the base before
    the fix lands; the gate checks it against the pairs both sides list, and a fix outside them
    refuses), and one whose file
    list cannot be read whole refuses. Anything else (a rebuilt bundle, a manifest outside a listed
    directory) makes the pull request tier `review` with the reason `dependabot-content:<path>`,
    so the AI review judges it; it is never left for a person. A failed push check, by contrast,
    always refuses, verdict or not.

- **Gate.** Either tier merges only once `ci-status` succeeded on its head, through the same gate
  as the lane's own: mergeable, no `do-not-merge` label, the rung (`merge` (`C2`) or above) and its cap, the kill switches, the post-merge check and
  the merges in flight. No closing issue, denied-path rule or diff risk score applies: `ci-status`
  (and, for tier `review`, the review verdict) is the gate, and a workflow pin bump touches
  `.github/**` by definition.

- **Switch.** `merge.dependabot.mode` decides it, not `merge.report-only`: `enforce` merges,
  `report` reports and writes nothing, and `off` (the default) refuses every Dependabot pull
  request and leaves them unlisted.
