#!/usr/bin/env python3
"""Render a small MML score to a mono WAV with a chip preset.

  mml.py --chip gameboy --out loop.wav "t120 o4 l4 c d e f"
  mml.py --chip nes --score tune.mml --out tune.wav

Channels are separated by |. Notes are a-g and r (rest) and n (noise).
Accidentals are # + -. Length is the denominator (4 = quarter); a dot multiplies
by 1.5. t sets tempo, o sets octave, l sets the default length, v sets volume
1-15, @0 is the chip bass wave, @1-@4 are pulse duties 12.5, 25, 50, 75.
< and > move the octave. [ ... ]N repeats.
"""

import argparse
import sys
from pathlib import Path
from typing import Any

sys.path.insert(0, str(Path(__file__).parent))
import presets
import tone
import wav

SEMITONE = {"c": 0, "d": 2, "e": 4, "f": 5, "g": 7, "a": 9, "b": 11}
SETTINGS = {"t": "tempo", "o": "octave", "l": "length", "v": "volume", "@": "program"}


def _number(text: str, index: int) -> tuple[float | None, int]:
    end = index
    while end < len(text) and text[end].isdigit():
        end += 1
    if end == index:
        return None, index
    return float(text[index:end]), end


def _seconds(tempo: float, length: float, dotted: bool) -> float:
    span = (60 / tempo) * (4 / length)
    return span * 1.5 if dotted else span


def _hz(octave: int, name: str, accidental: int) -> float:
    midi = 12 * (octave + 1) + SEMITONE[name] + accidental
    return 440 * 2 ** ((midi - 69) / 12)


def _voice(program: int, chip: dict[str, Any]) -> tuple[str, float]:
    if program == 0:
        return chip["bass_wave"], 0.5
    return "pulse", chip["duties"][min(program, len(chip["duties"])) - 1]


def _parse_setting(text: str, index: int, char: str, state: dict[str, Any]) -> int:
    value, index = _number(text, index + 1)
    if value is None:
        raise ValueError(f"missing number after {char}")
    if char in "tl" and value <= 0:
        raise ValueError(f"{char} must be greater than zero")
    state[SETTINGS[char]] = int(value) if char in "o@" else value
    return index


def _parse_note(
    text: str,
    index: int,
    char: str,
    state: dict[str, Any],
    chip: dict[str, Any],
) -> tuple[dict[str, Any], int]:
    index += 1
    accidental = 0
    if char in SEMITONE and index < len(text) and text[index] in "#+-":
        accidental = 1 if text[index] in "#+" else -1
        index += 1
    length, index = _number(text, index)
    if length is None:
        length = state["length"]
    elif length <= 0:
        raise ValueError("note length must be greater than zero")
    dotted = index < len(text) and text[index] == "."
    if dotted:
        index += 1
    seconds = _seconds(state["tempo"], length, dotted)
    if char == "n":
        wave, duty, hz = "noise", 0.5, _hz(state["octave"], "c", 0)
    elif char == "r":
        wave, duty, hz = "pulse", 0.5, None
    else:
        wave, duty = _voice(state["program"], chip)
        hz = _hz(state["octave"], char, accidental)
    note: dict[str, Any] = {
        "hz": hz,
        "seconds": seconds,
        "wave": wave,
        "duty": duty,
        "volume": max(0.0, min(15.0, state["volume"])) / 15 * 0.8,
    }
    return note, index


def _parse_sequence(
    text: str,
    index: int,
    state: dict[str, Any],
    chip: dict[str, Any],
    notes: list[dict[str, Any]],
) -> int:
    while index < len(text):
        char = text[index]
        if char.isspace():
            index += 1
        elif char == "]":
            return index
        elif char == "[":
            start = len(notes)
            index = _parse_sequence(text, index + 1, state, chip, notes)
            if index >= len(text) or text[index] != "]":
                raise ValueError("unclosed [ repeat")
            count, index = _number(text, index + 1)
            if count is not None and count < 1:
                raise ValueError("repeat count must be at least 1")
            notes[start:] = notes[start:] * (2 if count is None else int(count))
        elif char in SETTINGS:
            index = _parse_setting(text, index, char, state)
        elif char == "<":
            state["octave"] = max(0, state["octave"] - 1)
            index += 1
        elif char == ">":
            state["octave"] = min(8, state["octave"] + 1)
            index += 1
        elif char in SEMITONE or char in "rn":
            note, index = _parse_note(text, index, char, state, chip)
            notes.append(note)
        else:
            raise ValueError(f"unexpected {char!r} in score")
    return index


