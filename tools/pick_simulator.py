#!/usr/bin/env python3
"""Prints the id of the newest standard iPhone simulator."""
import json
import re
import subprocess
import sys

devices = json.loads(subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"]))["devices"]
best = None
for runtime, items in devices.items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    for d in items:
        name = d["name"]
        rank = (int(m[1]), int(m[2]), name)
        if re.match(r"^iPhone \d+( Pro)?$", name) and (best is None or rank > best[0]):
            best = (rank, d["udid"], runtime)
if not best:
    sys.exit("No iPhone simulator found")
print(f"{best[0][2]} on {best[2]}", file=sys.stderr)
print(best[1])
