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
user with `node "<plugin-root>/lib/open-file.mjs" "<path>"`, which picks the host's opener, and
report the absolute path it prints. An unattended run (loop, lane, CI, background, `dontAsk`)
skips the helper and reports the path only; the rest of when to open is in
[rendered-views, "Opening a rendered file"](https://github.com/melodic-software/claude-code-plugins/blob/main/docs/contracts/rendered-views/README.md#opening-a-rendered-file). When the `SendUserFile` tool resolves in this session, also send the page with it, as the skill's Boundary section says.

A **mermaid diagram** is the sharp case. A local HTML file renders it only if the
page **embeds** a mermaid renderer inline. What a published Artifact page may load
is in [Artifacts: Page constraints](https://code.claude.com/docs/en/artifacts#page-constraints).
Keep the file self-contained; never load a renderer from the network, which breaks offline use and, for output kept local or otherwise sensitive,
would expose the page to a third party. A plain file with a bare `mermaid` block
does not render. The trusted renderer is the pinned bundle that
`<plugin-root>/lib/mermaid-inline.mjs` keeps in the plugin data directory and embeds, as the
skill's gate step says. Its version and hash are recorded in the script, and a bundle that does
not match is refused. So if no mermaid-capable surface is reachable and that renderer cannot be
embedded, deliver the mermaid **source** fence in the terminal and
say it is unrendered. Never open a page that shows source instead of the promised
picture.