def _parse_channel(text: str, chip: dict[str, Any]) -> list[dict[str, Any]]:
    state: dict[str, Any] = {
        "tempo": 120.0,
        "octave": 4,
        "length": 4.0,
        "volume": 10.0,
        "program": 2,
    }
    notes: list[dict[str, Any]] = []
    end = _parse_sequence(text, 0, state, chip, notes)
    if end < len(text):
        raise ValueError("unmatched ] in score")
    return notes


def render_mml(score: str, chip_name: str, rate: int = 22050) -> list[float]:
    if chip_name not in presets.CHIPS:
        known = ", ".join(sorted(presets.CHIPS))
        raise ValueError(f"unknown chip {chip_name!r}; choose {known}")
    chip = presets.CHIPS[chip_name]
    parts = [part.strip() for part in score.replace("\n", " ").split("|")]
    parts = [part for part in parts if part]
    if not parts:
        raise ValueError("score is empty")
    if len(parts) > chip["channels"]:
        raise ValueError(
            f"{chip_name} allows {chip['channels']} channels, score has {len(parts)}"
        )
    channels = [_parse_channel(part, chip) for part in parts]
    noise_parts = sum(
        1 for notes in channels if any(note["wave"] == "noise" for note in notes)
    )
    if noise_parts > chip["noise_channels"]:
        raise ValueError(f"{chip_name} allows {chip['noise_channels']} noise channel")
    rendered = [_render_notes(notes, rate) for notes in channels]
    length = max(len(buffer) for buffer in rendered)
    scale = 1 / len(rendered)
    mixed = []
    for index in range(length):
        sample = 0.0
        for buffer in rendered:
            if index < len(buffer):
                sample += buffer[index]
        mixed.append(max(-1.0, min(1.0, sample * scale)))
    return mixed


def _render_note(note: dict[str, Any], rate: int, noise: tone.Noise) -> list[float]:
    count = round(note["seconds"] * rate)
    if note["hz"] is None:
        return [0.0] * count
    samples: list[float] = []
    phase = 0.0
    held = 0.0
    hold_for = 0
    for index in range(count):
        env = 1 - 0.55 * (index / max(1, count - 1))
        if note["wave"] == "noise":
            hold_for -= 1
            if hold_for <= 0:
                held = noise.sample()
                hold_for = max(1, int(rate / note["hz"]))
            sample = held
        else:
            phase = (phase + note["hz"] / rate) % 1
            sample = tone.oscillate(note["wave"], phase, note["duty"])
        samples.append(sample * env * note["volume"])
    return samples


def _render_notes(notes: list[dict[str, Any]], rate: int) -> list[float]:
    samples: list[float] = []
    noise = tone.Noise(seed=len(notes) + 3)
    tones: dict[tuple[Any, ...], list[float]] = {}
    for note in notes:
        if note["wave"] == "noise":
            samples.extend(_render_note(note, rate, noise))
            continue
        key = tuple(note.values())
        if key not in tones:
            tones[key] = _render_note(note, rate, noise)
        samples.extend(tones[key])
    return samples


def main(argv=None):
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--chip", default="gameboy", choices=sorted(presets.CHIPS))
    parser.add_argument("--score", help="path to an MML file")
    parser.add_argument("--out", required=True)
    parser.add_argument("--rate", type=int, default=22050)
    parser.add_argument("text", nargs="?", help="MML text when --score is omitted")
    args = parser.parse_args(argv)
    if bool(args.score) == bool(args.text):
        print(
            "mml.py: pass a score file or one quoted score, not both", file=sys.stderr
        )
        return 2
    if args.rate < 1:
        print("mml.py: --rate must be at least 1", file=sys.stderr)
        return 2
    try:
        score = (
            Path(args.score).read_text(encoding="utf-8") if args.score else args.text
        )
        samples = render_mml(score.lower(), args.chip, args.rate)
    except (OSError, ValueError) as exc:
        print(f"mml.py: {exc}", file=sys.stderr)
        return 1
    seconds = wav.write_wav(args.out, samples, args.rate)
    print(f"{args.out} ({seconds:.3f}s, {args.chip})")
    return 0


if __name__ == "__main__":
    sys.exit(main())
