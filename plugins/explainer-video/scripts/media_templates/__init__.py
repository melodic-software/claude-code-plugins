# GENERATED from lib/media-render/media_templates/__init__.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
"""Frame templates: one storyboard moment -> one self-contained HTML page.

TEMPLATES: the template names a storyboard moment may use.
page(moment, board_title, chapter_title, position, size, band, stylesheet=None, base_dir=None, part=None) -> html
  Every string from the storyboard is HTML-escaped; class names come only from fixed sets, never from data.
  size: (width, height) in CSS pixels; band: the bottom share of the height kept free for burned captions.
  Both are injected after the stylesheet, so they win over its own size and bottom padding.
  stylesheet: CSS text replacing the bundled frames.css (config `frame_stylesheet`).
  base_dir: where a screenshot moment's image path resolves; the image is inlined as a data URI.
  part: (j, m) when the moment's list is split over m frames and this is frame j; the header says so.
entries(moment) -> how many list entries a moment may split across frames (0 for a template that never splits).
subset(moment, start, stop) -> the moment showing only entries [start, stop) of that list.
frame_text(moment, board_title, chapter_title) -> every string a frame shows, for the scan.
Standard library only.
"""

import base64
import html
from dataclasses import dataclass
from pathlib import Path
from typing import Any


@dataclass(frozen=True)
class PageOptions:
    board_title: str
    chapter_title: str
    position: tuple[int, int]
    size: tuple[int, int]
    band: float
    stylesheet: str | None = None
    base_dir: Path | str | None = None
    part: tuple[int, int] | None = None


STYLESHEET = Path(__file__).with_name("frames.css")
LINE_KINDS = {"+": "add", "-": "del", " ": "ctx"}
RISK_LEVELS = ("low", "medium", "high", "critical")
DIAGRAM_LAYOUTS = ("flow", "stack", "group")
IMAGE_TYPES = {
    ".png": "image/png",
    ".jpg": "image/jpeg",
    ".jpeg": "image/jpeg",
    ".webp": "image/webp",
}


def esc(value):
    return html.escape(str(value if value is not None else ""), quote=True)


def _lines(items):
    return "".join(f'<div class="ln">{esc(t)}</div>' for t in items or [])


def _title(d, board_title):
    sub = (
        f'<p class="subtitle">{esc(d.get("subtitle"))}</p>' if d.get("subtitle") else ""
    )
    n = len(board_title or "")
    size = " longer" if n > 100 else " long" if n > 60 else ""
    return f'<section class="title{size}"><h1>{esc(board_title)}</h1>{sub}</section>'


def _code_hunk(d):
    rows = []
    for ln in d.get("lines") or []:
        kind = LINE_KINDS.get(ln.get("kind", " "), "ctx")
        mark = {"add": "+", "del": "−", "ctx": " "}[kind]
        rows.append(
            f'<tr class="{kind}"><td class="n">{esc(ln.get("n", ""))}</td><td class="m">{mark}</td>'
            f'<td class="t">{esc(ln.get("text", ""))}</td></tr>'
        )
    note = f'<p class="note">{esc(d["note"])}</p>' if d.get("note") else ""
    return (
        f'<section class="code"><div class="path">{esc(d.get("path"))}</div>'
        f'<table class="hunk">{"".join(rows)}</table>{note}</section>'
    )


def _diagram(d):
    nodes = []
    for n in d.get("nodes") or []:
        detail = (
            f'<div class="detail">{esc(n.get("detail"))}</div>'
            if n.get("detail")
            else ""
        )
        nodes.append(
            f'<div class="node"><div class="label">{esc(n.get("label"))}</div>{detail}</div>'
        )
    note = f'<p class="note">{esc(d["note"])}</p>' if d.get("note") else ""
    center = f'<div class="center">{esc(d["center"])}</div>' if d.get("center") else ""
    layout = d.get("layout") if d.get("layout") in DIAGRAM_LAYOUTS else "flow"
    joiner = "<div class=arrow>→</div>" if layout == "flow" else ""
    return f'<section class="diagram">{center}<div class="{layout}">{joiner.join(nodes)}</div>{note}</section>'


def _before_after(d):
    def side(cls, s):
        s = s or {}
        return f'<div class="side {cls}"><h2>{esc(s.get("label", cls.title()))}</h2><div class="body">{_lines(s.get("lines"))}</div></div>'

    return f'<section class="before-after">{side("before", d.get("before"))}{side("after", d.get("after"))}</section>'


def _risk_map(d):
    rows = []
    for r in d.get("rows") or []:
        level = r.get("level") if r.get("level") in RISK_LEVELS else "medium"
        rows.append(
            f'<tr><td class="area">{esc(r.get("area"))}</td><td><span class="risk {level}">{level}</span></td>'
            f'<td class="note">{esc(r.get("note"))}</td></tr>'
        )
    return f'<section class="risk-map"><table>{"".join(rows)}</table></section>'


