#!/usr/bin/env python3
"""Select a pixel-art backend and write the artifact contract.

  python3 backends.py spec.json --out dir
  python3 backends.py spec.json --out dir --backend aseprite
  python3 backends.py --ingest frame.png --palette pico-8 --out dir --width 32 --height 32

`native` always works. `aseprite` runs when the CLI is on PATH (or ASEPRITE). A missing backend
prints one line and renders with native. An adapter that cannot meet the contract does the same
and does not leave a partial sheet behind.
"""

import argparse
import json
import os
import pathlib
import re
import shutil
import subprocess
import sys
import tempfile
from dataclasses import dataclass
from typing import Any

import aseprite_backend
import image_pipeline
import palette as palette_mod
import render

NOTICES = {
    "aseprite-missing": "Aseprite not found on PATH; rendered with the native backend",
}


REMOVED_SERVICE_KEYS = ("PIXELLAB_API_TOKEN", "RD_API_KEY")


def backend_name(explicit, env):
    name = (
        (explicit or env.get("CLAUDE_PLUGIN_OPTION_BACKEND") or "native")
        .strip()
        .lower()
    )
    if name in ("", "native"):
        return "native"
    return name


def find_aseprite(env):
    candidate = env.get("ASEPRITE") or shutil.which("aseprite", path=env.get("PATH"))
    if not candidate:
        return None
    try:
        proc = subprocess.run(  # noqa: S603
            [candidate, "--version"],
            capture_output=True,
            text=True,
            timeout=20,
            env=env,
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired):
        return None
    if proc.returncode != 0:
        return None
    return candidate


def _native(spec, out_dir, scale, spec_path, notice):
    if notice:
        print(notice)
    try:
        return render.render(spec, out_dir, scale, spec_path)
    except (ValueError, KeyError, OSError) as exc:
        raise RuntimeError(str(exc)) from exc


def _upscale_sheet(sheet_path, preview_path, scale):
    _width, _height, rows = palette_mod.read_png(sheet_path)
    if scale == 1:
        shutil.copyfile(sheet_path, preview_path)
        return
    big = []
    for row in rows:
        expanded = [pixel for pixel in row for _ in range(scale)]
        big.extend([expanded] * scale)
    render.write_png(preview_path, len(big[0]), len(big), big)


def _check_sheet(sheet_path, palette):
    _width, _height, rows = palette_mod.read_png(sheet_path)
    bad = image_pipeline.palette_violations(rows, palette)
    if bad:
        raise RuntimeError(f"sheet.png has {bad} pixels outside the palette")


def _normalize_sheet_json(data_path, plan):
    """Rewrite Aseprite's json-hash into the contract shape; return why it cannot, or None.

    Aseprite emits one frame per sheet slot (null cells are empty frames) in sheet order, keyed by
    a filename pattern, and records the absolute --sheet path as meta.image. The frames map back to
    spec names by position, so the result does not depend on the key format.
    """
    try:
        data = json.loads(data_path.read_text())
    except (ValueError, OSError):
        return "sheet.json is unreadable"
    frames = data.get("frames") if isinstance(data, dict) else None
    meta = data.get("meta") if isinstance(data, dict) else None
    if not isinstance(frames, dict) or not isinstance(meta, dict):
        return "sheet.json has no frames map or meta block"
    names = [frame["name"] for frame in plan["frames"]]
    if len(frames) != len(names):
        return f"sheet.json has {len(frames)} frames for {len(names)} sheet cells"
    cells = list(frames.values())
    kept = [i for i, name in enumerate(names) if name is not None]
    data["frames"] = {names[i]: cells[i] for i in kept}
    meta["image"] = "sheet.png"
    if "frameTags" in meta:
        tags = []
        for tag in meta["frameTags"]:
            inside = [n for n, i in enumerate(kept) if tag["from"] <= i <= tag["to"]]
            if inside:
                tags.append(dict(tag, **{"from": inside[0], "to": inside[-1]}))
        meta["frameTags"] = tags
    data_path.write_text(json.dumps(data, indent=2))
    return None


def _run_aseprite_commands(
    commands: list[list[str]], env: dict[str, str]
) -> str | None:
    for argv in commands:
        try:
            proc = subprocess.run(  # noqa: S603
                argv,
                capture_output=True,
                text=True,
                timeout=120,
                env=env,
                check=False,
            )
        except (OSError, subprocess.TimeoutExpired) as exc:
            return f"Aseprite failed ({exc})"
        if proc.returncode != 0:
            detail = (
                (proc.stderr or proc.stdout or "export failed").strip().splitlines()
            )
            tail = detail[-1] if detail else "export failed"
            return f"Aseprite failed ({tail})"
    return None


def _prune_stale_gifs(out_dir: pathlib.Path, prepared: dict[str, Any]) -> None:
    previous = out_dir / "sheet.json"
    if not previous.is_file():
        return
    try:
        old_tags = json.loads(previous.read_text()).get("meta", {}).get("frameTags", [])
    except (ValueError, OSError):
        old_tags = []
    live = set(prepared.get("animations") or {"all": None})
    for tag in old_tags:
        name = tag.get("name", "") if isinstance(tag, dict) else ""
        if name not in live and re.fullmatch(r"[\w-]+", name):
            (out_dir / f"{name}.gif").unlink(missing_ok=True)


