---
bump: minor
---

### Changed

- `/planning:draft-goal-condition`'s OR exit now also covers a step another session must settle (a review, a slot grant, a lease) and an item the user settles in their own typed words. A wait on a session names the request already sent to it. A settlement quotes the user's typed message exactly with its time; a side-agent note, a relayed or cross-session message, a decision row or a task notification never settles an item. A settlement credits completion items only: it lifts a constraint only when the user's words name it, and never a safety rule such as no merge or no force-push. Step 2 also warns against an element that counts sends or one about the last message's content. Two new evals cover a session wait and a constraint the user lifts by name.
