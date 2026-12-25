"""Read each evidence capture's text with OCR and leak-scan it before the comment posts.

  python3 evidence-ocr.py [--mpdecimate-hi <n>] [--mask-stdin] <capture>...

The step that runs this is ../reference/evidence.md step 5. An image, or each frame ffmpeg's
mpdecimate keeps from a video or GIF, is upscaled and read by tesseract twice: as captured and
inverted, so dark-theme text also reaches tesseract as dark text on a light background. The text
goes through the evidence step's leak scan: the credential pattern, and with --mask-stdin the mask
values read from stdin, one per line, held in memory only. A hit names its capture and kind, never
the matched text. Everything runs on this machine; no image leaves it.

mpdecimate, not scene detection, picks the frames because a token changes only a few blocks, which
barely move a whole-frame score. Its hi is 256, below ffmpeg's default of 64*12, because that
default dropped dim text in a synthetic recording; no value has been measured on real recordings.

Exit: 0 every capture read and scanned clean, with the image and pass counts and the seconds taken;
1 ffmpeg or tesseract failed on a capture; 2 usage; 5 the leak scan found something; 6 a capture
yielded no text; 7 tesseract or ffmpeg is not installed.
A refusal writes one `evidence-ocr: refused <code>: <detail>` line to stderr.
"""

from __future__ import annotations

import argparse
import math
import re
import shutil
import subprocess
import sys
import tempfile
import time
from collections import Counter
from itertools import pairwise
from pathlib import Path

DEFAULT_HI = 256
MAX_HI = 9999
MOVING = {".mp4", ".mov", ".webm", ".gif"}
STILL = {".png", ".jpg", ".jpeg", ".webp"}
UPSCALE = "scale=iw*2:ih*2:flags=lanczos,format=gray"
BOX_DRAWING = re.compile("[─-╿]")
LINE_WRAP = re.compile(r"\s*\n\s*")
CREDENTIAL_NAME = r"(?:token|secret|password|apikey|api_key)\w*[\"']?"
SECRET_STRICT = re.compile(CREDENTIAL_NAME + r"[=:][\"']?[^\s*•]{8,}", re.I)
SECRET_LOOSE = re.compile(
    CREDENTIAL_NAME + r"[ \t]*[=:][ \t]*[\"']?(?=[^\s*•]*\d)[^\s*•]{8,}", re.I
)
CREDENTIAL = (
    ("email address", re.compile(r"[\w.+-]+@[\w-]+(?:\.[\w-]+)+")),
    ("bearer token", re.compile(r"\bbearer[ \t]+\S{8,}", re.I)),
    ("private key", re.compile(r"-----BEGIN.*?PRIVATE ?KEY-----", re.I)),
)
BEARER_NEXT_LINE = re.compile(r"\bbearer[ \t]*\n\s*(\S+)", re.I)
RFC6750_TOKEN = re.compile(r"^[A-Za-z0-9._~+/-]+=*$")
JWT_TOKEN = re.compile(r"^eyJ[A-Za-z0-9_-]{6,}\.[A-Za-z0-9_-]{6,}\.[A-Za-z0-9_-]*$")
UUID_TOKEN = re.compile(
    r"^[0-9a-f]{8}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{4}-[0-9a-f]{12}$", re.I
)
HEX_TOKEN = re.compile(r"^(?:[0-9a-f]{16,}|[0-9A-F]{16,})$")
WORD_CHUNK = re.compile(r"[A-Z](?=[a-z]*[aeiouy])[a-z]{2,}|(?=[a-z]*[aeiouy])[a-z]{3,}")
LEADING_DELIMS = "\"'([{"
TRAILING_DELIMS = "\"',;)]},"


class RefusalError(Exception):
    def __init__(self, exit_code: int, code: str, detail: str):
        super().__init__(detail)
        self.exit_code, self.code, self.detail = exit_code, code, detail


def _char_class(ch: str) -> int:
    if ch.isupper():
        return 1
    if ch.islower():
        return 2
    if ch.isdigit():
        return 3
    return 0


