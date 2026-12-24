# Let a consumer brand rendered pages through one shared token layer

Consumers want generated pages to carry their own look, but the shared page policy blocked embedded
images and fonts, and most pages held their own colors. A consumer may now set palette, type stacks
and logo in configuration read when a page is built. The shared builder's policy admits images and
fonts only as `data:` URLs, and its validator accepts them only in the logo slot and `@font-face`.
One token file, `lib/html-tokens.css`, holds the shipped values, so one setting reaches every page
that takes its values from there.

## Considered options

- **SVG logos and installed fonts only.** The policy would stay closed, but most brand kits ship a
  raster logo and a font file, so branding would only half apply.
- **Logo and fonts loaded from a URL.** The page would make network requests, stop working offline,
  and could be tracked when opened.
- **Palette only.** Type and logo are the most visible marks of a brand.
- **Layout too.** A consumer layout could move or drop the theme toggle, the comment box, or the
  focus and contrast rules.

## Consequences

- Admitting another media type, position or URL scheme widens a security control.
- `branding` is a public setting name, so renaming it breaks consumers' configuration.
- The [rendered-views contract](../../lib/references/rendered-views.md#the-rendered-views-settings)
  owns the keys, precedence, validation, contrast floors, and which pages stay unbranded.
