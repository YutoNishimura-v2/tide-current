
"""Export only the named iPhone captures from an xcresulttool attachment manifest."""

import json
import shutil
import struct
import sys
from pathlib import Path

APPEARANCES = ("light", "dark")
SCREENS = {
    "home": "ホーム",
    "hourly-wind": "1時間ごとの風・潮流",
    "current-detail": "潮流カードの詳細",
    "map-plus-3h": "潮流マップ（3時間後）",
    "map-scroll-end": "潮流マップ（スクロール末尾）",
    "map-flowing-current": "潮流マップ（流れのある時刻）",
    "home-accessibility-xl": "ホーム（拡大文字）",
    "map-accessibility-xl": "潮流マップ（拡大文字）",
    "catch-log": "釣果記録",
    "catch-entry": "釣果の入力",
    "catch-log-saved": "24 cmの釣果を保存した一覧",
    "paywall": "有料プラン",
    "paywall-monthly": "有料プラン（月額選択）",
    "paywall-trial-ineligible": "有料プラン（無料体験の対象外）",
    "paywall-trial-checking": "有料プラン（無料体験の対象を確認中）",
}
IPHONE_SIZES = {(1179, 2556), (1206, 2622)}


def export(attachments: Path, output: Path) -> None:
    manifest = json.loads((attachments / "manifest.json").read_text(encoding="utf-8"))
    expected = {f"{appearance}-{screen}" for appearance in APPEARANCES for screen in SCREENS}
    images = {}
    for test in manifest:
        for attachment in test["attachments"]:
            name = attachment.get("suggestedHumanReadableName") or ""
            match = next(
                (key for key in expected if name == key or name.startswith((key + "_", key + "."))),
                None,
            )
            if match is None:
                continue
            if match in images:
                raise ValueError(f"Duplicate screenshot: {match}")
            filename = attachment["exportedFileName"]
            if Path(filename).name != filename:
                raise ValueError("Attachment must be inside the export directory")
            source = attachments / filename
            with source.open("rb") as image:
                header = image.read(24)
            if not header.startswith(b"\x89PNG\r\n\x1a\n\x00\x00\x00\rIHDR") or len(header) != 24:
                raise ValueError(f"Not a PNG: {match}")
            if struct.unpack(">II", header[16:]) not in IPHONE_SIZES:
                raise ValueError(f"Unexpected iPhone screenshot dimensions: {match}")
            images[match] = source

    if missing := expected - images.keys():
        raise ValueError(f"Missing screenshots: {', '.join(sorted(missing))}")

    output.mkdir()
    rows = ["# 潮見表のデモ画面", "", "| 画面 | ライト | ダーク |", "| --- | --- | --- |"]
    for screen, title in SCREENS.items():
        light, dark = (f"{appearance}-{screen}.png" for appearance in APPEARANCES)
        rows.append(f"| {title} | [画像]({light}) | [画像]({dark}) |")
    for name, source in images.items():
        shutil.copyfile(source, output / f"{name}.png")
    (output / "index.md").write_text("\n".join(rows) + "\n", encoding="utf-8")


if __name__ == "__main__":
    export(Path(sys.argv[1]), Path(sys.argv[2]))
