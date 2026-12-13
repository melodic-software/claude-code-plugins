---
bump: minor
---

### Added

- `/session-flow:audit-sessions observer --since <day> --until <day>` labels one window of observer findings. It extracts the events, samples them, builds packets, has labelers A and B label each event blind to each other, has C settle their disagreements blind, and reports label agreement and weighted shares. The run folder is under the plugin data folder, at `audit-sessions/observer/<since>_<until>/`.
- `skills/audit-sessions/scripts/observer_extract.py` has four commands:
  - `events` writes one event per `shown` row and gate `observed` row. Each event gets the delivery stratum its transcript shows: now append, now submit, next append, queue delivery, digest item, band only or gate observed. A finding appended while idle and held until the next prompt counts once.
  - `packets` writes a full packet and a cut packet per sampled event. The cut packet ends at the finding's time and holds no urgency, route or delivered text, so `ideal_delivery` is judged without seeing the route.
  - `combine` merges one labeler's files into one set of labels.
  - `adjudicate` lists A's and B's disagreements for C, then writes the final labels.
- `reference/observer.md` has a new "Measuring the observer" section. It covers the agreement bars, the gate-refusal, route-ceiling and queue-age triggers, and how often to run.
