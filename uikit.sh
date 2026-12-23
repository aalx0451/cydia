#!/usr/bin/env python3
import re
import sys

path = sys.argv[1]
pattern = re.compile(
    rb"(\x0c\x00\x00\x00\x4c\x00\x00\x00\x18\x00\x00\x00\x02\x00\x00\x00)"
    rb"\x00..."
    rb"(\x00\x00\x01\x00/System/Library/Frameworks/UIKit.framework/UIKit\x00\x00\x00\x00)",
    re.DOTALL,
)

with open(path, "rb") as fh:
    data = fh.read()
patched = pattern.sub(lambda m: m.group(1) + b"\x00\x00\xf6\x0c" + m.group(2), data)
if patched != data:
    with open(path, "wb") as fh:
        fh.write(patched)
