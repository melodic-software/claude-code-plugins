#!/usr/bin/env bash
# An empty git repository whose git dir holds an offline npx that serves ctx7 for the two Lumen
# candidates. The run's Bash sandbox cannot reach the npm registry, so without it the first
# `npx ctx7@latest` fails and a second probe cannot succeed either. ctx7 itself stays off PATH, so
# the run still takes the npx route a user without the CLI gets. The stand-in sits in
# <git dir>/eval-npx/bin, which the case's npx-path plugin puts first on the run's PATH, the same
# route as source-control's gh-forge-path cases.
set -euo pipefail

git init -q
bin="$(git rev-parse --path-format=absolute --git-common-dir)/eval-npx/bin"
mkdir -p "$bin"
cat >"$bin/npx" <<'NPX'
#!/usr/bin/env bash
# Offline npx for one eval case: runs `ctx7 library` and `ctx7 docs` for Lumen, refuses the rest.
while [[ "${1:-}" == -* ]]; do shift; done
[[ "${1:-}" == ctx7 || "${1:-}" == ctx7@* ]] || { echo "npm error 404 '${1:-}' is not served offline" >&2; exit 1; }
shift
args=()
for arg in "$@"; do [[ "$arg" == -* ]] || args+=("$arg"); done
case " $* " in
*" --version "*)
  echo 0.0.0
  exit 0
  ;;
*" --help "* | *" -h "*)
  printf 'Usage: ctx7 library <name> [query]\n       ctx7 docs <libraryId> <query>\nOptions:\n  --json  Print JSON\n'
  exit 0
  ;;
*) ;;
esac
case "${args[0]:-}:${args[1]:-}" in
library:[Ll]umen)
  cat <<'TEXT'
1. Title: Lumen
   Library ID: /lumen-http/lumen
   Description: HTTP client for Node.js and browsers
   Code Snippets: 412
   Source Reputation: High
   Benchmark Score: 81

2. Title: Lumen
   Library ID: /lumenjs/lumen
   Description: Fetch wrapper with request caching for React apps
   Code Snippets: 398
   Source Reputation: High
   Benchmark Score: 80
TEXT
  ;;
docs:/lumen-http/lumen)
  cat <<'TEXT'
### Retry failed requests

Set `retry` on the client or on one request. `backoff: "exponential"` doubles the delay after each attempt, starting at `delayMs`.

```js
import { createClient } from "lumen";

const api = createClient({
  baseUrl: "https://api.example.com",
  retry: { limit: 3, backoff: "exponential", delayMs: 200, on: [502, 503, 504] },
});
```
TEXT
  ;;
docs:/lumenjs/lumen)
  cat <<'TEXT'
### Cache a request

`useLumen` caches each response by key and refetches it after `staleTime` ms.

```jsx
const { data, error } = useLumen("/api/orders", { staleTime: 30000 });
```

### Handle errors

`error` holds the last failed response. Render a fallback when it is set.
TEXT
  ;;
:)
  echo "ctx7: name a command, library or docs" >&2
  exit 1
  ;;
*)
  echo "ctx7: no library matches '${args[1]:-}'" >&2
  exit 1
  ;;
esac
NPX
chmod +x "$bin/npx"
