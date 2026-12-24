import itertools
from collections.abc import Mapping, Sequence


def uneven_frames(
    shown: Sequence[float],
    progress: Mapping[float, object],
    fps: float,
    tolerance: float = 2e-3,
) -> list[tuple[int, str]]:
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
