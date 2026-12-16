# textkit specification

## slugify

`slugify(text, max_length=60)` folds accents to ASCII, lowercases, and replaces every run of
characters outside `a-z0-9` with one dash. The result has no leading or trailing dash and is at
most `max_length` characters long.

## wrap

`wrap(text, width)` splits on whitespace and packs words greedily. No line is longer than
`width` unless it holds a single word that is itself longer than `width`.

## median

`median(values)` returns the middle value of the sorted values. For an even count it returns the
mean of the two middle values, so `median([1, 2, 3, 4])` is `2.5`.
