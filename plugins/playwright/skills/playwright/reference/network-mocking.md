# Network mocking

Intercept, mock, modify, or block network requests from the CLI or via `run-code`.

## CLI `route` commands

```bash
# Return 404 for all JPGs
playwright-cli route "**/*.jpg" --status=404

# Return a fixed JSON body
playwright-cli route "**/api/users" --body='[{"id":1,"name":"Alice"}]' --content-type=application/json

# Add/modify headers
playwright-cli route "**/api/data" --body='{"ok":true}' --header="X-Custom: value"

# Serve body from file (content-type inferred from extension)
playwright-cli route "**/api/users" --body-file=users.json

# Strip headers (e.g., anonymize requests)
playwright-cli route "**/*" --remove-header=cookie,authorization

# Abort requests (optional error code: failed, timedout, connectionrefused, internetdisconnected, ...)
playwright-cli route "**/analytics/**" --abort
playwright-cli route "**/api/slow" --abort=timedout

# Restrict to one resource type (document, stylesheet, image, script, xhr, fetch, ...)
playwright-cli route "**/api/**" --resource-type=fetch --status=500

# Add CORS Access-Control-Allow-Origin header, or proxy to an upstream URL
playwright-cli route "https://api.example.com/**" --allow-origin="*"
playwright-cli route "https://cdn.example.com/app.js" --upstream=http://localhost:3000/app.js

# Inspect/manage routes (route-list reports hit counts and last errors)
playwright-cli route-list
playwright-cli unroute "**/*.jpg"    # remove one
playwright-cli unroute               # remove all
```

`--abort`, `--body`, `--body-file`, and `--upstream` are mutually exclusive.

## URL patterns

Playwright uses minimatch-style globs:

| Pattern | Matches |
|---|---|
| `**/api/users` | Path segment match |
| `**/api/*/details` | Single-segment wildcard |
| `**/*.{png,jpg,jpeg}` | Extension set |
| `**/search?q=*` | Query-string wildcard |

## Mocking via `run-code`

For a conditional response, request inspection, a delay, or a changed upstream response, call
[`page.route`](https://playwright.dev/docs/api/class-page#page-route) from `run-code`:

```bash
playwright-cli run-code "async page => {
  await page.route('**/api/user', async route => {
    const response = await route.fetch();
    const json = await response.json();
    json.isPremium = true;
    await route.fulfill({ response, json });
  });
}"
```

**When not to mock:** full end-to-end flows against a running real backend, where mocking network calls defeats the purpose.
