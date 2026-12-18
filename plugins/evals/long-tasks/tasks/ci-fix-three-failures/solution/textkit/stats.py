"""Summary statistics over word counts."""


def mean(values):
    if not values:
        raise ValueError("mean of no values")
    return sum(values) / len(values)


def median(values):
    if not values:
        raise ValueError("median of no values")
    ordered = sorted(values)
    middle = len(ordered) // 2
    if len(ordered) % 2:
        return ordered[middle]
    return (ordered[middle - 1] + ordered[middle]) / 2


def word_lengths(text):
    return [len(word) for word in text.split()]


def summary(text):
    lengths = word_lengths(text)
    return {
        "words": len(lengths),
        "mean": mean(lengths),
        "median": median(lengths),
    }
