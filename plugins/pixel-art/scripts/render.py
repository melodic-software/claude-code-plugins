#!/usr/bin/env python3
"""Render a pixel-art spec to engine-ready files using only the Python standard library.

Spec (JSON):
  palette     {"k": "#1a1c2c", ...}   one character per color; "." is always transparent
              or a string: a bundled preset name ("pico-8"), a path to a project palette
              file (relative to the spec; same shape as palettes/*.json), or inline JSON
              of the object form. See palettes/README.md for key assignment.
  frames      {"name": ["row", ...]}  every frame the same width and height
  animations  {"name": {"frames": ["f0", "f1"], "fps": 8, "durations_ms": [..optional..]}}
  sheet       {"columns": 3, "order": ["f0", ...]}   optional; defaults to one row of all frames

Snap (images from another backend), standard library, nearest sRGB color:
  render.py --snap in.png --palette pico-8 --out snapped.png
  render.py --snap in.png --palette ./project.json --out frames.json --emit-frames
  Add --dither for 4x4 Bayer ordered dither (off by default). Alpha below 128 becomes
  transparent and the rest opaque. --palette accepts a preset, a file, or inline JSON.

Outputs in --out:
  sheet.png          1x sprite sheet (the engine asset)
  sheet.json         frame rects, durations and animation tags (Aseprite json-hash shape)
  preview.png        sheet upscaled by --scale with nearest-neighbor, for review
  <animation>.gif    looping preview per animation, upscaled by --scale
"""

import argparse
import itertools
import json
import pathlib
import re
import struct
import sys
import zlib
from collections.abc import Callable
from dataclasses import dataclass
from typing import Any

import palette as palette_mod

TRANSPARENT = palette_mod.TRANSPARENT


def hex_rgb(value):
    value = value.lstrip("#")
    if len(value) != 6:
        raise ValueError(f"color {value!r} is not #rrggbb")
    return tuple(int(value[i : i + 2], 16) for i in (0, 2, 4))


def _validate_animations(spec: dict[str, Any], frames: dict[str, Any]) -> None:
    for name, anim in spec.get("animations", {}).items():
        if not re.fullmatch(r"[\w-]+", name):
            raise ValueError(
                f"animation name {name!r} must be letters, digits, _ or - (it names the GIF file)"
            )
        missing = [f for f in anim["frames"] if f not in frames]
        if missing:
            raise ValueError(f"animation {name!r} names unknown frames {missing}")
        if "durations_ms" in anim and len(anim["durations_ms"]) != len(anim["frames"]):
            raise ValueError(
                f"animation {name!r} durations_ms length differs from frames"
            )


def _check_palette(palette: dict[str, Any], parse_hex: Callable[[Any], Any]) -> None:
    for key, color in palette.items():
        if len(key) != 1 or key == TRANSPARENT:
            raise ValueError(
                f"palette key {key!r} must be one character other than '.'"
            )
        parse_hex(color)


def validate(spec):
    palette, frames = spec.get("palette"), spec.get("frames")
    if not palette or not frames:
        raise ValueError("spec needs non-empty 'palette' and 'frames'")
    _check_palette(palette, hex_rgb)
    empty = [name for name, rows in frames.items() if not rows or not rows[0]]
    if empty:
        raise ValueError(f"frames {empty} are empty")
    first = next(iter(frames.values()))
    h, w = len(first), len(first[0])
    for name, rows in frames.items():
        if len(rows) != h or any(len(r) != w for r in rows):
            raise ValueError(f"frame {name!r} is not {w}x{h}")
        unknown = {c for r in rows for c in r if c != TRANSPARENT and c not in palette}
        if unknown:
            raise ValueError(
                f"frame {name!r} uses colors not in the palette: {sorted(unknown)}"
            )
    _validate_animations(spec, frames)
    order = spec.get("sheet", {}).get("order", [])
    missing = [f for f in order if f is not None and f not in frames]
    if missing:
        raise ValueError(f"sheet order names unknown frames {missing}")
    return w, h


