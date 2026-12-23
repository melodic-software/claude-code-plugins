"""Reads a capture's events into the steps build_edl.py edits, and names what is missing from them."""

from dataclasses import dataclass, field
from typing import Any

Event = dict[str, Any]
Step = dict[str, Any]


@dataclass
class Replay:
    """A capture's events, grouped by step in the order the steps first act."""

    events: list[Event]
    by: dict[str, list[Event]] = field(init=False)

    def __post_init__(self) -> None:
        acting = [e for e in self.events if e.get("step") and e["name"] != "move"]
        order = dict.fromkeys(str(e["step"]) for e in acting)
        self.by = {s: [e for e in self.events if e.get("step") == s] for s in order}

    def first(self, step: str, name: str) -> Any:
        return next((e for e in self.by[step] if e["name"] == name), None)

    def last(self, step: str, name: str) -> Any:
        return next((e for e in reversed(self.by[step]) if e["name"] == name), None)

    def problems(self, fps: int) -> list[str]:
        """What keeps the events from being a demo replay that plays at `fps`."""
        errs: list[str] = []
        for s in self.by:
            hover = self.first(s, "hover")
            if hover and self.first(s, "click"):
                errs.append(
                    f"step {s}: mixes a hover with a click (a hover is a step of its own)"
                )
            errs += [
                f"step {s}: no {need} event (each step is a demo.click or demo.animate ... demo.settle, or one demo.hover)"
                for need in (("move",) if hover else ("move", "click", "settled"))
                if self.first(s, need) is None
            ]
            stepped = self.first(s, "stepped")
            if stepped and stepped["fps"] != fps:
                errs.append(
                    f"step {s}: recorded frame by frame at {stepped['fps']} fps, but output.fps is {fps}; record again with "
                    "the same --config"
                )
        return errs

    def steps(self, script: dict[str, Any]) -> list[Step]:
        """One record per step: its events, its caption and outcome, and whether it changes the page's URL."""
        steps: list[Step] = []
        for s, events in self.by.items():
            info = script.get("steps", {}).get(s, {})
            hover = self.first(s, "hover")
            ck, st, typ = (
                (hover, {"t": hover["t"]}, None)
                if hover
                else (
                    self.first(s, "click"),
                    self.last(s, "settled"),
                    self.first(s, "type"),
                )
            )
            mv = next(
                (
                    e
                    for e in reversed(events)
                    if e["name"] == "move" and e["t"] <= ck["t"]
                ),
                self.first(s, "move"),
            )
            nav = (ck.get("url") or "") != (st.get("url") or ck.get("url") or "")
            type_mask = (typ if nav else st).get("modal") if typ else None
            steps.append(
                {
                    "id": s,
                    "mv": mv,
                    "ck": ck,
                    "st": st,
                    "typ": typ,
                    "type_mask": type_mask,
                    "navigates": nav,
                    "hover": hover,
                    "stepped": self.first(s, "stepped"),
                    "caption": info.get("caption", s),
                    "outcome": info.get("outcome"),
                    "target_box": ck["box"],
                    "block": ck.get("block"),
                }
            )
        return steps
