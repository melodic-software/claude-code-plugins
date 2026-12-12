# Local loop posting lanes

Supplement to [`posting-lanes.md`](posting-lanes.md) covering local loop lanes and shared telemetry/escalation writes.

| Lane | External writes | Mark |
| --- | --- | --- |
| `work-loop` | claims, PRs, comments | claim: tracker `claim` verb (assignee + lease comment; foreign earlier lease backs off per tracker `CONTRACT.md` "Lease protocol") |
| `attend-queue` | comments, labels | claim: marker partition ([invariants-telemetry-collision.md](invariants-telemetry-collision.md)) and lane-instance suffix ([invariants-telemetry-comment.md](invariants-telemetry-comment.md)) |
| `babysit-loop` | PR comments, labels | claim: PR worker lease ([topology-autonomy-ladder-exceptions.md](topology-autonomy-ladder-exceptions.md)) |
| Telemetry comment (every loop lane) | one comment per instance, edited in place | claim: `<lane-marker>@<lane_instance>` writer tag ([invariants-telemetry-comment.md](invariants-telemetry-comment.md)) |
| Escalation record and marker ([escalation-record-write-contract.md](escalation-record-write-contract.md)) | record file, marker comment | non-atomic across runs by design: stop between writes re-escalates next cycle (discardable duplicate) |
