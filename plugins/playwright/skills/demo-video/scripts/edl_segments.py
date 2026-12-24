"""Splits each step's source time into segments (move, click, typing, settle, hold) and gives each its output
seconds. Nothing between a navigating click and its settled page, and no loading window, is left in."""

import itertools
from collections.abc import Sequence
from dataclasses import dataclass
from typing import Any

from demo_common import move_duration
from edl_steps import Replay, Step
from segment_cut import cut_segment

Segment = dict[str, Any]
Window = tuple[float, float]

PLAYED_BACK = ("open", "modal", "results", "settle")


def read_seconds(text: str, captions: dict[str, float]) -> float:
    """Time to read text on screen: seconds_per_word a word, never under min_seconds."""
    return max(
        captions["min_seconds"], captions["seconds_per_word"] * len(text.split())
    )


def forbidden_windows(replay: Replay, steps: Sequence[Step]) -> list[Window]:
    """The source windows that must not be shown: a navigation until its settled page, and each loading state."""
    windows: list[Window] = []
    for stp in steps:
        if stp["navigates"]:
            acted = replay.first(stp["id"], "typed") if stp["typ"] else stp["ck"]
            windows.append((acted["t"] + 0.05 + 1e-3, stp["st"]["t"]))
    return windows + [
        (e["t"] - 0.2, e["t1"] + 0.2) for e in replay.events if e["name"] == "loading"
    ]


@dataclass(frozen=True)
class PlanOptions:
    """`slow`: how many times slower the page ran while an animated step was captured. `captions`: captions are
    drawn, so an outcome holds for its reading time. `cropped`: one component fills the frame, so no hold drifts."""

    slow: float = 1
    captions: bool = True
    cropped: bool = False


