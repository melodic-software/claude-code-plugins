# visualize: rich page and local file

**Page chrome and branding.** When authoring a rich page, take palette and type stacks from
`<plugin-root>/reference/html-tokens.css` and toggle, comment box, radii and accessibility
floor (link/focus contrast tokens, color-scheme, reduced motion) from
`<plugin-root>/reference/html-chrome.html` instead of inventing a look per page. Run
`node "<plugin-root>/lib/html-branding.mjs" --in "<page>" --out "<page>" [--option '<branding JSON>']`
(omit `--option` if empty/unsubstituted; single-quote JSON, escaping `'` as `'\''`) to inline the token layer and resolved `branding` overrides into the one `<style>` and place any
logo in `.rv-bar` while keeping toggle, comment box and floor unchanged (print any notices; unset
leaves the page unchanged). Name layout habits to leave out: italic accent words in headings,
numbered "01 / 02 / 03" section labels, pill buttons/badges, hero banners, and any style the user
names; add disliked choices for the rest of the session and re-render.

**Local-file placement.** Write the local HTML file via the platform's temp
primitive, never into the consumer's repository tree (only the `excalidraw-file` target writes
there). On Unix/Linux/Git Bash,
create a private run directory and echo it in the same call,
`d=$(mktemp -d "${TMPDIR:-/tmp}/visualize-XXXXXX"); echo "$d"`, then write the
page to `<echoed dir>/visualize.html`. Echo it in that call: the directory name
is random, so an unechoed path is unrecoverable in the call that writes the file
(what carries between Bash calls:
[Tools reference, "What persists between commands"](https://code.claude.com/docs/en/tools-reference#what-persists-between-commands)).
Carry the temp root in the positional template, the one form GNU and BSD `mktemp` accept identically, since `-p`/`--tmpdir`/`-t` differ between the dialects and a bare relative template silently creates the file in the **current directory**, the consumer's repository. Keep the `XXXXXX` placeholders **trailing**. BSD `mktemp` (macOS) substitutes only trailing Xs, so an extension after them is not portable.
That is why the page takes a fixed name inside the generated directory rather
than a `visualize-XXXXXX.html` template, which macOS cannot create at all. On Windows,
a user-scoped temp under
`%LOCALAPPDATA%\Temp`. One file per run. The path is handed back to the user, so
do not delete it. It must still be readable when they open it. Open it for the
user (`start <path>` on Windows, `open <path>` on macOS, `xdg-open <path>` on
Linux) and report the absolute path.

A **mermaid diagram** is the sharp case. A local HTML file renders it only if the
page **embeds** a mermaid renderer inline. What a published Artifact page may load
is in [Artifacts: Page constraints](https://code.claude.com/docs/en/artifacts#page-constraints).
Keep the file self-contained; never load a renderer from the network, which breaks offline use and, for output kept local or otherwise sensitive,
would expose the page to a third party. A plain file with a bare `mermaid` block
does not render. So if no mermaid-capable surface is reachable and no trusted
renderer can be embedded, deliver the mermaid **source** fence in the terminal and
say it is unrendered. Never open a page that shows source instead of the promised
picture.

Parse every mermaid block before it is emitted, whatever the medium. Write each diagram to a
`.mmd` file (or use the markdown file holding the ` ```mermaid ` fence) and run:

```bash
node "<plugin-root>/lib/mermaid-gate.mjs" [--svg-dir "<dir>"] <file>...
```

Stdout is one JSON report; each block has `file`, `line`, `status` (`ok` or `error`) and `render`
(`svg` or `source`). Exit 1 means a block failed to parse. For a local file, pass `--svg-dir` and
embed the SVG a block names in place of the fence. For an Artifact, omit `--svg-dir` and run the parse
only (why: [the catalog's Published Artifact entry](decision-matrix.md#published-artifact)).

- `status: error`: do not write the page. Report the block's `file`, `line` and `error`, fix the
  diagram, run the gate again.
- `render: source`: keep the mermaid source and print the block's `reason` beside it. Never call
  such a page rendered.
- Without `mmdc` the parse is a structural check (unknown diagram type, unterminated quote,
  unbalanced flowchart brackets), so say an `ok` does not prove every syntax error is absent.
- The gate uses `mmdc` only at the minimum version in `prerequisites.json` or newer, found on PATH
  or at `node_modules/.bin/mmdc` under the working directory. An older one is treated as absent.
  A failure that is not a parse error (no Chrome) falls back to source with the failure as the
  reason. Pointer: <https://github.com/mermaid-js/mermaid-cli/releases>. Recheck when the
  Artifact runtime's Mermaid version (see `context/decision-matrix.md`) moves to a different major.
- Check the prerequisites with
  `node "<plugin-root>/lib/prerequisites.mjs" check "<plugin-root>" --data-dir "<plugin-data>"`.

Honor a preference without overproducing: a publishing medium still renders a trivial
three-row table inline, and a medium with no page degrades a rich form to its best
terminal approximation with a visible note rather than dropping detail silently.
