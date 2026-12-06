import time
from contextlib import contextmanager


@contextmanager
def measure_time(label: str):
    start = time.perf_counter()
    yield
    elapsed = time.perf_counter() - start
    print(f"[TIMER] {label}: {elapsed:.4f}s")
