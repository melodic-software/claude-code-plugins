# Let a consumer brand rendered pages through one shared token layer

Consumers want generated pages to carry their own look, but the shared page policy blocked embedded
images and fonts, and pages held separate color sets. A consumer may now configure palette, type
stacks, and logo read at build time. The shared builder admits images and fonts only as `data:`
URLs, validated strictly in the logo slot and `@font-face`. One token file, `lib/html-tokens.css`,
holds shipped defaults so one setting reaches every conforming page.

## Considered options

- **SVG logos and installed fonts only:** excludes raster logos and custom font files in most brand kits.
- **URL-loaded logo and fonts:** adds network calls, breaks offline use, and permits tracking.
- **Palette only:** misses the primary visual marks of a brand.
- **Custom layout:** could drop or break theme toggle, comment box, focus, or contrast rules.

## Consequences

- Admitting another media type, position, or URL scheme widens a security control.
- `branding` is a public setting name; renaming it breaks consumer configuration.
- [rendered-views.md](../../lib/references/rendered-views.md#the-rendered-views-settings) owns keys,
  precedence, validation, contrast floors, and unbranded page exemptions.

## Confirmation

Verified by [`html-tokens.test.sh`](../../lib/html-tokens.test.sh) and
[`view-settings-branding.test.mjs`](../../lib/view-settings-branding.test.mjs).
