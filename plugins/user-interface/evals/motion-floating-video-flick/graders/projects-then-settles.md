---
type: llm
arm: both
---
PASS only if the code computes a projected resting point from the release position and the release velocity, picks the corner nearest to that point, and passes the release velocity to the spring that settles there. A projection done by the library (`power` and `timeConstant` with `modifyTarget`, which carries the velocity itself) counts. FAIL if it picks the corner nearest the release point, decides from the direction of the velocity alone, drops the velocity from the spring, or gives no code.