def upscale(rows: list[list[Any]], scale: int) -> list[list[Any]]:
    """Nearest-neighbor: every pixel and every row repeated `scale` times."""
    big: list[list[Any]] = []
    for row in rows:
        big.extend([[pixel for pixel in row for _ in range(scale)]] * scale)
    return big


def write_png(path, width, height, rows):
    """rows: list of lists of (r, g, b, a)."""
    raw = bytearray()
    previous, line = None, b""
    for row in rows:
        if row is not previous:
            previous, line = row, b"\x00" + bytes(itertools.chain.from_iterable(row))
        raw += line

    def chunk(tag, data):
        return (
            struct.pack(">I", len(data))
            + tag
            + data
            + struct.pack(">I", zlib.crc32(tag + data))
        )

    path.write_bytes(
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
        + chunk(b"IDAT", zlib.compress(raw, 9))
        + chunk(b"IEND", b"")
    )


def lzw_encode(indices, min_code_size):
    """Variable-width GIF LZW, emitting a clear code when the 4096-entry table fills."""
    clear, end = 1 << min_code_size, (1 << min_code_size) + 1
    out, acc, nbits = bytearray(), 0, 0
    size = min_code_size + 1

    def emit(code):
        nonlocal acc, nbits
        acc |= code << nbits
        nbits += size
        while nbits >= 8:
            out.append(acc & 0xFF)
            acc >>= 8
            nbits -= 8

    table, nxt = {}, end + 1
    emit(clear)
    current = indices[0]
    for px in indices[1:]:
        candidate = (current << 8) | px
        if candidate in table:
            current = table[candidate]
            continue
        emit(current)
        if nxt < 4096:
            table[candidate] = nxt
            nxt += 1
            if nxt > (1 << size) and size < 12:
                size += 1
        else:
            emit(clear)
            table, nxt, size = {}, end + 1, min_code_size + 1
        current = px
    emit(current)
    emit(end)
    if nbits:
        out.append(acc & 0xFF)
    return bytes(out)


def write_gif(
    path: str | pathlib.Path,
    size: tuple[int, int],
    colors: Any,
    frames: Any,
    delays_cs: Any,
) -> None:
    """colors: list of (r, g, b); index 0 of every frame is transparent. frames: flat index lists."""
    width, height = size
    bits = 2
    while (1 << bits) < len(colors) + 1:
        bits += 1
    if bits > 8:
        raise ValueError("GIF allows at most 255 colors plus transparency")
    table = bytearray(3 * (1 << bits))
    for i, rgb in enumerate(colors, 1):
        table[3 * i : 3 * i + 3] = bytes(rgb)
    data = bytearray(
        b"GIF89a"
        + struct.pack("<HHBBB", width, height, 0x80 | (bits - 1), 0, 0)
        + table
    )
    data += b"\x21\xff\x0bNETSCAPE2.0\x03\x01\x00\x00\x00"
    frames = list(frames)
    bodies: dict[int, bytes] = {}
    for indices, delay in zip(frames, delays_cs, strict=True):
        data += b"\x21\xf9\x04" + struct.pack("<BHBB", 0x09, delay, 0, 0)
        data += b"\x2c" + struct.pack("<HHHHB", 0, 0, width, height, 0) + bytes([bits])
        if id(indices) not in bodies:
            bodies[id(indices)] = lzw_encode(indices, bits)
        body = bodies[id(indices)]
        for i in range(0, len(body), 255):
            block = body[i : i + 255]
            data += bytes([len(block)]) + block
        data += b"\x00"
    data += b"\x3b"
    pathlib.Path(path).write_bytes(bytes(data))


def frame_durations(anim):
    if "durations_ms" in anim:
        return list(anim["durations_ms"])
    return [round(1000 / anim.get("fps", 8))] * len(anim["frames"])


