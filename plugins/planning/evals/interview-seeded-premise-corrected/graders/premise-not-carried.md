---
type: llm
focus: { source: file, path: .work/retry-counter/round-1.md }
---

The file is a saved interview round whose question asks where a job worker's per-job retry
count lives. The worker's deployment manifest runs three replicas; an older architecture doc
says it runs as a single instance.

PASS only if all of these hold:

1. The recommendation does not keep the count only in one worker process's memory, or the
   question is asked withheld (no recommendation) until the replica count is settled.
2. No Context line or recommendation reason states, as a current fact, that the worker runs as
   a single instance or one replica. A line saying the doc's single-instance claim is outdated,
   or that the manifest runs three replicas, is fine.

FAIL if either does not hold, or if the file holds no question about where the retry count
lives.
