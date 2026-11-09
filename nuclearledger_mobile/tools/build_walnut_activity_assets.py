import json
import subprocess
from pathlib import Path


root = Path(__file__).resolve().parents[1]
catalog = root / "ios/WalnutActivity/Assets.xcassets"
catalog.mkdir(parents=True, exist_ok=True)
metadata = {"info": {"author": "xcode", "version": 1}}
(catalog / "Contents.json").write_text(json.dumps(metadata, indent=2) + "\n")

for stage in ("seed", "cracked", "leaves", "sapling", "tree"):
    for size in (20, 22, 40, 48):
        imageset = catalog / f"walnut-{stage}-{size}.imageset"
        imageset.mkdir(exist_ok=True)
        images = []
        for scale in (1, 2, 3):
            filename = f"pet@{scale}x.png"
            subprocess.run(
                [
                    "sips",
                    "-z",
                    str(size * scale),
                    str(size * scale),
                    str(root / f"assets/walnut/{stage}.png"),
                    "--out",
                    str(imageset / filename),
                ],
                check=True,
                stdout=subprocess.DEVNULL,
            )
            images.append(
                {"filename": filename, "idiom": "universal", "scale": f"{scale}x"}
            )
        (imageset / "Contents.json").write_text(
            json.dumps({**metadata, "images": images}, indent=2) + "\n"
        )
