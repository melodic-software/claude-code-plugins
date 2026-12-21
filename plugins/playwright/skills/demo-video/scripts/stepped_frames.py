"""Evenness test for a step recorded frame by frame (demo.animate), standard library only so the tests exercise it
where numpy, Pillow and ffmpeg are absent.

The test is on time, never on distance: an eased animation moves unevenly by design, but its frames must still be
1 / fps apart, with none shown twice while the animation moved on.
"""

import itertools
from collections.abc import Mapping, Sequence


def uneven_frames(
    shown: Sequence[float],
    progress: Mapping[float, object],
    fps: float,
    tolerance: float = 2e-3,
) -> list[tuple[int, str]]:
    """[(index, reason)] for each output frame that breaks the even playback of a stepped step. `shown` is the
    capture time behind each output frame in order; `progress` maps a capture time to the animations' sampled
    progress there."""
    times = sorted(progress)
    after = dict(itertools.pairwise(times))
    bad: list[tuple[int, str]] = []
    for i in range(1, len(shown)):
        a, b = shown[i - 1], shown[i]
        if a == b:
            if a in after and progress[after[a]] != progress[a]:
                bad.append(
                    (i, "repeats the previous frame while the animation moves on")
                )
        elif abs(b - a - 1 / fps) > tolerance:
            bad.append(
                (
                    i,
                    f"is {b - a:.4f}s of page time after the previous frame, not 1/{fps}s",
                )
            )
    return bad
