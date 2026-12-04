#!/usr/bin/env bash
set -euo pipefail

mkdir -p .work/retry-counter deploy docs src
cat >docs/architecture.md <<'MD'
# Job worker

The job worker pulls jobs from the queue and runs each one, retrying a failed job up to three times.

It runs as a single instance, so its in-memory state is the only copy.
MD
cat >deploy/worker.yaml <<'YAML'
apiVersion: apps/v1
kind: Deployment
metadata:
  name: job-worker
spec:
  replicas: 3
  template:
    spec:
      containers:
        - name: worker
          image: registry.example.com/job-worker:2.4.1
YAML
cat >src/retry.ts <<'TS'
export const MAX_RETRIES = 3;

const attempts = new Map<string, number>();

export function recordAttempt(jobId: string): number {
  const next = (attempts.get(jobId) ?? 0) + 1;
  attempts.set(jobId, next);
  return next;
}
TS
cat >.work/retry-counter/interview-checklist.md <<'MD'
# /planning:interview Checklist

## Steps

- [x] Step 1: Survey before you ask
- [x] Step 1.5: Auto-detect: routed to the Q&A loop
- [ ] Step 2: Drive the rounds loop
- [ ] Step 3: Recognize the stop condition
- [ ] Step 4: Persist the Brief
- [ ] Step 5: Hand off

## Problems

- P1 | a job retried after a worker restart starts its retry count from zero, so a broken job can retry forever | agreed

## Starting point

- The job worker runs as a single instance (docs/architecture.md:5).
- The retry count is kept in an in-memory map (src/retry.ts:3).

## Constraint ledger

- C1 | confirmed | the jobs table in the existing Postgres database may gain columns | user, round 0

## Open-question register

MD
