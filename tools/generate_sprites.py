"""
generate_sprites.py — generate all Piko mood sprites via PixelLab REST API.

Pipeline:
  1. Generate a base Piko idle sprite (BitForge, text → 32x32 pixel art)
  2. For each mood, animate with text → 4 frames referencing the base sprite
  3. Stitch frames into sprite sheet → assets/sprites/<mood>.png

Usage:
    python tools/generate_sprites.py              # all moods
    python tools/generate_sprites.py sunny        # single mood
    python tools/generate_sprites.py --base-only  # only generate base sprite

Requirements:
    pip install Pillow requests python-dotenv
"""

import sys
import time
import base64
import argparse
import subprocess
from io import BytesIO
from pathlib import Path
from dotenv import dotenv_values
import requests
from PIL import Image

# ------------------------------------------------------------------ #
# Config                                                               #
# ------------------------------------------------------------------ #

FRAME_SIZE = 32
FRAMES     = 4
SPRITE_DIR = Path(__file__).parent.parent / "assets" / "sprites"
RAW_DIR    = Path(__file__).parent.parent / "assets" / "raw"
BASE_PATH  = RAW_DIR / "piko_base.png"
API_BASE   = "https://api.pixellab.ai/v1"

BASE_DESCRIPTION = (
    "Tiny kawaii pixel art character named Piko. Round chubby body, oversized "
    "round eyes with white sparkle highlights, permanent wide smile. "
    "Bright yellow glowing star on chest. Warm golden skin tone. "
    "Flat colors, black outlines, no gradients, no shadows. "
    "Transparent background. Front-facing idle pose."
)

MOOD_ACTIONS = {
    "sunny":     "wearing tiny sunglasses, bouncing happily with golden sparkles bursting around body",
    "foggy":     "squinting one eye in confusion, head tilted, holding a tiny glowing lantern, wispy fog at feet",
    "rainy":     "dancing in rain with no umbrella, arms wide open, big grin, rain drops falling around",
    "cold":      "bundled in chunky striped scarf and beanie hat, holding steaming mug of hot cocoa, rosy cheeks",
    "windy":     "arms stretched wide like wings, body leaning, being gently lifted and carried by wind, delighted",
    "sleeping":  "sitting peacefully, eyes closed, small smile, Zzz letters floating upward, chest gently rising",
    "telescope": "jolting awake excitedly, holding a tiny telescope up to one eye, pointing at a small star above",
    "pointing":  "standing confidently, one arm extended pointing to the right, proud smile, star on chest glowing",
}


# ------------------------------------------------------------------ #
# Helpers                                                              #
# ------------------------------------------------------------------ #

def get_headers() -> dict:
    env = dotenv_values(Path(__file__).parent.parent / ".env.example")
    key = env.get("PIXELLAB_API_KEY")
    if not key:
        raise ValueError("PIXELLAB_API_KEY not found in .env.example")
    return {"Authorization": f"Bearer {key}", "Content-Type": "application/json"}


def b64_to_pil(b64_str: str) -> Image.Image:
    return Image.open(BytesIO(base64.b64decode(b64_str))).convert("RGBA")


def pil_to_b64(img: Image.Image) -> str:
    buf = BytesIO()
    img.save(buf, format="PNG")
    return base64.b64encode(buf.getvalue()).decode()


def build_sheet(frames: list[Image.Image]) -> Image.Image:
    sheet = Image.new("RGBA", (FRAME_SIZE * len(frames), FRAME_SIZE), (0, 0, 0, 0))
    for i, f in enumerate(frames):
        sheet.paste(f.convert("RGBA").resize((FRAME_SIZE, FRAME_SIZE), Image.NEAREST),
                    (i * FRAME_SIZE, 0))
    return sheet


def save_preview(img: Image.Image, name: str) -> str:
    path = f"/tmp/piko_preview_{name}.png"
    img.resize((img.width * 8, img.height * 8), Image.NEAREST).save(path)
    return path


def post(endpoint: str, headers: dict, payload: dict) -> dict:
    r = requests.post(f"{API_BASE}/{endpoint}", headers=headers, json=payload, timeout=60)
    r.raise_for_status()
    return r.json()


# ------------------------------------------------------------------ #
# Generation                                                           #
# ------------------------------------------------------------------ #

def generate_base(headers: dict) -> Image.Image:
    if BASE_PATH.exists():
        print(f"  Base sprite exists — loading from {BASE_PATH}")
        return Image.open(BASE_PATH).convert("RGBA")

    print("  Generating Piko base sprite via BitForge...")
    data = post("generate-image-bitforge", headers, {
        "description":  BASE_DESCRIPTION,
        "image_size":   {"width": FRAME_SIZE, "height": FRAME_SIZE},
        "no_background": True,
    })
    img = b64_to_pil(data["image"]["base64"])
    RAW_DIR.mkdir(parents=True, exist_ok=True)
    img.save(str(BASE_PATH))

    preview_path = save_preview(img, "base")
    print(f"  ✓ Base sprite saved → {BASE_PATH}")
    print(f"    Preview → {preview_path}")
    return img


def generate_mood(headers: dict, mood: str, base_img: Image.Image):
    print(f"  Animating '{mood}' ({FRAMES} frames)...")
    data = post("animate-with-text", headers, {
        "description":   BASE_DESCRIPTION,
        "action":        MOOD_ACTIONS[mood],
        "image_size":    {"width": FRAME_SIZE, "height": FRAME_SIZE},
        "reference_image": {"type": "base64", "base64": pil_to_b64(base_img)},
        "n_frames":      FRAMES,
        "view":          "front",
        "direction":     "south",
    })

    frames = [b64_to_pil(img["base64"]) for img in data["images"]]

    # Save raw frames
    raw_dir = RAW_DIR / mood
    raw_dir.mkdir(parents=True, exist_ok=True)
    for i, f in enumerate(frames):
        f.save(str(raw_dir / f"f{i+1}.png"))

    # Stitch and save sprite sheet
    sheet = build_sheet(frames)
    SPRITE_DIR.mkdir(parents=True, exist_ok=True)
    sheet.save(str(SPRITE_DIR / f"{mood}.png"))
    preview_path = save_preview(sheet, mood)
    print(f"  ✓ {mood} → assets/sprites/{mood}.png  ({sheet.width}x{sheet.height}px)")
    print(f"    Preview → {preview_path}")


# ------------------------------------------------------------------ #
# Main                                                                 #
# ------------------------------------------------------------------ #

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("mood", nargs="?", help="Single mood to generate (default: all)")
    parser.add_argument("--base-only", action="store_true", help="Only generate base sprite")
    args = parser.parse_args()

    headers  = get_headers()
    base_img = generate_base(headers)
    subprocess.Popen(["open", "/tmp/piko_preview_base.png"])

    if args.base_only:
        return

    moods = [args.mood] if args.mood else list(MOOD_ACTIONS.keys())
    bad   = [m for m in moods if m not in MOOD_ACTIONS]
    if bad:
        print(f"Unknown mood(s): {bad}. Valid: {list(MOOD_ACTIONS.keys())}")
        sys.exit(1)

    for mood in moods:
        try:
            generate_mood(headers, mood, base_img)
            time.sleep(1)
        except Exception as e:
            print(f"  ✗ {mood} failed: {e}")

    print(f"\nDone — {len(moods)} mood(s) saved to assets/sprites/")


if __name__ == "__main__":
    print("=== Piko Sprite Generator ===")
    main()
