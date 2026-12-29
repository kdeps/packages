import time

from slow_sum import slow_sum

started = time.perf_counter()
slow_sum([1, 2, 3, 4, 5])
print("ms: %.1f" % ((time.perf_counter() - started) * 1000))