def _also_changed(d):
    rows = "".join(
        f'<li><span class="path">{esc(f.get("path"))}</span><span class="summary">{esc(f.get("summary"))}</span></li>'
        for f in d.get("files") or []
    )
    return (
        f'<section class="also-changed"><h2>Also changed</h2><ul>{rows}</ul></section>'
    )


def inside(base_dir, rel):
    """base_dir / rel with symlinks resolved; ValueError when it lands outside base_dir."""
    base = Path(base_dir or ".").resolve()
    path = (base / str(rel)).resolve()
    if not path.is_relative_to(base):
        raise ValueError(f"{rel!r} resolves outside the storyboard folder")
    return path


def _screenshot(d, base_dir):
    path = inside(base_dir, d.get("image", ""))
    mime = IMAGE_TYPES.get(path.suffix.lower())
    if not mime or not path.is_file():
        raise ValueError(
            f"screenshot image {d.get('image')!r} is not a readable png, jpeg or webp file"
        )
    data = base64.b64encode(path.read_bytes()).decode()
    caption = f'<p class="note">{esc(d["caption"])}</p>' if d.get("caption") else ""
    return f'<section class="screenshot"><img alt="{esc(d.get("alt"))}" src="data:{mime};base64,{data}">{caption}</section>'


_BODIES = {
    "title": lambda d, board_title, base: _title(d, board_title),
    "code-hunk": lambda d, *_: _code_hunk(d),
    "diagram": lambda d, *_: _diagram(d),
    "before-after": lambda d, *_: _before_after(d),
    "risk-map": lambda d, *_: _risk_map(d),
    "also-changed": lambda d, *_: _also_changed(d),
    "screenshot": lambda d, board_title, base: _screenshot(d, base),
}
TEMPLATES = tuple(_BODIES)
PAGED = {"also-changed": "files", "code-hunk": "lines", "risk-map": "rows"}


def entries(moment):
    key = PAGED.get(moment.get("template"))
    items = (moment.get("data") or {}).get(key) if key else None
    return len(items) if isinstance(items, list) else 0


def subset(moment, start, stop):
    """A code hunk's note closes the hunk, so it shows only on the frame holding the last line."""
    d = dict(moment.get("data") or {})
    key = PAGED[moment["template"]]
    total = len(d[key])
    d[key] = d[key][start:stop]
    if moment["template"] == "code-hunk" and stop < total:
        d.pop("note", None)
    return {**moment, "data": d}


def _part(part):
    if not part or part[1] < 2:
        return ""
    j, m = part
    return f'<span class="part">{"continued, " if j > 1 else ""}part {j} of {m}</span>'


def page(
    moment: Any, *args: Any, options: PageOptions | None = None, **kwargs: Any
) -> str:
    if options is not None:
        if args or kwargs:
            raise TypeError("pass either options or positional/keyword arguments")
        opts = options
    else:
        names = (
            "board_title",
            "chapter_title",
            "position",
            "size",
            "band",
            "stylesheet",
            "base_dir",
            "part",
        )
        resolved: dict[str, Any] = dict(zip(names, args))
        for key, val in kwargs.items():
            if key not in names:
                raise TypeError(f"unexpected keyword argument {key!r}")
            if key in resolved:
                raise TypeError(f"multiple values for argument {key!r}")
            resolved[key] = val
        opts = PageOptions(**resolved)
    board_title = opts.board_title
    chapter_title = opts.chapter_title
    position = opts.position
    size = opts.size
    band = opts.band
    stylesheet = opts.stylesheet
    base_dir = opts.base_dir
    part = opts.part
    d, t = moment.get("data") or {}, moment["template"]
    body = _BODIES[t](d, board_title, base_dir)
    css = (
        stylesheet if stylesheet is not None else STYLESHEET.read_text(encoding="utf-8")
    )
    width, height = size
    css += (
        f"\nhtml,body{{width:{width}px;height:{height}px;overflow:hidden}}"
        f"body{{padding-bottom:{round(height * band)}px}}"
    )
    k, n = position
    return (
        '<!doctype html><html><head><meta charset="utf-8"><style>'
        + css.replace("</", "<\\/")
        + "</style></head>"
        f'<body class="t-{t}"><header><span class="chapter">{esc(chapter_title)}</span>{_part(part)}'
        f'<span class="pos">{k} / {n}</span></header><main>{body}</main></body></html>'
    )


def frame_text(moment, board_title, chapter_title):
    """Every string a frame can show (for media_scan), without markup; a screenshot's text is its sidecar's. Keys
    are included: a mistyped field renders through str(), keys and all."""
    out = [board_title, chapter_title]

    paths = ("image", "sidecar") if moment.get("template") == "screenshot" else ()

    def walk(v, top=False):
        if isinstance(v, dict):
            for k, x in v.items():
                out.append(str(k))
                if not (top and k in paths):
                    walk(x)
        elif isinstance(v, list):
            for x in v:
                walk(x)
        elif v is not None:
            out.append(str(v))

    walk(moment.get("data") or {}, top=True)
    return "\n".join(out)
