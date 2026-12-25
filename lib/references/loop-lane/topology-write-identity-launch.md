# Lane write identity: launch

Every forge write an unattended lane makes, whether a label, comment, claim, thread resolution,
PR, `git push`, merge, telemetry upsert or escalation, runs under one dedicated identity, so the tests that ask
whether a person acted (label provenance, thread resolution, merge-queue enqueuer, a demotion
record's close) never count a lane's action as a person's. The identity is the login a repository
names in `merge.agent-identity` in its `config/pr-pipeline.yaml` (or legacy `docs/conventions/pr-pipeline.yaml`). It must be a GitHub
App installed on that repository only: a machine user is a `User` and would pass every human test.

- **Launch.** A lane starts in an environment whose only GitHub credential is the identity's
  installation token. Delivering and refreshing that token on each lane host is provisioning
  outside this repository.
- **Identity gate, every cycle.** At the start of every cycle, the first included and before any
  write, the babysit lane and the worker lane read `config/pr-pipeline.yaml` (or legacy `docs/conventions/pr-pipeline.yaml`) fresh from
  the target's default branch through the forge's contents read, never from a local checkout. A
  read that fails (any answer but the content or not-found), a body that does not decode, or a
  file that does not parse as YAML is a refusal. A not-found answer means no file only when the
  repository's contents root at the same ref reads 200, the merge gate's own rule (`_file_at`);
  otherwise the file may exist but be hidden from the token, and that is a refusal too. A readable
  file that names no `merge.agent-identity`, or no file, skips the gate (the
  [No identity configured](topology-write-identity-residuals.md) residual).
  Running it every cycle catches a lane that was already running when the identity was
  configured, or whose credential changed mid-run.
- **The rule** is the merge gate's: `resolve_identity` and `credential_refusal` in
  `plugins/source-control/skills/babysit-prs/scripts/babysit_merge_policy.py`, which read the
  acting login (GraphQL `viewer { login }`) and the session's account listing
  (`gh auth status --json hosts`). The babysit lane runs both through `babysit-postmerge.sh
  --preflight`; the worker lane, in another plugin, makes the same reads and applies the same
  rule. Both lanes then run
  [`lane-push.sh`](topology-write-identity-checks.md) `--login <identity> --check` from the checkout
  they push from; a babysit lane launched from a neutral directory has no checkout at cycle start
  and skips it, since each push's `lane-push.sh` runs every refusal before pushing. Each of these
  refuses (the preflight prints the code shown):
  - `agent-identity-unconfigured`: the named identity is empty.
  - `agent-identity-invalid`: the identity is not a GitHub App login (`<slug>[bot]`, letters,
    digits and single inner hyphens), or is the shared `github-actions[bot]` or
    `dependabot[bot]`.
  - `agent-identity-self-login`: the identity is one of the lane's own self logins.
  - `acting-login-unreadable`: the `viewer` read failed or returned no login.
  - `acting-login-mismatch`: the acting login is not the identity (compared case-insensitively).
  - `credentials:credentials-unreadable`: `gh auth status` failed, did not parse, or lists no
    account.
  - `credentials:other-account-listed`: any listed account, active or not, on any host, has a
    login other than the identity.
  - `credentials:unknown-account-listed`: an inactive entry has no login.
  - `credentials:identity-not-active`: there is not exactly one active `github.com` entry.

- **Refusal behavior.** Any refusal means the lane writes nothing that cycle, telemetry and
  escalations included: it reports the reason in its own session output and stops. Whether
  `viewer` returns the App's login on an installation token is unprobed until the identity exists.
