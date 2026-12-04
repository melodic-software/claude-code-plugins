---
bump: minor
---

### Changed

- `/planning:interview` is split again into a hub and spokes that load at fixed steps, so a session reads only the rules its step needs.
- A "wrap up" opens no new round: the interview sends the full confirmation, and anything the assumption sweep finds is listed under "Needs your eye".
- When a request names a solution and no problem, round 1's first question again says whether the answer leads to rethinking the approach or accepting it.
- The interview defenses test checks that every lane entry's read paths exist.
