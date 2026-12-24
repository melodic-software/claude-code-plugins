def seek_time(fi: int, fps: float) -> str:
    return f"{max(0.0, (fi - 0.5) / fps):.4f}"


def check_frame(raw: bytes, fi: int, fps: float, width: int, height: int) -> bytes:
    want = width * height * 3
    if len(raw) != want:
        raise ValueError(
            f"ffmpeg returned {len(raw)} bytes, not the {want} of one {width}x{height} rgb24 frame, "
            f"for frame {fi} at {fi / fps:.4f}s"
        )
    return raw
