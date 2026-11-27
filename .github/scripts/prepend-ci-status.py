"""Prepend a status line to an exported ci-shots index.md."""

import sys
from pathlib import Path


def prepend_status(index_path: Path, status_line: str) -> None:
    existing = index_path.read_text(encoding="utf-8")
    index_path.write_text(f"{status_line}\n\n{existing}", encoding="utf-8")


if __name__ == "__main__":
    prepend_status(Path(sys.argv[1]), sys.argv[2])
