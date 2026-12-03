# Verifier verdict: comment markers

- `merge.agent-identity` on the trusted-actor list) while unedited and posted before the pull
  request opened. That comment stays out of the recorded spec comments, so the gate does not see
  it edited, hidden or replaced after a pass: an edit only takes it out of spec, and a person's
  correction made after a pass waits for the next head;

- no counted verdict refuses `verify:too-old` on a pull request created more than 80 days ago,
  since its verdicts may be gone (artifacts last at most 90 days in this repository, the retention
  maximum and its setting): the lost-run reconciler re-runs the head's passed `pr-require-checks`
  run, recorded, inside GitHub's 30-day re-run window, so pr-verify judges the head, and a fresh
  pass there clears it (owner decision 2026-11-01, #11023). A `fail` past that retention no longer
  counts toward the cap;
