import json
from pathlib import Path
from typing import Any


def name(k):
    return f"d{k:03d}"


def drawing(folder, k):
    return Path(folder) / f"{name(k)}.png"


def src(work):
    return Path(work) / "src"


def traces_dir(work):
    return Path(work) / "d"


def index(work):
    return traces_dir(work) / "index.json"


def drawings(work: Path | str) -> list[Any]:
    return json.loads(index(work).read_text(encoding="utf-8"))["drawings"]


def only_range(spec: str | None) -> tuple[int, ...]:
    return tuple(map(int, spec.split("-"))) if spec else (0, 10**9)


def trace(work, k):
    return traces_dir(work) / f"{name(k)}.json"


def numbered(paths):
    return sorted(paths, key=lambda p: int(p.stem[1:]))


def traces(work):
    return numbered(traces_dir(work).glob("d[0-9]*.json"))


def source(work, k):
    return drawing(src(work), k)


def out(work, tag):
    return Path(work) / "out" / tag


def rep(work, tag):
    return out(work, tag) / "rep"


def overrides(work):
    return Path(work) / "overrides.json"


def learnings(work):
    return Path(work) / "learnings.md"


def frames(folder):
    return numbered(Path(folder).glob("f[0-9]*.png"))
