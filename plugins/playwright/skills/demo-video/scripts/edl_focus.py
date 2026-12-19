"""Layer toggles, focus data types, and box geometry helpers for demo-video EDL planning."""

from __future__ import annotations

from collections.abc import Sequence
from dataclasses import dataclass
from typing import Any

LAYERS = ("title", "camera", "cursor", "ripple", "captions", "narration")
STYLE_OFF: dict[str, set[str]] = {
    "produced": set(),
    "plain": {"title", "camera", "captions"},
}
CROP_OFF = ("title", "camera", "captions")


def parse_layers(
    style: str, spec: str | None, audio_dir: Any = None
) -> dict[str, bool]:
    """The style decides which layers exist (plain has no title, camera or captions); a toggle set to
    off or false removes its layer in either style, and on or true keeps the style's choice.
    Narration exists when there is an audio directory to play."""
    layers = {k: k not in STYLE_OFF[style] for k in LAYERS}
    layers["narration"] = bool(audio_dir)
    for item in filter(None, (spec or "").split(",")):
        name, _, value = item.partition("=")
        if name not in LAYERS or value not in ("on", "off", "true", "false"):
            raise SystemExit(
                f"--layers: expected NAME=on|off with NAME in {LAYERS}, got {item!r}"
            )
        if value in ("off", "false"):
            layers[name] = False
    return layers


@dataclass(frozen=True)
class FocusPage:
    ink: Any
    size: tuple[int, int]
    cfg: Any
    pill_w: int


@dataclass(frozen=True)
class FocusRequest:
    zrange: tuple[float, float]
    block: Any = None
    target: Any = None
    prefer: Any = None
    origin: Any = None
    budget: float | None = None
    exit_budget: float | None = None


def in_shot(
    r: Sequence[float], tb: Sequence[float], width: int, height: int, margin: float
) -> bool:
    """quality_control.py's target-headroom test: the box is inside rect r with `margin` on every side that is
    not the page boundary."""
    return (
        (tb[0] >= r[0] + margin or r[0] < 1)
        and (tb[1] >= r[1] + margin or r[1] < 1)
        and (tb[0] + tb[2] <= r[0] + r[2] - margin or r[0] + r[2] > width - 1)
        and (tb[1] + tb[3] <= r[1] + r[3] - margin or r[1] + r[3] > height - 1)
    )


def contains(
    outer: Sequence[float], inner: Sequence[float], margin: float = 0.0
) -> bool:
    return (
        inner[0] >= outer[0] + margin
        and inner[1] >= outer[1] + margin
        and inner[0] + inner[2] <= outer[0] + outer[2] - margin
        and inner[1] + inner[3] <= outer[1] + outer[3] - margin
    )
