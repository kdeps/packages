"""The check: top_words must still give the right answer. Exit 0 when it does."""

from wordcount import top_words

assert top_words("") == []
assert top_words("b a. A, b! c") == [("a", 2), ("b", 2), ("c", 1)]
assert top_words("x y y z z z", limit=2) == [("z", 3), ("y", 2)]
assert top_words("One one ONE (two) two: three?") == [("one", 3), ("two", 2), ("three", 1)]
assert top_words("... a") == [("a", 1)]
print("ok")
