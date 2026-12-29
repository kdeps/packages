"""The measurement: prints the time of top_words in milliseconds. Lower is better."""

import random
import time

from wordcount import top_words

random.seed(7)
VOCABULARY = ["word%d" % number for number in range(1500)]
TEXT = " ".join(random.choice(VOCABULARY) + random.choice(["", ".", ","]) for _ in range(12000))

best = None
for _ in range(3):
    started = time.perf_counter()
    top_words(TEXT)
    elapsed = (time.perf_counter() - started) * 1000
    best = elapsed if best is None else min(best, elapsed)

print("ms: %.2f" % best)
