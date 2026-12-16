"""Reduce llvm-cov LCOV to measured source lines for the exact tested PR head."""

import json
import os
from pathlib import Path
import subprocess
import sys


def source_lines(rows, root):
    files = {}
    path = None
    for row in rows:
        if row.startswith("SF:"):
            source = Path(row[3:].rstrip("\r\n")).resolve()
            path = str(source.relative_to(root)) if source.is_relative_to(root / "Sources") else None
        elif row.startswith("end_of_record"):
            path = None
        elif path and row.startswith("DA:"):
            line, hits, *_ = row[3:].split(",")
            line, hits = int(line), int(hits)
            counts = files.setdefault(path, {})
            if line <= 0 or hits < 0 or line in counts:
                raise ValueError("Invalid or duplicate LCOV measurement")
            counts[line] = hits
    if not files:
        raise ValueError("Missing source line measurements")
    return files


if __name__ == "__main__":
    head = subprocess.check_output(["git", "rev-parse", "HEAD"], text=True).strip()
    if head != os.environ["PR_HEAD"]:
        raise ValueError("Coverage must run on the PR head")
    json.dump(dict(version=1, repository=os.environ["GITHUB_REPOSITORY"],
                   number=int(os.environ["PR_NUMBER"]), head=head,
                   run=int(os.environ["GITHUB_RUN_ID"]), attempt=int(os.environ["GITHUB_RUN_ATTEMPT"]),
                   files=source_lines(sys.stdin, Path.cwd())), sys.stdout, separators=(",", ":"))
