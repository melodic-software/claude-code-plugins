"""Greedy line wrapping."""


def wrap(text, width):
    """Split text into lines no longer than width, breaking only at spaces.

    A single word longer than width gets a line of its own.
    """
    if width < 1:
        raise ValueError("width must be at least 1")
    lines = []
    current = ""
    for word in text.split():
        if not current:
            current = word
        elif len(current) + 1 + len(word) > width + 1:
            lines.append(current)
            current = word
        else:
            current = current + " " + word
    if current:
        lines.append(current)
    return lines


def fill(text, width):
    return "\n".join(wrap(text, width))


def indent(lines, prefix):
    return [prefix + line if line else line for line in lines]