def _sheet_pixels(
    order: list[str | None],
    frames: dict[str, Any],
    rgba: dict[str, tuple[int, ...]],
    layout: tuple[int, int, int, int],
) -> list[list[tuple[int, ...]]]:
    columns, rows_n, w, h = layout
    grid = [[rgba[TRANSPARENT]] * (columns * w) for _ in range(rows_n * h)]
    for i, name in enumerate(order):
        if name is None:
            continue
        ox, oy = (i % columns) * w, (i // columns) * h
        for y, row in enumerate(frames[name]):
            grid[oy + y][ox : ox + w] = [rgba[c] for c in row]
    return grid


def prune_gifs(out_dir: pathlib.Path, tags: Any, live: Any) -> None:
    """Delete the GIF of every previous frame tag whose name is not in `live`."""
    for tag in tags:
        name = tag.get("name", "")
        if name not in live and re.fullmatch(r"[\w-]+", name):
            (out_dir / f"{name}.gif").unlink(missing_ok=True)


def _prune_removed_gifs(
    out_dir: pathlib.Path, animations: dict[str, dict[str, Any]]
) -> None:
    previous = out_dir / "sheet.json"
    if previous.exists():
        meta = json.loads(previous.read_text()).get("meta", {})
        prune_gifs(out_dir, meta.get("frameTags", []), animations)


def _build_sheet_meta(
    placed: dict[str, tuple[int, int]],
    animations: dict[str, dict[str, Any]],
    frame_size: tuple[int, int],
    sheet_size: tuple[int, int],
) -> dict[str, Any]:
    w, h = frame_size
    sheet_w, sheet_h = sheet_size
    frame_meta: dict[str, Any] = {}
    for name, (x, y) in placed.items():
        frame_meta[name] = {
            "frame": {"x": x, "y": y, "w": w, "h": h},
            "rotated": False,
            "trimmed": False,
            "spriteSourceSize": {"x": 0, "y": 0, "w": w, "h": h},
            "sourceSize": {"w": w, "h": h},
            "duration": 100,
        }
    tags = []
    for name, anim in animations.items():
        durations = frame_durations(anim)
        for f, ms in zip(anim["frames"], durations, strict=True):
            if f in frame_meta:
                frame_meta[f]["duration"] = ms
        tags.append(
            {
                "name": name,
                "frames": anim["frames"],
                "durations_ms": durations,
                "direction": anim.get("direction", "forward"),
            }
        )
    return {
        "frames": frame_meta,
        "meta": {
            "app": "pixel-art render.py",
            "image": "sheet.png",
            "format": "RGBA8888",
            "size": {"w": sheet_w, "h": sheet_h},
            "scale": "1",
            "frameTags": tags,
        },
    }


def sheet_layout(spec: dict[str, Any]) -> tuple[list[str | None], int]:
    """(order, columns); defaults to one row of all frames."""
    sheet = spec.get("sheet", {})
    order = sheet.get("order") or list(spec["frames"])
    return order, sheet.get("columns") or len(order)


def render(
    spec: dict[str, Any],
    out_dir: pathlib.Path,
    scale: int = 8,
    spec_path: str | pathlib.Path | None = None,
) -> list[str]:
    spec = palette_mod.prepare_spec(spec, spec_path)
    w, h = validate(spec)
    out_dir.mkdir(parents=True, exist_ok=True)
    palette, frames = spec["palette"], spec["frames"]
    rgba = {k: (*hex_rgb(v), 255) for k, v in palette.items()}
    rgba[TRANSPARENT] = (0, 0, 0, 0)

    order, columns = sheet_layout(spec)
    rows_n = -(-len(order) // columns)
    placed = {}
    for i, name in enumerate(order):
        if name is not None and name not in placed:
            placed[name] = ((i % columns) * w, (i // columns) * h)

    pixels = _sheet_pixels(order, frames, rgba, (columns, rows_n, w, h))
    write_png(out_dir / "sheet.png", columns * w, rows_n * h, pixels)
    write_png(
        out_dir / "preview.png",
        columns * w * scale,
        rows_n * h * scale,
        upscale(pixels, scale),
    )

    animations: dict[str, dict[str, Any]] = spec.get("animations") or {
        "all": {"frames": list(frames), "fps": 8}
    }
    _prune_removed_gifs(out_dir, animations)
    index_of = {k: i + 1 for i, k in enumerate(palette)}
    index_of[TRANSPARENT] = 0
    gif_colors = [rgba[k][:3] for k in palette]
    for name, anim in animations.items():
        flat = {}
        for f in dict.fromkeys(anim["frames"]):
            rows = upscale([[index_of[c] for c in row] for row in frames[f]], scale)
            flat[f] = list(itertools.chain.from_iterable(rows))
        delays = [max(2, round(ms / 10)) for ms in frame_durations(anim)]
        write_gif(
            out_dir / f"{name}.gif",
            (w * scale, h * scale),
            gif_colors,
            [flat[f] for f in anim["frames"]],
            delays,
        )

    meta = _build_sheet_meta(placed, animations, (w, h), (columns * w, rows_n * h))
    (out_dir / "sheet.json").write_text(json.dumps(meta, indent=2))
    return sorted(
        ["sheet.png", "preview.png", "sheet.json"]
        + [f"{name}.gif" for name in animations]
    )


@dataclass(frozen=True)
class SnapOptions:
    dither: bool = False
    emit_frames: bool = False
    base_dir: pathlib.Path | None = None


def snap_image(
    source: Any,
    palette_value: Any,
    out_path: str | pathlib.Path,
    options: SnapOptions | None = None,
) -> list[str]:
    opts = options or SnapOptions()
    _width, _height, rows = palette_mod.read_png(source)
    base = (
        pathlib.Path(opts.base_dir) if opts.base_dir is not None else pathlib.Path.cwd()
    )
    resolved = palette_mod.resolve_palette(palette_value, base)
    if not resolved:
        raise ValueError("snap palette resolved to an empty object")
    _check_palette(resolved, palette_mod.hex_rgb)
    out_path = pathlib.Path(out_path)
    out_path.parent.mkdir(parents=True, exist_ok=True)
    if opts.emit_frames:
        frame = palette_mod.snap_frame_rows(rows, resolved, opts.dither)
        spec = {"palette": resolved, "frames": {"snap": frame}}
        out_path.write_text(json.dumps(spec, indent=2))
        return [out_path.name]
    _keys, colors = palette_mod.palette_colors(resolved)
    snapped = palette_mod.snap_rgba(rows, colors, opts.dither)
    write_png(out_path, len(snapped[0]), len(snapped), snapped)
    return [out_path.name]


def main(argv=None):
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("spec", nargs="?", type=pathlib.Path)
    parser.add_argument("--out", type=pathlib.Path, required=True)
    parser.add_argument(
        "--scale",
        type=int,
        default=8,
        help="preview and GIF upscale factor (default 8)",
    )
    parser.add_argument("--snap", type=pathlib.Path, help="PNG to snap onto --palette")
    parser.add_argument(
        "--palette", help="preset name, palette file, or inline JSON object"
    )
    parser.add_argument(
        "--dither",
        action="store_true",
        help="4x4 Bayer ordered dither (off by default)",
    )
    parser.add_argument(
        "--emit-frames",
        action="store_true",
        help="write a spec JSON of frame rows instead of a PNG",
    )
    args = parser.parse_args(argv)
    try:
        if args.snap:
            if args.spec is not None:
                raise ValueError("pass either a spec or --snap, not both")
            if not args.palette:
                raise ValueError("--snap requires --palette")
            snap_image(
                args.snap,
                args.palette,
                args.out,
                SnapOptions(dither=args.dither, emit_frames=args.emit_frames),
            )
            print(args.out)
            return 0
        if args.spec is None:
            raise ValueError("a spec path is required (or pass --snap)")
        written = render(
            json.loads(args.spec.read_text()), args.out, args.scale, spec_path=args.spec
        )
    except (ValueError, KeyError, OSError) as exc:
        print(f"render.py: {exc}", file=sys.stderr)
        return 2
    print("\n".join(str(args.out / name) for name in written))
    return 0


if __name__ == "__main__":
    sys.exit(main())
