#!/usr/bin/env python3
import sys

current_key = None
total = 0

for line in sys.stdin:
    line = line.strip()
    if not line or "\t" not in line:
        continue
    key, val = line.split("\t", 1)
    try:
        count = int(val)
    except ValueError:
        continue

    if key == current_key:
        total += count
    else:
        if current_key is not None:
            print(f"{current_key}\t{total}")
        current_key = key
        total = count

if current_key is not None:
    print(f"{current_key}\t{total}")
