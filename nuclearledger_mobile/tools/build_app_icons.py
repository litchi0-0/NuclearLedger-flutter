"""从设计原图生成各平台启动图标；运行前安装 Pillow。"""

import json
from pathlib import Path

from PIL import Image


ROOT = Path(__file__).resolve().parents[1]
SOURCE = ROOT / "assets/branding/app-icon-walnut-ledger-v1.png"
BACKGROUND = "#F4E6C6"


def write_png(image, relative_path, size):
    destination = ROOT / relative_path
    destination.parent.mkdir(parents=True, exist_ok=True)
    image.resize((size, size), Image.Resampling.LANCZOS).save(destination)


def padded(image, fraction, transparent=False):
    canvas = Image.new(
        "RGBA" if transparent else "RGB",
        image.size,
        (0, 0, 0, 0) if transparent else BACKGROUND,
    )
    side = round(image.width * fraction)
    inset = (image.width - side) // 2
    canvas.paste(
        image.resize((side, side), Image.Resampling.LANCZOS), (inset, inset)
    )
    return canvas


def main():
    with Image.open(SOURCE) as source:
        image = source.convert("RGB")
    if image.width != image.height:
        raise ValueError("图标原图必须为正方形")

    for platform in ("ios", "macos"):
        catalog = Path(platform) / "Runner/Assets.xcassets/AppIcon.appiconset"
        entries = json.loads((ROOT / catalog / "Contents.json").read_text())
        for entry in entries["images"]:
            size = round(
                float(entry["size"].split("x")[0])
                * float(entry["scale"].removesuffix("x"))
            )
            write_png(image, catalog / entry["filename"], size)

    foreground = padded(image, 60 / 108, transparent=True)
    for density, size, foreground_size in (
        ("mdpi", 48, 108),
        ("hdpi", 72, 162),
        ("xhdpi", 96, 216),
        ("xxhdpi", 144, 324),
        ("xxxhdpi", 192, 432),
    ):
        directory = Path("android/app/src/main/res") / f"mipmap-{density}"
        write_png(image, directory / "ic_launcher.png", size)
        write_png(
            foreground, directory / "ic_launcher_foreground.png", foreground_size
        )

    maskable = padded(image, 0.72)
    for size in (192, 512):
        write_png(image, f"web/icons/Icon-{size}.png", size)
        write_png(maskable, f"web/icons/Icon-maskable-{size}.png", size)
    write_png(image, "web/icons/apple-touch-icon.png", 180)
    write_png(image, "web/favicon.png", 32)
    image.resize((256, 256), Image.Resampling.LANCZOS).save(
        ROOT / "windows/runner/resources/app_icon.ico",
        sizes=[(size, size) for size in (16, 24, 32, 48, 64, 128, 256)],
    )
    print("已生成 Android、iOS、macOS、Windows 和 Web 图标")


if __name__ == "__main__":
    main()
