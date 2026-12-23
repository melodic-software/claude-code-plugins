"""Places the planned segments on the output clock, with the caption spans and narration that depend on it."""

import json
import math
from pathlib import Path
from typing import Any

from demo_common import clip_duration
from edl_segments import Segment
from edl_steps import Step

Clip = tuple[str, float, float]

FIT_ROUNDS = 40


def load_clip(audio_dir: str, name: str) -> Clip | None:
    """(file, trim, duration) for a narration clip, or None. With words.json the leading silence
    before the first word is trimmed (Kokoro pads each clip) and the clip ends after the last word."""
    d = Path(audio_dir)
    f = d / name / "narration.wav"
    if f.exists():
        total = clip_duration(f)
        words_file = f.with_name("words.json")
        if words_file.exists():
            words: list[dict[str, float]] = (
                json.loads(words_file.read_text()).get("words") or []
            )
            if words:
                trim = max(0.0, words[0]["start"] - 0.05)
                end = min(total, words[-1]["end"] + 0.15)
                return str(f.resolve()), round(trim, 3), round(end - trim, 3)
        return str(f.resolve()), 0.0, round(total, 3)
    for ext in (".wav", ".m4a", ".mp3"):
        f = d / f"{name}{ext}"
        if f.exists():
            return str(f.resolve()), 0.0, round(clip_duration(f), 3)
    return None


def load_clips(audio_dir: str, steps: list[Step]) -> dict[tuple[str, str], Clip]:
    """Every narration clip the steps have, by (step, kind)."""
    clips: dict[tuple[str, str], Clip] = {}
    for stp in steps:
        s = stp["id"]
        for kind, name in (
            ("step", s),
            ("outcome", f"{s}.outcome"),
            ("results", f"{s}.results"),
        ):
            clip = load_clip(audio_dir, name)
            if clip:
                clips[s, kind] = clip
    return clips


def source_in(sg: Segment, t_out: float) -> float:
    """Source time `sg` shows at output time `t_out`, held at the segment's ends outside it."""
    u = min(max((t_out - sg["out0"]) / max(sg["out1"] - sg["out0"], 1e-9), 0.0), 1.0)
    return sg["src0"] + (sg["src1"] - sg["src0"]) * u