def _run_aseprite(spec, out_dir, scale, spec_path, env):
    executable = find_aseprite(env)
    if executable is None:
        return _native(spec, out_dir, scale, spec_path, NOTICES["aseprite-missing"])

    def fallback(reason):
        return _native(
            spec,
            out_dir,
            scale,
            spec_path,
            f"{reason}; rendered with the native backend",
        )

    prepared = palette_mod.prepare_spec(spec, spec_path)
    plan = aseprite_backend.export_plan(prepared)
    if plan["noncontiguous"]:
        return fallback(
            f"Aseprite tags need contiguous frames ({', '.join(plan['noncontiguous'])} are split in the "
            "sheet order)"
        )
    out_dir.mkdir(parents=True, exist_ok=True)
    with tempfile.TemporaryDirectory() as tmp:
        work = pathlib.Path(tmp)
        lua_path = work / "build.lua"
        ase_path = work / "source.aseprite"
        sheet_path = work / "sheet.png"
        data_path = work / "sheet.json"
        lua_path.write_text(aseprite_backend.build_lua(prepared))
        spec_file = work / "spec.json"
        spec_file.write_text(json.dumps(prepared))
        commands = [
            aseprite_backend.script_argv(executable, lua_path, ase_path, spec_file),
            aseprite_backend.export_argv(
                executable, ase_path, sheet_path, data_path, plan["columns"]
            ),
        ]
        failure = _run_aseprite_commands(commands, env)
        if failure:
            return fallback(failure)
        if not sheet_path.is_file() or not data_path.is_file():
            return fallback("Aseprite produced no sheet")
        try:
            _check_sheet(sheet_path, prepared["palette"])
        except (RuntimeError, ValueError, OSError) as exc:
            return fallback(f"Aseprite sheet rejected ({exc})")
        problem = _normalize_sheet_json(data_path, plan)
        if problem:
            return fallback(f"Aseprite sheet rejected ({problem})")
        gif_dir = work / "gif"
        _prune_stale_gifs(out_dir, prepared)
        render.render(prepared, gif_dir, scale, spec_path)
        for name in ("sheet.png", "sheet.json"):
            shutil.copyfile(work / name, out_dir / name)
        shutil.copyfile(ase_path, out_dir / "source.aseprite")
        _upscale_sheet(sheet_path, out_dir / "preview.png", scale)
        written = ["sheet.png", "sheet.json", "preview.png", "source.aseprite"]
        for gif in sorted(gif_dir.glob("*.gif")):
            shutil.copyfile(gif, out_dir / gif.name)
            written.append(gif.name)
        print(f"Aseprite {executable} wrote source.aseprite and an Aseprite sheet.json")
        return written


@dataclass(frozen=True)
class IngestSpec:
    palette: str
    width: int
    height: int
    scale: int
    base_dir: pathlib.Path


@dataclass(frozen=True)
class RunOptions:
    backend: str | None = None
    scale: int = 8
    spec_path: pathlib.Path | None = None
    env: dict | None = None


def ingest_png(image_path, out_dir, spec):
    palette = palette_mod.resolve_palette(spec.palette, spec.base_dir)
    _w, _h, rows = palette_mod.read_png(image_path)
    frame = image_pipeline.frame_from_rgba(
        rows, palette, spec.width, spec.height, dither=False
    )
    rendered_spec = {
        "palette": palette,
        "frames": {"image": frame},
        "animations": {"all": {"frames": ["image"], "fps": 8}},
    }
    return render.render(rendered_spec, out_dir, spec.scale, None)


def run(spec, out_dir, options=None):
    opts = options or RunOptions()
    env = opts.env if opts.env is not None else os.environ.copy()
    out_dir = pathlib.Path(out_dir)
    name = backend_name(opts.backend, env)
    if name == "native":
        return _native(spec, out_dir, opts.scale, opts.spec_path, None)
    if name == "aseprite":
        local_env = {k: v for k, v in env.items() if k not in REMOVED_SERVICE_KEYS}
        return _run_aseprite(spec, out_dir, opts.scale, opts.spec_path, local_env)
    return _native(
        spec,
        out_dir,
        opts.scale,
        opts.spec_path,
        f"Unknown backend {name}; rendered with the native backend",
    )


def main(argv=None):
    parser = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    parser.add_argument("spec", nargs="?", type=pathlib.Path)
    parser.add_argument("--out", type=pathlib.Path, required=True)
    parser.add_argument("--scale", type=int, default=8)
    parser.add_argument(
        "--backend",
        help="native (default) or aseprite; an unknown name falls back to native",
    )
    parser.add_argument(
        "--ingest", type=pathlib.Path, help="snap this PNG instead of reading a spec"
    )
    parser.add_argument(
        "--palette", help="preset, palette file, or inline JSON (with --ingest)"
    )
    parser.add_argument("--width", type=int, default=32)
    parser.add_argument("--height", type=int, default=32)
    args = parser.parse_args(argv)
    env = os.environ.copy()
    try:
        if args.ingest:
            if not args.palette:
                raise RuntimeError("--ingest requires --palette")
            base = pathlib.Path.cwd()
            written = ingest_png(
                args.ingest,
                args.out,
                IngestSpec(
                    palette=args.palette,
                    width=args.width,
                    height=args.height,
                    scale=args.scale,
                    base_dir=base,
                ),
            )
        else:
            if args.spec is None:
                raise RuntimeError("a spec path is required (or pass --ingest)")
            spec = json.loads(args.spec.read_text())
            written = run(
                spec,
                args.out,
                RunOptions(
                    backend=args.backend,
                    scale=args.scale,
                    spec_path=args.spec,
                    env=env,
                ),
            )
    except (RuntimeError, ValueError, KeyError, OSError, json.JSONDecodeError) as exc:
        print(f"backends.py: {exc}", file=sys.stderr)
        return 2
    print("\n".join(str(args.out / name) for name in written))
    return 0


if __name__ == "__main__":
    sys.exit(main())
