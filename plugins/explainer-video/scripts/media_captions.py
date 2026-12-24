# GENERATED from lib/media-render/media_captions.py by scripts/sync-shared-copies.sh. Do not edit this copy:
# edit the canonical source, then rerun the script.
import math

SENTENCE_END = set(".!?…")
CLOSERS = "\"'\u2019”)]}»"
MARGIN_V = 0.13
TWO_LINE_BOX = 2.4


def _sentences(run):
    out, current = [], []
    for w in run:
        current.append(w)
        if set(w["word"].rstrip(CLOSERS)[-1:]) & SENTENCE_END:
            out.append(current)
            current = []
    return [*out, current] if current else out


def _balanced(sentence, limit):
    k = math.ceil(len(sentence) / limit)
    size, extra = divmod(len(sentence), k)
    runs, at = [], 0
    for i in range(k):
        n = size + (i < extra)
        runs.append(sentence[at : at + n])
        at += n
    return runs


def cue_runs(words, max_words):
    return [r for s in _sentences(words) for r in _balanced(s, max_words)]


def captions(record, beats, max_words, min_seconds, seconds_per_word):
    words = record["words"]
    beat_runs = [
        cue_runs(words[first : first + count], max_words) for first, count in beats
    ]
    starts = [b[0][0]["start"] for b in beat_runs if b] + [record["duration"]]
    for j, runs in enumerate(beat_runs):
        i = 0
        while i < len(runs):
            window = (
                runs[i + 1][0]["start"] if i + 1 < len(runs) else starts[j + 1]
            ) - runs[i][0]["start"]
            if window < min_seconds:
                if i > 0 and len(runs[i - 1]) + len(runs[i]) <= max_words:
                    runs[i - 1 : i + 1] = [runs[i - 1] + runs[i]]
                    i -= 1
                    continue
                if i + 1 < len(runs) and len(runs[i]) + len(runs[i + 1]) <= max_words:
                    runs[i : i + 2] = [runs[i] + runs[i + 1]]
                    continue
            i += 1
    runs = [r for b in beat_runs for r in b]
    cues = []
    for i, r in enumerate(runs):
        next_start = (
            runs[i + 1][0]["start"] if i + 1 < len(runs) else record["duration"]
        )
        end = min(
            max(
                r[-1]["end"],
                r[0]["start"] + max(min_seconds, seconds_per_word * len(r)),
            ),
            next_start,
        )
        cues.append((r[0]["start"], round(end, 3), " ".join(w["word"] for w in r)))
    return cues


def caption_findings(cues, min_seconds, seconds_per_word):
    defects, flags = [], []
    for i, (a, b, text) in enumerate(cues, 1):
        n = len(text.split())
        if b - a < min_seconds - 1e-6:
            defects.append(
                f"caption {i} {text!r} is on screen {b - a:.2f} s, under the {min_seconds} s minimum: "
                "give it a longer pause after it in script.txt, or join it to the sentence beside it"
            )
        elif b - a < seconds_per_word * n - 1e-6:
            flags.append(
                f"caption {i} {text!r}: {n} words in {b - a:.2f} s, {(b - a) / n:.2f} s a word, under "
                f"{seconds_per_word} s a word"
            )
    return defects, flags


def srt(cues):
    def stamp(t):
        ms = round(t * 1000)
        return f"{ms // 3600000:02d}:{ms // 60000 % 60:02d}:{ms // 1000 % 60:02d},{ms % 1000:03d}"

    return "".join(
        f"{i}\n{stamp(a)} --> {stamp(b)}\n{text}\n\n"
        for i, (a, b, text) in enumerate(cues, 1)
    )


def _ass_text(text):
    return text.replace("\\", "\\\u2060").replace("{", "\\{").replace("}", "\\}")


def ass(cues, width, height, band, font="DejaVu Sans"):
    if band <= MARGIN_V:
        raise ValueError(
            f"caption band {band} leaves no room above the {MARGIN_V} control-bar margin"
        )

    def stamp(t):
        cs = round(t * 100)
        return (
            f"{cs // 360000}:{cs // 6000 % 60:02d}:{cs // 100 % 60:02d}.{cs % 100:02d}"
        )

    size, margin_v = (
        round(height * (band - MARGIN_V) / TWO_LINE_BOX),
        round(height * MARGIN_V),
    )
    head = (
        "[Script Info]\nScriptType: v4.00+\nWrapStyle: 0\nScaledBorderAndShadow: yes\n"
        f"PlayResX: {width}\nPlayResY: {height}\n\n[V4+ Styles]\n"
        # ASS field names, spelled as the format defines them.
        "Format: Name, Fontname, Fontsize, PrimaryColour, SecondaryColour, OutlineColour, BackColour, Bold, "  # spellchecker:disable-line
        "Italic, Underline, StrikeOut, ScaleX, ScaleY, Spacing, Angle, BorderStyle, Outline, Shadow, Alignment, "
        "MarginL, MarginR, MarginV, Encoding\n"
        f"Style: Default,{font},{size},&H00FFFFFF,&H00FFFFFF,&H00000000,&H80000000,0,0,0,0,100,100,0,0,3,"
        f"{round(size * 0.25)},0,2,{round(width * 0.08)},{round(width * 0.08)},{margin_v},1\n\n"
        "[Events]\nFormat: Layer, Start, End, Style, Name, MarginL, MarginR, MarginV, Effect, Text\n"
    )
    return head + "".join(
        f"Dialogue: 0,{stamp(a)},{stamp(b)},Default,,0,0,0,,{_ass_text(t)}\n"
        for a, b, t in cues
    )
