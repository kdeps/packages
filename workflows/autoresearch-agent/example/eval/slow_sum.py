"""A small target for the tests of the package."""

import time


def slow_sum(numbers):
    total = 0
    for number in numbers:
        time.sleep(0.02)
        total += number
    return total
