"""The parts of the edit document (edl.json) that are read straight off the replay and the configuration."""

from collections.abc import Callable
from typing import Any

from edl_steps import Event, Step


def title_card(
    script: dict[str, Any], pacing: dict[str, Any], *, shown: bool
) -> dict[str, Any]:
    return {
        "text": script.get("title", ""),
        "subtitle": script.get("subtitle", ""),
        "duration": pacing["title"] if shown else 0.0,
    }


def caption_style(captions: dict[str, Any], font: str | None) -> dict[str, Any]:
    return {
        "height": captions["pill_h"],
        "fade": captions["fade"],
        "font_size": captions["font_size"],
        "font": font,
        "background": [17, 20, 28],
        "text": [255, 255, 255],
        "margin": captions["margin"],
    }


def cursor_track(events: list[Event], hidden_from: float | None) -> dict[str, Any]:
    """Where the drawn cursor goes, which shape it has and where it clicks."""
    moves = [e for e in events if e["name"] == "move"]
    return {
        "start": moves[0]["from"],
        "moves": [
            {k: e[k] for k in ("t", "t1", "from", "to", "bow") if k in e} for e in moves
        ],
        "kinds": [
            {"t": e["t"], "kind": e["kind"]} for e in events if e["name"] == "cursor"
        ],
        "clicks": [
            {"t": e["t"], "x": e["x"], "y": e["y"], "box": e["box"]}
            for e in events
            if e["name"] == "click"
        ],
        "hidden_from": hidden_from,
    }


def step_summaries(
    steps: list[Step], out_of: Callable[[float], float]
) -> list[dict[str, Any]]:
    """What quality control and the review read about each step; `out_of` gives a source time's output time."""
    return [
        {
            "id": s["id"],
            "caption": s["caption"],
            "outcome": s["outcome"],
            "navigates": s["navigates"],
            "target_box": s["target_box"],
            "click_t": s["ck"]["t"],
            "click_out": round(out_of(s["ck"]["t"]), 4),
        }
        for s in steps
    ]