class SegmentPlan:
    """The segments of a replay in source order, and the source windows that must not be shown."""

    def __init__(
        self,
        replay: Replay,
        steps: list[Step],
        cfg: dict[str, Any],
        size: tuple[int, int],
        options: PlanOptions,
    ) -> None:
        self.replay, self.steps, self.cfg = replay, steps, cfg
        self.width, self.full = size[0], [0.0, 0.0, float(size[0]), float(size[1])]
        self.options = options
        self.animated = {e["step"] for e in replay.events if e["name"] == "animation"}
        still = cfg["motion"]["min_still_between_moves"]
        self.floors = {s["id"]: still + s.get("type_move", 0.0) for s in steps}
        self.segments: list[Segment] = []
        self.forbidden = forbidden_windows(replay, steps)
        self._plan()

    def _add(self, src0: float, src1: float, dur: float, step: str, kind: str) -> None:
        self.segments.append(
            {"src0": src0, "src1": src1, "dur": dur, "step": step, "kind": kind}
        )

    def _played(
        self, src0: float, src1: float, paced: float, step: str, kind: str
    ) -> None:
        """Add a post-click segment: at its pacing value, or at its own length at real speed when the step was
        slowed for capture."""
        dur = (src1 - src0) / self.options.slow if step in self.animated else paced
        floor = self.floors[step] if kind == "modal" else 0.0
        self._add(src0, src1, max(dur, floor), step, kind)

    def _ease(self, r0: Sequence[float] | None, r1: Sequence[float] | None) -> float:
        if not r0 or not r1:
            return 0.0
        return move_duration(r0, r1, 0.0, self.width, self.cfg["motion"])

    def _plan(self) -> None:
        pacing, events, steps = self.cfg["pacing"], self.replay.events, self.steps
        start_t = next(e["t"] for e in events if e["name"] == "start")
        end_t = next(e["t"] for e in events if e["name"] == "end")
        self._add(
            start_t, steps[0]["mv"]["t"], pacing["lead_in"], steps[0]["id"], "lead"
        )
        for k, stp in enumerate(steps):
            s, mv, ck = stp["id"], stp["mv"], stp["ck"]
            travel = max(pacing["move"], stp.get("travel", 0.0))
            self._add(mv["t"], mv["t1"], travel, s, "move")
            self._add(mv["t1"], ck["t"], pacing["pre_click"], s, "pre-click")
            if stp["typ"]:
                self._typing(stp)
            self._after_action(stp)
            next_move = steps[k + 1]["mv"]["t"] if k + 1 < len(steps) else None
            self._hold(stp, next_move, end_t)
        self.segments = [
            {**sg, "src0": p, "src1": q, "dur": d}
            for sg in self.segments
            for p, q, d in self._kept(sg)
        ]

    def _typing(self, stp: Step) -> None:
        pacing, s = self.cfg["pacing"], stp["id"]
        click_t, type_t, modal_t = stp["ck"]["t"], stp["typ"]["t"], stp["modal_at"]
        if modal_t is None:
            self._played(click_t, type_t, pacing["open_modal"], s, "open")
        else:
            frac = (modal_t - click_t) / max(type_t - click_t, 1e-9)
            self._played(click_t, modal_t, pacing["open_modal"] * frac, s, "open")
            self._played(modal_t, type_t, pacing["open_modal"] * (1 - frac), s, "modal")
        keys = [e["t"] for e in self.replay.by[s] if e["name"] == "key"] or [type_t]
        bounds = [type_t, *keys[1:], self.replay.first(s, "typed")["t"]]
        for k0, k1 in itertools.pairwise(bounds):
            self._add(k0, k1, 1 / pacing["type_cps"], s, "type")

    def _after_action(self, stp: Step) -> None:
        """From the click, or the end of typing, to the settled page."""
        pacing, s = self.cfg["pacing"], stp["id"]
        click_t, settled_t = stp["ck"]["t"], stp["st"]["t"]
        acted_t = self.replay.first(s, "typed")["t"] if stp["typ"] else click_t
        if stp["navigates"]:
            press = acted_t + 0.05
            self._add(acted_t, press, pacing["nav_press"], s, "press")
            out_d = self._ease(stp["type_rect"] or stp["click_shot"], self.full)
            self._add(press, press, out_d + pacing["cam_clear"], s, "exit")
            stp["exit_ease"] = out_d
        elif stp["typ"]:
            self._played(acted_t, settled_t, pacing["typed_to_settle"], s, "results")
        elif stp["stepped"]:
            stepped, fps = stp["stepped"], self.cfg["output"]["fps"]
            first = stepped["t"] + 0.5 / fps
            end = first + stepped["frames"] / fps
            self.segments[-1]["src1"] = first
            self._add(first, end, stepped["frames"] / fps, s, "stepped")
            settled = max(settled_t, end)
            self._add(end, settled, pacing["typed_to_settle"], s, "settle")
        elif not stp["hover"]:
            self._played(click_t, settled_t, pacing["typed_to_settle"], s, "settle")

    def _hold(self, stp: Step, next_move: float | None, end_t: float) -> None:
        pacing, hover, settled_t = self.cfg["pacing"], stp["hover"], stp["st"]["t"]
        ease = self._ease(self.full, stp.get("land_rect"))
        stp["land_ease"] = ease
        if hover:
            dur = pacing["hold"] if hover.get("hold") is None else hover["hold"]
        elif next_move is None:
            landed = pacing["after_cut"] + ease if stp["navigates"] else 0.0
            dur = landed + pacing["end_hold"]
        elif stp["navigates"]:
            dur = max(pacing["hold"], pacing["after_cut"] + ease + 1.0)
        else:
            still_max = self.cfg["quality_control"]["still_max"]
            longest_undrifted = still_max - pacing["typed_to_settle"]
            dur = (
                min(pacing["hold"], longest_undrifted)
                if self.options.cropped
                else pacing["hold"]
            )
        read = (
            read_seconds(stp["outcome"], self.cfg["captions"])
            if stp["outcome"] and self.options.captions
            else 0.0
        )
        dur = max(dur, pacing["after_cut"] + ease + read)
        shown = min(settled_t + (dur if hover else 1.5), end_t)
        self._add(settled_t, next_move or shown, dur, stp["id"], "hold")
        self.segments[-1]["read"] = round(read, 4)

    def _kept(self, sg: Segment) -> list[tuple[float, float, float]]:
        real_speed = sg["step"] in self.animated and sg["kind"] in PLAYED_BACK
        return cut_segment(
            (sg["src0"], sg["src1"]),
            self.forbidden,
            sg["dur"],
            self.options.slow if real_speed else None,
            self.floors[sg["step"]] if sg["kind"] == "modal" else 0.0,
        )
