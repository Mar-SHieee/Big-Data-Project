#!/usr/bin/env python3
import sys

for line in sys.stdin:
    line = line.strip()
    if not line:
        continue
    # TODO: Implement MapReduce mapper logic
    print(f"{line}\t1")