def _non_word_transitions(text: str) -> int:
    classes = [_char_class(ch) for ch in text]
    n = len(classes)
    count = 0
    for i in range(n - 1):
        a, b = classes[i], classes[i + 1]
        if not a or not b or a == b:
            continue
        if a == 1 and b == 2 and i + 2 < n and classes[i + 2] == 2:
            continue
        if (
            a == 2
            and b == 1
            and i + 3 < n
            and classes[i + 2] == 2
            and classes[i + 3] == 2
        ):
            continue
        count += 1
    return count


def _shannon_entropy(text: str) -> float:
    counts = Counter(text)
    total = len(text)
    return -sum((c / total) * math.log2(c / total) for c in counts.values())


def _is_mixed_case_token(
    core: str, *, padded: bool, has_digit: bool, word_ratio: float
) -> bool:
    transitions = _non_word_transitions(core)
    if padded and transitions >= 3:
        return True
    if has_digit and transitions >= 4 and word_ratio < 0.6:
        return True
    if len(core) >= 16 and transitions >= 5 and word_ratio < 0.6:
        return _shannon_entropy(core) >= 3.5
    return len(core) >= 32 and word_ratio < 0.5 and _shannon_entropy(core) >= 4.2


def _is_single_case_token(core: str, *, word_ratio: float) -> bool:
    ld_transitions = sum(
        (a.isalpha() and b.isdigit()) or (a.isdigit() and b.isalpha())
        for a, b in pairwise(core)
    )
    if ld_transitions >= 5 and word_ratio < 0.55:
        return True
    if len(core) < 24:
        return False
    entropy = _shannon_entropy(core)
    return entropy >= 4.2 or (word_ratio < 0.5 and entropy >= 3.8)


def looks_like_bearer_token(raw: str) -> bool:
    word = raw.lstrip(LEADING_DELIMS).rstrip(TRAILING_DELIMS)
    if not word or word.startswith("/") or not RFC6750_TOKEN.match(word):
        return False
    core = word.rstrip("=")
    if len(core) < 12:
        return False
    if JWT_TOKEN.match(core) or UUID_TOKEN.match(core):
        return True
    has_upper = any(c.isupper() for c in core)
    has_lower = any(c.islower() for c in core)
    has_digit = any(c.isdigit() for c in core)
    if HEX_TOKEN.match(core) and has_digit and (has_upper or has_lower):
        return True
    word_ratio = sum(len(m.group(0)) for m in WORD_CHUNK.finditer(core)) / len(core)
    if has_upper and has_lower:
        return _is_mixed_case_token(
            core,
            padded=word.endswith("="),
            has_digit=has_digit,
            word_ratio=word_ratio,
        )
    if has_digit and (has_upper or has_lower):
        return _is_single_case_token(core, word_ratio=word_ratio)
    return False


def squeeze(text: str) -> str:
    return re.sub(r"[\s|]", "", text).lower()


def findings(text: str, masks: list[str]) -> list[str]:
    flat = BOX_DRAWING.sub("", text)
    joined = LINE_WRAP.sub("", flat)
    views = (flat, joined)
    kinds = {kind for kind, shape in CREDENTIAL for view in views if shape.search(view)}
    if any(
        looks_like_bearer_token(match.group(1))
        for match in BEARER_NEXT_LINE.finditer(flat)
    ):
        kinds.add("bearer token")
    if SECRET_STRICT.search(flat) or any(SECRET_LOOSE.search(view) for view in views):
        kinds.add("secret assignment")
    squeezed = squeeze(flat)
    if any(mask in squeezed for mask in masks):
        kinds.add("mask value")
    return sorted(kinds)


def tool(name: str) -> str:
    found = shutil.which(name)
    if not found:
        raise RefusalError(
            7,
            name,
            f"{name} is not installed, so the captures' text cannot be read and scanned;"
            " nothing was posted",
        )
    return found


