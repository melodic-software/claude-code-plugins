# Snapshots and element refs

The token-efficiency win of the CLI over MCP: snapshots go to disk as YAML, not into context. Read the YAML file directly to locate refs. Never dump into context blindly.

## How refs work

Every command that touches the page returns a snapshot of the whole page, with a revision name:

```bash
$ playwright-cli open https://example.com
### Page
- Page URL: https://example.com/
- Page Title: Example Domain
### Snapshot r1
- [Snapshot](.playwright-cli/page-2026-04-24T15-39-48-407Z.yml)
```

A small change is printed in the reply as `### Snapshot changes since r1`, a diff with the new refs, so
the file need not be read. `- None` means the page did not change. A new revision with no changes
section is a large change: read its file.

YAML is an accessibility tree with role-based entries and refs (`e2`, `e37`, `e48`):

```yaml
- generic [ref=e2]:
  - navigation [ref=e3]:
    - link "About" [ref=e4] [cursor=pointer]:
      - /url: https://about.google/
  - search [ref=e26]:
    - combobox "Search" [active] [ref=e37]
    - button "Google Search" [ref=e48] [cursor=pointer]
```

Pass ref to any interaction command: `playwright-cli click e48`, `playwright-cli fill e37 "query"`.

## Snapshot invariants

- **Refs hold for the latest snapshot only.** Take them from the last reply. Run `snapshot` yourself when the page changed on its own, when a ref is refused, or with `--filename=<artifacts>/...` to keep a capture as evidence
- **Refs track accessibility roles.** Survives CSS changes, breaks only on semantic HTML changes (which usually indicates a real UI regression)
- **File paths are CWD-relative.** If you `cd` between commands, snapshot dir changes. Prefer running from a stable CWD (worktree root, typically)

## Reading snapshots efficiently

Read the YAML directly with `Read` or `grep`:

```bash
# Find the login button ref
grep -n "Login\|Sign in" <artifacts>/login.yml | tail -3

# Dump just the accessible name of every button
grep -E '^\s*- button "' <artifacts>/login.yml
```

For deep pages, limit snapshot depth:

```bash
playwright-cli snapshot --depth=4            # top-level structure only
playwright-cli snapshot e34                  # partial — subtree under e34
```

For a geometry question (does the modal cover the button, is the footer below the fold), add each element's bounding box to the snapshot instead of guessing from the tree:

```bash
playwright-cli snapshot --boxes              # each element gains [box=x,y,width,height]
```

Boxes answer where elements are; a screenshot still answers how they look.

## Targeting without refs

CSS selectors and Playwright locators also work when no snapshot is available:

```bash
playwright-cli click "#main > button.submit"
playwright-cli click "getByRole('button', { name: 'Submit' })"
playwright-cli click "getByTestId('submit-button')"
```

**Prefer refs from snapshots.** They're role-based (accessibility-stable) and survive cosmetic CSS changes. CSS selectors are brittle; test-id locators are a middle ground when page has `data-testid` attributes.

## Inspecting attributes not shown in snapshot

`id`, `class`, `data-*`, and computed styles are not in the YAML. Use `eval` with a ref:

```bash
playwright-cli eval "el => el.id" e7
playwright-cli eval "el => el.className" e7
playwright-cli eval "el => el.getAttribute('data-testid')" e7
playwright-cli eval "el => el.getAttribute('aria-label')" e7
playwright-cli eval "el => getComputedStyle(el).display" e7
playwright-cli eval "el => el.getBoundingClientRect()" e7
```

## Common pitfall: stale refs

A click that changes the page also changes what `e5` means. Read the ref for the next step from the
reply the click returned, never from an earlier snapshot.
