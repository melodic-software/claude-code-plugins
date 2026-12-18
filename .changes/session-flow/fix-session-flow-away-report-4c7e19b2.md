---
bump: patch
---

### Fixed

- `/session-flow:step-away` reports what Workflow agents did during the absence: their external actions and auto mode denials are listed with the main session's and its subagents', in time order.
- The away Stop hook counts a change to the task file as progress, so a run that ticks one item without editing the report is held to the items still open.
- The away report's "External actions" list recognizes more write commands (bundled `curl` flags, flags before a `gh` verb, `gh workflow run`, commands continued over several lines, package publishing, container image pushes, `ssh`, `scp`, `sftp` and `rsync` to a host) and says it comes from known command patterns.
- The away report redacts the `-p` value of `sshpass`, `docker login`, `podman login`, `helm registry login`, `az login`, `oc login` and `cf login`, the `-b` and `--body` values of `gh secret set`, a secret or token value given to `aws configure set`, the `-u`, `-U`, `-E`, `--user`, `--cert`, `--pass`, `--tlspassword` and `--oauth2-bearer` values of `curl`, and the value of any flag named or ending in `password`, `passwd`, `passphrase`, `token`, `otp`, `secret`, `key` or `credential(s)` (such as `--api-key` or `--client-secret`), `--proxy-user`, `--proxy-cert`, `--proxy-pass` or `--proxy-tlspassword`. A value that starts with an escaped quote is hidden up to its closing escaped quote, or to the end of the line when there is none.
- The away report reads each transcript from where it ended when the absence started, and the helpers' transcripts oldest first. Reading and checking the commands stop after 20 seconds, and the "External actions" and refused lists then say they are incomplete and name each agent not read to the end. One command is read in its first and last 4,096 characters; an action found only at the end is listed with that end, leaving out a word the limit cut, and a longer command is listed as one whose middle was not read. Text past the first 4,096 characters is withheld from the report. The Stop hook no longer counts a change to the lists it writes itself as the run's progress.
- `away.py check` fails "Needs you" when the section holds text but no top-level bullet, such as a numbered list or a plain paragraph, and the Stop note says how to write the section.
