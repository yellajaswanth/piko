"""
Loads and animates Piko sprite sheets.

Sprite sheets live in assets/sprites/<mood>.png
Each sheet is a horizontal strip of NxN frames.
"""

import os
from PIL import Image


SPRITE_DIR = os.path.join(os.path.dirname(__file__), "..", "assets", "sprites")
FRAME_SIZE = 32  # each Piko frame is 32x32 pixels (full panel height)


class Sprite:
    def __init__(self, mood: str):
        self.mood   = mood
        self.frames = self._load(mood)
        self._idx   = 0

    def _load(self, mood: str) -> list[Image.Image]:
        path = os.path.join(SPRITE_DIR, f"{mood}.png")
        if not os.path.exists(path):
            path = os.path.join(SPRITE_DIR, "sunny.png")  # fallback
        if not os.path.exists(path):
            return [Image.new("RGBA", (FRAME_SIZE, FRAME_SIZE), (255, 200, 0, 255))]
        sheet  = Image.open(path).convert("RGBA")
        n      = sheet.width // FRAME_SIZE
        return [
            sheet.crop((i * FRAME_SIZE, 0, (i + 1) * FRAME_SIZE, FRAME_SIZE))
            for i in range(n)
        ]

    def next_frame(self) -> Image.Image:
        frame    = self.frames[self._idx % len(self.frames)]
        self._idx += 1
        return frame

    def reset(self):
        self._idx = 0