class OutputTimeline:
    """Output times for the segments. Change a segment's `dur` and call retime() to move the rest."""

    def __init__(
        self,
        segments: list[Segment],
        steps: list[Step],
        cfg: dict[str, Any],
        *,
        title: bool,
    ) -> None:
        self.segments, self.steps, self.cfg, self.title = segments, steps, cfg, title
        self.total = 0.0
        self.retime()

    def retime(self) -> None:
        """Sets every segment's out0 and out1. A segment before a stepped one is extended to the next output
        frame, so its out1 - out0 can be up to a frame longer than its `dur`; `dur` stays the planned length,
        because the extension changes whenever an earlier segment grows."""
        pacing, fps = self.cfg["pacing"], self.cfg["output"]["fps"]
        segments = self.segments
        o = pacing["title"] if self.title else 0.0
        for j, sg in enumerate(segments):
            sg["out0"] = round(o, 4)
            o += sg["dur"]
            if j + 1 < len(segments) and segments[j + 1]["kind"] == "stepped":
                o = math.ceil(o * fps - 1e-6) / fps
            sg["out1"] = round(o, 4)
            jump = j > 0 and abs(sg["src0"] - segments[j - 1]["src1"]) > 1e-3
            sg["transition_in"] = {"type": "cut"} if jump else None
        if self.title:
            segments[0]["transition_in"] = {
                "type": "dip",
                "duration": pacing["title_dip"],
                "from": "title",
            }
        self.total = o

    def seg_idx(self, step: str, kind: str) -> list[int]:
        return [
            j
            for j, sg in enumerate(self.segments)
            if sg["step"] == step and sg["kind"] == kind
        ]

    def step_start(self, k: int) -> float:
        first = self.seg_idx(self.steps[k]["id"], "move")[0] if k else 0
        return self.segments[first]["out0"]

    def hold_seg(self, k: int) -> Segment:
        return self.segments[self.seg_idx(self.steps[k]["id"], "hold")[0]]

    def out_of(self, t: float) -> float:
        """Output time of source time `t`; ValueError when no segment shows it."""
        for sg in self.segments:
            if sg["src0"] <= t <= sg["src1"]:
                return sg["out0"] + (sg["out1"] - sg["out0"]) * (t - sg["src0"]) / max(
                    sg["src1"] - sg["src0"], 1e-9
                )
        raise ValueError(t)

    def src_of(self, t_out: float) -> float:
        """Source time shown at output time `t_out`."""
        sg = next((s for s in self.segments if t_out < s["out1"]), self.segments[-1])
        return source_in(sg, t_out)

    def caption_spans(self) -> list[dict[str, Any]]:
        caps: list[dict[str, Any]] = []
        last = len(self.steps) - 1
        for k, stp in enumerate(self.steps):
            nxt = self.step_start(k + 1) if k < last else self.total
            hold = self.hold_seg(k)
            end = hold["out0"] if stp["navigates"] or stp["outcome"] else nxt
            caps.append(
                {
                    "step": stp["id"],
                    "kind": "step",
                    "badge": str(k + 1),
                    "text": stp["caption"],
                    "span": [round(self.step_start(k), 4), round(end, 4)],
                }
            )
            if stp["outcome"]:
                after = self.cfg["pacing"]["after_cut"] + stp["land_ease"]
                caps.append(
                    {
                        "step": stp["id"],
                        "kind": "outcome",
                        "badge": "check",
                        "text": stp["outcome"],
                        "span": [round(hold["out0"] + after, 4), round(nxt, 4)],
                        "hold_through_end": k == last,
                    }
                )
        return caps

    def _place_clips(
        self, clips: dict[tuple[str, str], Clip], captions: list[dict[str, Any]]
    ) -> list[dict[str, Any]]:
        """Each clip at its caption, or after the clip before it."""
        narration = self.cfg["narration"]
        audio: list[dict[str, Any]] = []
        prev_end: float | None = None
        for ci, c in enumerate(captions):
            lines = [(c["kind"], c["span"][0] + narration["caption_lead"])]
            if c["kind"] == "step":
                rs = self.seg_idx(c["step"], "results")
                if rs:
                    lines.append(("results", self.segments[rs[0]]["out0"]))
            for kind, earliest in lines:
                clip = clips.get((c["step"], kind))
                if not clip:
                    continue
                f, trim, d = clip
                t0 = (
                    earliest
                    if prev_end is None
                    else max(earliest, prev_end + narration["gap"])
                )
                audio.append(
                    {
                        "caption": ci,
                        "step": c["step"],
                        "kind": kind,
                        "file": f,
                        "trim": trim,
                        "start": round(t0, 4),
                        "duration": d,
                        "end": round(t0 + d, 4),
                    }
                )
                prev_end = t0 + d
        return audio

    def _stretch(self, audio: list[dict[str, Any]]) -> bool:
        """Lengthens the first step whose clips run past it; False when every clip fits."""
        narration = self.cfg["narration"]
        for k, stp in enumerate(self.steps):
            mine = [x for x in audio if x["step"] == stp["id"]]
            if not mine:
                continue
            own = [x for x in mine if x["kind"] != "outcome"]
            if (stp["navigates"] or stp["outcome"]) and own:
                limit = self.hold_seg(k)["out0"] - narration["pad"]
                need = max(x["end"] for x in own) - limit
                if need > 1e-3:
                    s = stp["id"]
                    grow = self.seg_idx(s, "results") or self.seg_idx(s, "move")
                    self.segments[grow[0]]["dur"] += need
                    return True
            limit = (
                self.total - narration["end_pad"]
                if k + 1 == len(self.steps)
                else self.step_start(k + 1) - narration["pad"]
            )
            need = max(x["end"] for x in mine) - limit
            if need > 1e-3:
                self.hold_seg(k)["dur"] += need
                return True
        return False

    def fit_narration(
        self, clips: dict[tuple[str, str], Clip]
    ) -> tuple[list[dict[str, Any]], list[dict[str, Any]]]:
        """(captions, audio) once every step is long enough for its clips."""
        captions: list[dict[str, Any]] = []
        audio: list[dict[str, Any]] = []
        for _ in range(FIT_ROUNDS):
            self.retime()
            captions = self.caption_spans()
            audio = self._place_clips(clips, captions)
            if not self._stretch(audio):
                break
        first_clip: dict[int, dict[str, Any]] = {}
        for x in audio:
            first_clip.setdefault(x["caption"], x)
        lead = self.cfg["narration"]["caption_lead"]
        for ci, x in first_clip.items():
            span = captions[ci]["span"]
            span[0] = round(min(max(span[0], x["start"] - lead), span[1]), 4)
        self.segments[:] = [sg for sg in self.segments if sg["dur"] > 1e-6]
        self.retime()
        return captions, audio
