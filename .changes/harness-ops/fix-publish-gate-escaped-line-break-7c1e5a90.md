---
bump: patch
---

### Security

- The publish gate now also catches a GitHub token that directly follows an escaped line break or tab (`\n`, `\r`, `\t`), as in JSON logs.
