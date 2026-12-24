# GENERATED from lib/media-render/media_encode.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
import shlex
import subprocess
from dataclasses import dataclass
from pathlib import Path
from typing import Any


@dataclass(frozen=True)
class StillsOptions:
    profile: str = "reviewer-stills"
    audio: str | Path | None = None
    srt: str | Path | None = None
    ass: str | Path | None = None
    cwd: str | Path | None = None


_SOFT = ["-c:s", "mov_text", "-metadata:s:s:0", "language=eng"]
PROFILES: dict[str, dict[str, Any]] = {
    "reviewer-stills": {
        "fps": 30,
        "video": [
            "-c:v",
            "libx264",
            "-preset",
            "slow",
            "-crf",
            "18",
            "-tune",
            "stillimage",
            "-pix_fmt",
            "yuv420p",
            "-movflags",
            "+faststart",
        ],
        "audio": ["-c:a", "aac", "-b:a", "128k", "-ac", "1"],
        "subtitle": _SOFT,
    },
    "demo-video": {
        "video": [
            "-vf",
            "scale=out_color_matrix=bt709:out_range=tv:flags=lanczos+accurate_rnd"
            "+full_chroma_int+full_chroma_inp,format=yuv420p",
            "-c:v",
            "libx264",
            "-profile:v",
            "high",
            "-preset",
            "slower",
            "-crf",
            "16",
            "-x264-params",
            "colorprim=bt709:transfer=bt709:colormatrix=bt709:range=tv",
            "-colorspace",
            "bt709",
            "-color_primaries",
            "bt709",
            "-color_trc",
            "bt709",
            "-color_range",
            "tv",
            "-movflags",
            "+faststart",
        ],
        "audio": ["-c:a", "aac", "-b:a", "128k"],
    },
    "animation-mp4": {
        "video": ["-c:v", "libx264", "-pix_fmt", "yuv420p", "-crf", "16"]
    },
    "animation-webm": {
        "video": [
            "-c:v",
            "libvpx-vp9",
            "-pix_fmt",
            "yuv420p",
            "-crf",
            "30",
            "-b:v",
            "0",
        ]
    },
    "animation-gif": {
        "video": ["-vf", "split[a][b];[a]palettegen[p];[b][p]paletteuse"]
    },
    "pixel-art-webm": {"video": ["-c:v", "copy"], "audio": ["-c:a", "libopus"]},
}


class EncodeError(RuntimeError):
    pass


def _check(r, tool):
    if r.returncode:
        err = (
            r.stderr
            if isinstance(r.stderr, str)
            else r.stderr.decode("utf-8", "replace")
        )
        raise EncodeError(f"{tool} exited {r.returncode}: {err.strip()[-2000:]}")
    return r


def run(args, cwd=None, report=False, text=True, timeout=None):
    level = ["-hide_banner", "-nostats"] if report else ["-v", "error"]
    return _check(
        subprocess.run(  # noqa: S603  # false-positive: argument list, no shell; invokes ffmpeg with caller-supplied encode args
            ["ffmpeg", *level, "-y", *map(str, args)],  # noqa: S607  # outside-limit: only the user's PATH knows the folder of ffmpeg
            cwd=cwd,
            capture_output=True,
            text=text,
            timeout=timeout,
        ),
        "ffmpeg",
    )


def probe(args):
    return _check(
        subprocess.run(  # noqa: S603  # false-positive: argument list, no shell; invokes ffprobe with caller-supplied probe args
            ["ffprobe", "-v", "error", *map(str, args)],  # noqa: S607  # outside-limit: only the user's PATH knows the folder of ffprobe
            capture_output=True,
            text=True,
        ),
        "ffprobe",
    ).stdout


