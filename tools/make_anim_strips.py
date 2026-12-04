"""Turns capture_void_animations.gd frame folders into GIFs and frame strips.

    python3 tools/make_anim_strips.py <frames_dir> [<before_dir>]

For each scenario folder in <frames_dir> writes <frames_dir>/<scenario>.gif
(15 fps) and <scenario>_strip.png (every 3rd frame, up to 12, in a row).
Given <before_dir> too, also writes compare_<scenario>.gif and
compare_<scenario>_strip.png: before on top, after below.
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw

STRIP_EVERY = 3
STRIP_MAX = 12
THUMB = 256


def frames(folder: Path) -> list[Image.Image]:
    return [crop(Image.open(p).convert("RGB")) for p in sorted(folder.glob("*.png"))]


def crop(image: Image.Image) -> Image.Image:
    """The middle of the frame, where the camera keeps the void."""
    side = image.height
    left = (image.width - side) // 2
    return image.crop((left, 0, left + side, side))


def label(image: Image.Image, text: str) -> Image.Image:
    out = image.copy()
    ImageDraw.Draw(out).text((8, 6), text, fill=(20, 20, 20))
    return out


def strip(images: list[Image.Image]) -> Image.Image:
    picks = images[::STRIP_EVERY][:STRIP_MAX]
    thumbs = [i.resize((THUMB, THUMB)) for i in picks]
    out = Image.new("RGB", (THUMB * len(thumbs), THUMB))
    for n, t in enumerate(thumbs):
        out.paste(t, (n * THUMB, 0))
    return out


def save_gif(images: list[Image.Image], path: Path) -> None:
    small = [i.resize((i.width // 2, i.height // 2)) for i in images]
    small[0].save(path, save_all=True, append_images=small[1:], duration=66, loop=0)


def stack(top: Image.Image, bottom: Image.Image) -> Image.Image:
    out = Image.new("RGB", (max(top.width, bottom.width), top.height + bottom.height))
    out.paste(top, (0, 0))
    out.paste(bottom, (0, top.height))
    return out


def main() -> None:
    after_root = Path(sys.argv[1])
    before_root = Path(sys.argv[2]) if len(sys.argv) > 2 else None
    for folder in sorted(p for p in after_root.iterdir() if p.is_dir()):
        after = frames(folder)
        if not after:
            continue
        save_gif(after, after_root / f"{folder.name}.gif")
        strip(after).save(after_root / f"{folder.name}_strip.png")
        if before_root is None or not (before_root / folder.name).is_dir():
            continue
        before = frames(before_root / folder.name)
        n = min(len(before), len(after))
        pairs = [
            stack(label(b, "before"), label(a, "after"))
            for b, a in zip(before[:n], after[:n])
        ]
        save_gif(pairs, after_root / f"compare_{folder.name}.gif")
        stack(strip(before[:n]), strip(after[:n])).save(
            after_root / f"compare_{folder.name}_strip.png"
        )


if __name__ == "__main__":
    main()
