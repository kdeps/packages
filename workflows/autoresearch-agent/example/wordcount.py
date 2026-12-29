"""Count the words of a text. The file that the example run improves."""


def top_words(text, limit=10):
    """The most frequent words of a text, as (word, count) pairs.

    Words are compared in lower case. The most frequent comes first; words
    with the same count are in alphabetical order.
    """
    words = []
    for raw in text.split():
        word = raw.strip(".,;:!?()").lower()
        if word != "":
            words = words + [word]

    seen = []
    counts = []
    for word in words:
        if word not in seen:
            seen.append(word)
            counts.append((word, words.count(word)))

    ordered = sorted(counts, key=lambda pair: pair[0])
    ordered = sorted(ordered, key=lambda pair: pair[1], reverse=True)
    return ordered[:limit]
