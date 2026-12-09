# setup-runner-isolation

Prepare a GitHub-hosted runner before a job runs PR head code or a skill: install what Claude Code's
subprocess isolation needs while `sudo` still works, then take `sudo` and docker away for the rest
of the job. Run it from the base checkout (`./.base/.github/actions/setup-runner-isolation`) before
any head checkout.

## Inputs

[`action.yml`](action.yml) declares each input with its default and description.

## What it does

1. With `install-subprocess-isolation: true` (a skill job), runs
   [`install-subprocess-isolation.sh`](install-subprocess-isolation.sh): installs bubblewrap and
   socat with `apt-get` from the image's own package lists, else after `apt-get update` (three
   tries), all within 540 seconds and under the image's own mirror failover settings. Where
   `/proc/sys/kernel/apparmor_restrict_unprivileged_userns` exists it sets it to `0`. It uses no
   Actions cache, since the cache unpacks archives with absolute paths while `sudo` still works.
   It fails red when `bwrap` or `socat` is not on `PATH` afterwards: the skill step sets
   `CLAUDE_CODE_SUBPROCESS_ENV_SCRUB`, which needs both.
2. Removes `sudo` and docker access for the rest of the job: `/var/run/docker.sock` becomes
   root-only and the runner user's `/etc/sudoers.d/runner` entry is deleted. It fails red when
   `sudo -n true` still succeeds or the socket is still open to the runner user.
