"""Build tmp/ci-shots/index.md and copy step logs as .txt on CI failure."""

import argparse
import json
import os
import re
import shutil
from pathlib import Path

STEP_ORDER = [
    ("checkout", "Checkout repository"),
    ("node", "Set up Node.js"),
    ("simulator", "Select and boot an iPhone simulator"),
    ("install", "Install XcodeGen"),
    ("xcodegen", "Generate Xcode project"),
    ("fixtures", "Prepare MSIL replay fixtures"),
    ("build", "Build and capture screens"),
    ("export", "Export and validate ten PNGs"),
    ("upload_screenshots", "Upload screenshot artifact"),
    ("publish", "Publish fresh orphan branch"),
]

ERROR_LINE_RE = re.compile(
    r"(?:^FAIL\s|"
    r"timeout|"
    r"error=|"
    r"error:|"
    r"\*\* BUILD FAILED \*\*|"
    r"\*\* TEST FAILED \*\*|"
    r"Testing failed|"
    r"❌|"
    r"xcodegen.*(?:error|fail)|"
    r"Spec validation|"
    r"secret is required|"
    r"relay failed to start|"
    r"MSIL_SUBSCRIPTION_KEY is required)",
    re.IGNORECASE,
)

ADD_MASK_LINE_RE = re.compile(r"^\s*::add-mask::")
INLINE_MASK_RE = re.compile(r"::add-mask::\S+")
AUTH_BASIC_RE = re.compile(r"(AUTHORIZATION:\s*basic\s+)\S+", re.IGNORECASE)

TAIL_LINES = 150


def sanitize_log_lines(content: str) -> list[str]:
    """Drop ::add-mask:: lines and redact inline basic auth headers."""
    sanitized: list[str] = []
    for line in content.splitlines():
        if ADD_MASK_LINE_RE.match(line):
            continue
        line = INLINE_MASK_RE.sub("::add-mask::[REDACTED]", line)
        line = AUTH_BASIC_RE.sub(r"\1[REDACTED]", line)
        sanitized.append(line)
    return sanitized


def fence_for(text: str) -> str:
    runs = [len(match.group(0)) for match in re.finditer(r"`+", text)]
    return "`" * max(4, max(runs, default=0) + 1)


def resolve_failed_steps(steps_json: str) -> str:
    try:
        steps = json.loads(steps_json or "{}")
    except json.JSONDecodeError:
        return "(不明)"
    if not isinstance(steps, dict):
        return "(不明)"

    known = dict(STEP_ORDER)
    failed: list[str] = []
    for step_id, step_name in STEP_ORDER:
        info = steps.get(step_id)
        if isinstance(info, dict) and info.get("outcome") == "failure":
            failed.append(step_name)
    for step_id, info in steps.items():
        if step_id not in known and isinstance(info, dict) and info.get("outcome") == "failure":
            failed.append(step_id)
    return ", ".join(failed) if failed else "(不明)"


def build_failure_index(logs_dir: Path, output_dir: Path) -> Path:
    sha = os.environ.get("GITHUB_SHA") or "unknown"
    server = (os.environ.get("GITHUB_SERVER_URL") or "https://github.com").rstrip("/")
    repo = os.environ.get("GITHUB_REPOSITORY") or "unknown/unknown"
    run_id = os.environ.get("GITHUB_RUN_ID") or "unknown"
    run_url = f"{server}/{repo}/actions/runs/{run_id}"
    failed_step = resolve_failed_steps(os.environ.get("STEPS_JSON", "{}"))

    if output_dir.exists():
        shutil.rmtree(output_dir)
    output_dir.mkdir(parents=True, exist_ok=True)

    log_files = sorted(logs_dir.glob("*.log")) if logs_dir.is_dir() else []
    error_lines: list[str] = []
    tail_sections: list[str] = []

    for log_file in log_files:
        txt_name = f"{log_file.stem}.txt"
        content = log_file.read_text(encoding="utf-8", errors="replace")
        lines = sanitize_log_lines(content)
        trailing_newline = "\n" if lines and content.endswith(("\n", "\r")) else ""
        (output_dir / txt_name).write_bytes(("\n".join(lines) + trailing_newline).encode("utf-8"))

        for line in lines:
            if ERROR_LINE_RE.search(line):
                error_lines.append(f"[{log_file.name}] {line}")

        tail_text = "\n".join(lines[-TAIL_LINES:])
        fence = fence_for(tail_text)
        tail_sections.extend([
            f"### {log_file.name} ([全文]({txt_name}))",
            "",
            f"{fence}text",
            tail_text,
            fence,
            "",
        ])

    parts = [
        f"失敗 {sha}",
        "",
        f"- 実行URL: {run_url}",
        f"- 失敗ステップ: {failed_step}",
        "",
        "## エラー行",
        "",
    ]

    if error_lines:
        error_text = "\n".join(error_lines)
        fence = fence_for(error_text)
        parts.extend([f"{fence}text", error_text, fence, ""])
    else:
        parts.extend(["(該当行なし)", ""])

    parts.extend(["## ステップログ（各末尾150行）", ""])
    if tail_sections:
        parts.extend(tail_sections)
    else:
        parts.extend(["(ログファイルなし)", ""])

    index_path = output_dir / "index.md"
    index_path.write_bytes("\n".join(parts).encode("utf-8"))
    return index_path


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--logs-dir", type=Path, default=Path("tmp/ci-logs"))
    parser.add_argument("--output-dir", type=Path, default=Path("tmp/ci-shots"))
    args = parser.parse_args()
    build_failure_index(args.logs_dir, args.output_dir)


if __name__ == "__main__":
    main()