def run(command: list[str], what: str) -> str:
    name = Path(command[0]).name
    try:
        done = subprocess.run(  # noqa: S603  # false-positive: no shell, and only this file names the program, https://docs.astral.sh/ruff/rules/subprocess-without-shell-equals-true/
            command,
            capture_output=True,
            encoding="utf-8",
            errors="replace",
            timeout=600,
        )
    except (OSError, subprocess.TimeoutExpired) as exc:
        raise RefusalError(
            1, "tool", f"{name} did not run on {what} ({type(exc).__name__})"
        ) from None
    if done.returncode != 0:
        raise RefusalError(1, "tool", f"{name} exited {done.returncode} on {what}")
    return done.stdout


def run_ffmpeg(
    ffmpeg: str, source: Path, filters: str, output: list[str], what: str
) -> None:
    command = [ffmpeg, "-v", "error", "-y", "-i", str(source), "-vf", filters]
    run([*command, *output], what)


def frames(ffmpeg: str, capture: Path, into: Path, hi: int) -> list[Path]:
    output = ["-fps_mode", "vfr", str(into / "frame-%06d.png")]
    run_ffmpeg(ffmpeg, capture, f"mpdecimate=hi={hi}", output, capture.name)
    return sorted(into.glob("frame-*.png"))


def read_text(
    ffmpeg: str, tesseract: str, image: Path, into: Path, what: str
) -> list[str]:
    texts = []
    for name, chain in (("plain", UPSCALE), ("inverted", f"{UPSCALE},negate")):
        variant = str(into / f"{image.stem}-{name}.png")
        output = ["-frames:v", "1", "-update", "1", variant]
        run_ffmpeg(ffmpeg, image, chain, output, what)
        texts.append(run([tesseract, variant, "stdout", "--psm", "11"], what))
    return texts


def scan(captures: list[Path], hi: int, masks: list[str]) -> str:
    tesseract, ffmpeg = tool("tesseract"), tool("ffmpeg")
    started = time.monotonic()
    hits, empty, images_read, passes = [], [], 0, 0
    with tempfile.TemporaryDirectory(prefix="evidence-ocr-") as tmp:
        for index, capture in enumerate(captures, 1):
            into = Path(tmp) / str(index)
            into.mkdir()
            moving = capture.suffix.lower() in MOVING
            images = frames(ffmpeg, capture, into, hi) if moving else [capture]
            texts = [
                text
                for image in images
                for text in read_text(ffmpeg, tesseract, image, into, capture.name)
            ]
            images_read, passes = images_read + len(images), passes + len(texts)
            if not any(text.strip() for text in texts):
                empty.append(capture.name)
            kinds = {kind for text in texts for kind in findings(text, masks)}
            hits += [f"{capture.name}: {kind}" for kind in sorted(kinds)]
    if hits:
        raise RefusalError(5, "scan", "; ".join(hits))
    if empty:
        raise RefusalError(
            6,
            "no-text",
            f"OCR read no text from {', '.join(empty)}, so it cannot be scanned",
        )
    seconds = time.monotonic() - started
    return (
        f"evidence-ocr: clean: {len(captures)} captures, {images_read} images,"
        f" {passes} OCR passes in {seconds:.1f}s"
    )


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(
        prog="evidence-ocr.py", description=(__doc__ or "").split("\n\n")[0]
    )
    parser.add_argument("--mpdecimate-hi", type=int, default=DEFAULT_HI)
    parser.add_argument("--mask-stdin", action="store_true")
    parser.add_argument("captures", nargs="+")
    a = parser.parse_args(argv)
    try:
        if not 1 <= a.mpdecimate_hi <= MAX_HI:
            raise RefusalError(
                2, "usage", f"--mpdecimate-hi must be a whole number from 1 to {MAX_HI}"
            )
        captures = [Path(c).resolve() for c in a.captures]
        for capture in captures:
            if not capture.is_file() or capture.suffix.lower() not in MOVING | STILL:
                raise RefusalError(
                    2, "usage", f"{capture.name} is not an image or video file"
                )
        masks = []
        if a.mask_stdin:
            masks = [m for m in map(squeeze, sys.stdin.read().splitlines()) if m]
        print(scan(captures, a.mpdecimate_hi, masks))
        return 0
    except RefusalError as refusal:
        print(
            f"evidence-ocr: refused {refusal.code}: {refusal.detail}", file=sys.stderr
        )
        return refusal.exit_code


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
