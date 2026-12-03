# Lane write identity: checks

- **Refusal behavior.** Any refusal means the lane writes nothing that cycle, telemetry and escalations included: it reports the reason in its own session output and stops. Whether `viewer` returns the App's login on an installation token is unprobed until the identity exists.

- **Lanes push only through `lane-push.sh`.** A `git push` authenticates through git's own URL
  and credential helper, not through gh, and the checkout's remotes, the environment, global
  config and command-line overrides can each send it elsewhere or as someone else. So no lane
  instruction runs a bare `git push`: every lane push, babysit's and the worker lane's alike, runs
  `scripts/lane-push.sh` (canonical `lib/lane-push.sh`, carried by the source-control and
  work-items plugins), which builds the push instead of inspecting it. It builds the URL as
  `https://github.com/<owner>/<repo>.git` from its arguments, or from the pull request's head
  repository for `--pr`, and pushes `HEAD:refs/heads/<branch>`, fast-forward only. It drops
  every `GIT_*` variable plus `SSH_ASKPASS`, sets `NETRC=/dev/null` (git lets libcurl use a netrc
  entry before it asks any helper, and libcurl falls back to the passwd home's `.netrc` when HOME
  is empty, so emptying HOME would not stop it), ignores global and system config, resolves git
  and gh to absolute paths before entering `--dir`, and forces gh (by absolute path) as the only
  credential helper with https as the only transport. It reads the
  acting login with that same gh and refuses unless it is the identity. Where the target names no
  identity, the worker lane passes the session's own login; `push-branch.sh` (below) refuses
  instead. It exits 0 pushed, 1 the push ran and failed, 2
  refused with nothing pushed, printing `lane-push: refused: <code>`:
  - `usage`, `bad-dir`: arguments missing or contradictory, or `--dir` is not a directory.
  - `bad-login`, `bad-repo`, `bad-branch`, `bad-pr`: a value outside its allowlist (owner
    `[A-Za-z0-9-]`, repository `[A-Za-z0-9._-]`, branch `[A-Za-z0-9._/-]` that also passes
    `git check-ref-format`, a decimal number); a pull request's head is held to the same lists.
  - `gh-missing`, `gh-path-unsafe`, `git-missing`, `git-path-unsafe`: no gh or git on `PATH`, a
    git or gh path that is not absolute (a relative `PATH` entry), or a gh path the helper cannot
    quote.
  - `config-unreadable`: the repository-local config cannot be listed (not a checkout).
  - `local-config-url`, `local-config-include`, `local-config-credential`, `local-config-http`,
    `local-config-remote`: the local or worktree config holds a `url.*`, `include.*` or
    `includeIf.*`, `credential.*`, `http.*` key, or a `remote.*.vcs` or a `remote.<name>.*` whose
    name is not a plain remote name. These survive the global and system scrub and can redirect
    or re-credential an https push, so any of them fails closed.
  - `head-unreadable`: the pull request's head repository and branch could not be read.
  - `default-branch`, `default-branch-unreadable`: the target is its repository's default branch,
    by `--branch` or as a pull request's head, and that repository is not a fork of the base (a
    fork's own default branch pushes; names compare canonically, so an old repository name
    changes nothing), or the repository could not be read.
  - `login-unreadable`, `login-mismatch`: the `viewer` read failed or returned another login.

  `--check` runs every refusal but the push. Named residual: whoever can replace the gh or git
  binary on the lane host, edit the script, or write the checkout's `.git` directory (its config,
  hooks or alternates) already runs code as the lane; the script cannot close that.
