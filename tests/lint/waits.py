"""R0.1 lint: every potentially unbounded wait in src/ must say why it ends.

A line that joins a thread, accepts a connection or waits with INFINITE
(0xFFFFFFFF) needs a comment on the same line or the line above:
    // bounded: <what ends it>
    // waits-forever: <why that is intended>
Test blocks (after the first `test "` in a file) are not checked.
usage: python waits.py [SRC_DIR]
"""
import os
import re
import sys

PATTERNS = [r"\.join\(\)", r"\.accept\(\)", r"WaitFor\w+\([^)]*0xFFFFFFFF", r"WaitFor\w+\([^)]*INFINITE",
            r"Condition\b.*\.wait\(", r"\.lock\(\).*// *wait"]
MARK = re.compile(r"//\s*(bounded|waits-forever):\s*\S")


def main():
    src = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(__file__), "..", "..", "src")
    bad = 0
    for dirpath, _, files in os.walk(src):
        for name in files:
            if not name.endswith(".zig") or "ferrumscope" in dirpath:
                continue
            path = os.path.join(dirpath, name)
            lines = open(path, encoding="utf-8").read().splitlines()
            for i, line in enumerate(lines):
                if line.lstrip().startswith("test \""):
                    break
                code = line.split("//")[0]
                if any(re.search(p, code) for p in PATTERNS):
                    if not (MARK.search(line) or (i > 0 and MARK.search(lines[i - 1]))):
                        print(f"{os.path.relpath(path, src)}:{i + 1}: unbounded wait without a reason: {line.strip()}")
                        bad += 1
    print(f"{bad} unmarked wait(s)")
    sys.exit(1 if bad else 0)


if __name__ == "__main__":
    main()
