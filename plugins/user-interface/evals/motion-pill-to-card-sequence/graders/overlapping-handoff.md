---
type: llm
arm: both
---
PASS only if the old content fades out early in the 300ms resize (done by about half of it) and the new content starts before the old is fully gone, or at most as it goes, and fades in while the container is still growing. Also PASS if a duplicate of the old content lies on top and fades out on its own path while the new content is already there. FAIL if both views fade over the whole resize, if the new content starts only when the resize has ended, or if the reply contains no CSS.
