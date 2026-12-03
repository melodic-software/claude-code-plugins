# The local babysit lane: main run review

- `.github/scripts/apply-patch/apply-patch.mjs`, which holds fix-ci escalations) with every module
    they import (`request-budget.mjs`, `dependency-classify.mjs`, and `predicates.mjs` and

- `protected-paths.mjs` in `apply-patch/`, and `.github/scripts/lib/run-main.mjs`),
    and the rest of the Python that decides the holds (`babysit_verify_evidence.py`, which

- `enable-auto-merge.mjs` runs, and the `babysit-prs/scripts/` modules it and `diff_risk.py`
    import). It scores HIGH as `review-path:<glob>` until the `claude-security-review` evidence
    binds to the head with no open finding, then merges with no person; ci-status leaves it to
    the gate. A lane source is a
    path the head's checkout feeds or forges its own review from (`LANE_SOURCE_PREFIXES` and

- `readonly_workflow` in `babysit_review_evidence.py` state the rule). A pull request that
    changes one binds its reviews only from main (see "Main-run review" below). A changed workflow file is
    not one when its head copy cannot post as `github-actions[bot]` with a write token nor reach a
    secret: a top-level `.yml` other than the two review callers and the floor workflows
    (`diff_risk.Floor.all`), present at the head, with every job's `permissions:` read-only and
    set explicitly, no `pull_request_target`, `workflow_run` or `workflow_call` trigger, no

- `secrets` reference but `secrets.GITHUB_TOKEN`, and `name:` equal to its file stem or that stem in Title Case. A deleted
    workflow stays a lane source, and so does every floor workflow whatever its content. The `merge` and

- `enable-auto-merge` jobs install the hash-pinned PyYAML from `.github/requirements-ci.txt` for
    that read; without it no workflow change clears. A comment by a lane author
    (`github-actions[bot]` or the Claude App) binds only while its last editor is its own author:
    anyone with write access can edit a comment, so one edited by another identity unbinds the
    review as `comment-edited`. The edit is read before the body, so an edit that removes the
    lane footer or the marker line still unbinds.
