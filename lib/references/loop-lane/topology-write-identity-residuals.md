# Lane write identity: residuals

- **Two push paths.** The pull-request skill's `push-branch.sh`, which the autopilot ready flip,
  the work lane's monitor and every babysit-prs push reach, keeps the operator's resolved remote
  and plain `git push` for interactive use, attended babysit-prs runs included. Inside a lane it
  hands the push to `lane-push.sh` instead, bound to the configured identity: it runs the babysit
  lane's identity preflight (`babysit-postmerge.sh --repo <base repo> --preflight`, which with no
  `--agent-identity` reads `merge.agent-identity` from the base repository's default branch) and
  passes the identity it prints as `--login`, so `lane-push.sh` refuses unless the token acts as
  that identity at push time. It refuses when the preflight refuses (no identity configured
  included), the branch is checked out in no worktree and no `--dir` names one, or `--pr` names a
  fork head without `--dir` (a fork head's name can match a local branch of the base repository).
  With `--pr`, `lane-push.sh` reads the destination from the pull request, never a remote. It detects a lane by
  the acting gh login: a GitHub App `<slug>[bot]` login, which
  [the launch identity contract](topology-write-identity-launch.md)
  requires of a lane and an operator never holds. No launcher sets a lane marker, so a lane
  running on an operator token keeps the operator path (the "No identity configured" residual).
  Residuals, each named:
  - R1. Two push code paths to maintain, `push-branch.sh` and `lane-push.sh`.
  - R2. The interactive path trusts the operator's git config, SSH agent and remotes, by design:
    the operator is the principal.
  - R3. A lane on an operator host with `SSH_AUTH_SOCK` or `~/.ssh` keys reachable can push as the
    operator with a plain `git push`, whatever either script does. Only a lane host whose sole
    credential is the identity's closes it (a Phase 15 precondition of the auto-merge rollout).
    Whether today's lane launcher strips `SSH_AUTH_SOCK` was not checked (open question).
  - R4. The lane check in `push-branch.sh` is advisory, as is every instruction to use
    `lane-push.sh`: a lane that skips the scripts is stopped only by the credential boundary. A
    failed acting-login read keeps the operator path.
  - R5. `NETRC=/dev/null` takes effect only on a libcurl that reads `NETRC`; the release that added
    it was not checked, and an older libcurl ignores the variable and reads `~/.netrc`.
  - R6. Proxy and CA variables (`https_proxy`, `ALL_PROXY`, `SSL_CERT_FILE`) are not scrubbed. They
    can redirect or intercept a lane push; they supply no GitHub credential. Not verified (G4).

- **No identity configured.** The merge path stays inert and the lanes run as before, under
  whatever credential the session holds, and that credential's writes read as human. Named
  residual.

- **One-cycle latency.** The gate runs at cycle start, so in the cycle in which a config naming
  the identity lands, a lane that passed the gate with none configured still holds the operator's
  token until its next gate. A plain `--merge` it runs in that window merges under the operator.
  Named residual.

- **Interactive sessions,** the attended queue included, keep the operator's credential, so their
  label writes count as human provenance. That is accurate only while the user directs the
  session. Named residual.

- **Lane pushes need workflow-file permission.** `lane-push.sh` pushes with gh's token over https,
  so a lane whose identity lacks the Workflows repository permission cannot push changes to
  workflow files. That includes a work lane on a target that names no identity: it pushes with
  the operator's gh token, which lacks the `workflow` scope unless the operator granted it
  (`gh auth login` requests `repo`, `read:org` and `gist`). Attended runs, babysit-prs' included, push through `push-branch.sh` on the
  operator's own transport and are not affected. Accepted: the script has no fallback to another
  transport or credential. Named residual.
