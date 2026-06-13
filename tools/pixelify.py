"""
pixelify.py — prepare Piko sprites for the LED matrix display.

Supports two workflows:

  A) PixelLab (recommended): exports native 32x32 pixel art frames.
     Place individual frame PNGs in assets/raw/<mood>/
       assets/raw/sunny/f1.png, f2.png, f3.png, f4.png
     Script stitches them into a sprite sheet — no downscaling needed.

  B) DALL-E fallback: generates a 4-panel horizontal strip at high res.
     Place the strip as assets/raw/<mood>.png
     Script slices, downscales to FRAME_SIZE, and stitches.

Usage:
    python tools/pixelify.py assets/raw/sunny/      # PixelLab frames dir
    python tools/pixelify.py assets/raw/sunny.png   # DALL-E strip
    python tools/pixelify.py assets/raw/            # all moods at once
"""

import sys
from pathlib import Path
from PIL import Image

FRAME_SIZE  = 32     # native PixelLab output size; also max LED panel height
FRAMES      = 4      # frames per animation
COLORS      = 48     # palette size for DALL-E downscale path
SPRITE_DIR  = Path(__file__).parent.parent / "assets" / "sprites"
RAW_DIR     = Path(__file__).parent.parent / "assets" / "raw"


def stitch_native_frames(frames_dir: Path) -> Image.Image:
    """PixelLab path: stitch pre-made 32x32 PNGs into a sprite sheet."""
    files  = sorted(frames_dir.glob("*.png"))[:FRAMES]
    frames = [Image.open(f).convert("RGBA").resize(
                  (FRAME_SIZE, FRAME_SIZE), Image.NEAREST) for f in files]
    return build_sheet(frames)


def remove_dividers(img: Image.Image, n_frames: int) -> list[Image.Image]:
    """DALL-E path: slice a wide horizontal strip into n equal panels."""
    w, h    = img.size
    panel_w = w // n_frames
    return [img.crop((i * panel_w, 0, (i + 1) * panel_w, h))
            for i in range(n_frames)]


def pixelify_frame(panel: Image.Image) -> Image.Image:
    """DALL-E path: center-crop, downscale to FRAME_SIZE, quantize."""
    img  = panel.convert("RGBA")
    w, h = img.size
    side = min(w, h)
    img  = img.crop(((w - side) // 2, (h - side) // 2,
                     (w + side) // 2, (h + side) // 2))
    small  = img.resize((FRAME_SIZE, FRAME_SIZE), Image.NEAREST)
    quant  = small.convert("RGB").quantize(colors=COLORS,
                                           method=Image.Quantize.MEDIANCUT)
    result = quant.convert("RGBA")
    result.putalpha(small.split()[3])
    return result


def build_sheet(frames: list[Image.Image]) -> Image.Image:
    sheet = Image.new("RGBA", (FRAME_SIZE * len(frames), FRAME_SIZE), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        sheet.paste(f, (i * FRAME_SIZE, 0))
    return sheet


def process_dir(mood_dir: Path):
    """PixelLab path — directory of individual frame PNGs."""
    mood  = mood_dir.name
    sheet = stitch_native_frames(mood_dir)
    out   = SPRITE_DIR / f"{mood}.png"
    sheet.save(out)
    print(f"  ✓ {mood}/ (native {FRAME_SIZE}px frames) → {out}")


def process_file(src: Path):
    """DALL-E path — single wide strip image."""
    mood   = src.stem
    raw    = Image.open(src).convert("RGBA")
    panels = remove_dividers(raw, FRAMES)
    frames = [pixelify_frame(p) for p in panels]
    sheet  = build_sheet(frames)
    out    = SPRITE_DIR / f"{mood}.png"
    sheet.save(out)
    print(f"  ✓ {src.name} (downscaled to {FRAME_SIZE}px) → {out}")


if __name__ == "__main__":
    SPRITE_DIR.mkdir(parents=True, exist_ok=True)

    target = Path(sys.argv[1]) if len(sys.argv) > 1 else RAW_DIR
    print(f"Pixelifying {target} ...")

    if target.is_dir():
        processed = False
        # PixelLab: subdirectories are mood folders (sunny/, rainy/, ...)
        for d in sorted(target.iterdir()):
            if d.is_dir() and list(d.glob("*.png")):
                process_dir(d)
                processed = True
        # DALL-E fallback: loose PNG files in the directory
        for f in sorted(target.glob("*.png")):
            process_file(f)
            processed = True
        if not processed:
            print("No PNG files or mood folders found.")
    elif target.is_file():
        process_file(target)
    elif target.is_dir():
        process_dir(target)
    else:
        print(f"Error: {target} not found.")
        sys.exit(1)

    print("Done. Sprites saved to assets/sprites/")