def assemble_audio(wav, segments, out):
    parts, chains = [], []
    for i, seg in enumerate(segments):
        if seg[0] == "narration":
            chains.append(
                f"[0:a]atrim={seg[1]}:{seg[2]},asetpts=PTS-STARTPTS,aresample=48000,"
                f"aformat=channel_layouts=mono[s{i}]"
            )
        else:
            chains.append(f"aevalsrc=0:s=48000:c=mono:d={seg[1]}[s{i}]")
        parts.append(f"[s{i}]")
    graph = ";".join(chains) + f";{''.join(parts)}concat=n={len(parts)}:v=0:a=1[a]"
    return run(
        ["-i", wav, "-filter_complex", graph, "-map", "[a]", "-c:a", "pcm_s16le", out]
    )


def concat_file(path):
    return "file '" + str(path).replace("'", "'\\''") + "'"


def concat_list(frames):
    lines = ["ffconcat version 1.0"]
    for png, seconds in frames:
        lines += [concat_file(Path(png).name), f"duration {seconds:.3f}"]
    lines.append(concat_file(Path(frames[-1][0]).name))
    return "\n".join(lines) + "\n"


def stills(
    frames: Any, out: Any, options: StillsOptions | None = None
) -> subprocess.CompletedProcess[Any]:
    opts = options or StillsOptions()
    audio, srt = opts.audio, opts.srt
    p = PROFILES[opts.profile]
    cwd = Path(opts.cwd or Path(frames[0][0]).parent)
    (cwd / "frames.ffconcat").write_text(concat_list(frames), encoding="utf-8")
    total, t, keys = sum(s for _, s in frames), 0.0, []
    for _, s in frames:
        keys.append(f"{t:.3f}")
        t += s
    vf = (
        f"fps={p['fps']}"
        + (f",ass={Path(opts.ass).name}" if opts.ass else "")
        + ",format=yuv420p"
    )
    args: list[Any] = ["-f", "concat", "-safe", "0", "-i", "frames.ffconcat"]
    maps = ["-map", "0:v:0"]
    if audio:
        args += ["-i", audio]
        maps += ["-map", f"{len(maps) // 2}:a:0"]
    if srt:
        args += ["-i", srt]
        maps += ["-map", f"{len(maps) // 2}:s:0"]
    args += [*maps, "-vf", vf, "-force_key_frames", ",".join(keys), *p["video"]]
    args += (
        (p["audio"] if audio else [])
        + (p["subtitle"] if srt else [])
        + ["-t", f"{total:.3f}", out]
    )
    return run(args, cwd=cwd)


def stitcher(command, inputs, out):
    argv = [part.replace("{out}", str(out)) for part in shlex.split(command)]
    if "{inputs}" in argv:
        k = argv.index("{inputs}")
        argv[k : k + 1] = [str(i) for i in inputs]
    r = subprocess.run(  # noqa: S603  # false-positive: argument list, no shell; user-configured stitcher command split via shlex
        argv, cwd=Path(out).parent, capture_output=True, text=True
    )
    return _check(r, f"stitcher {argv[0]}")


def mix(video, clips, out, seconds, profile="demo-video"):
    p = PROFILES[profile]
    inputs, chains = ["-i", video], []
    for i, clip in enumerate(clips):
        inputs += ["-i", clip["file"]]
        chains.append(
            f"[{i + 1}:a]atrim=start={clip.get('trim', 0)}:duration={clip['duration']},asetpts=PTS-STARTPTS,"
            f"aresample=48000,adelay={round(clip['start'] * 1000)}:all=1[a{i}]"
        )
    graph = (
        ";".join(chains)
        + ";"
        + "".join(f"[a{i}]" for i in range(len(clips)))
        + f"amix=inputs={len(clips)}:normalize=0:dropout_transition=0,apad[mixed]"
    )
    return run(
        [
            *inputs,
            "-filter_complex",
            graph,
            "-map",
            "0:v",
            "-map",
            "[mixed]",
            "-c:v",
            "copy",
            *p["audio"],
            "-t",
            f"{seconds:.3f}",
            "-movflags",
            "+faststart",
            out,
        ]
    )
