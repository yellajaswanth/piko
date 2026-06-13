"""
MainScene — single always-on screen.

Layout (128×32):
  ┌──────────────────────────────────────────────────────────────┐
  │ [icon]  68°F  │  14:32   Thu Jun 12                         │
  │  22×22        │                                              │
  ├───────────────────────────────────────────────────────────── │
  │ ◀ scrolling quote ticker ──────────────────────────────────▶ │
  └──────────────────────────────────────────────────────────────┘

Ticker scrolls at SCROLL_SPEED px/frame.
Clock and weather update each render call — no stale data.
"""

from datetime import datetime
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

from piko.moods import weather_mood
from .base import BaseScene

# ------------------------------------------------------------------ #
# Constants                                                            #
# ------------------------------------------------------------------ #

FONT_PATH    = "/System/Library/Fonts/Monaco.ttf"
ICON_DIR     = Path(__file__).parent.parent / "assets" / "icons"

ICON_SIZE    = 22          # weather icon size
DIVIDER_X    = 27          # vertical divider between icon zone and time zone
TICKER_Y     = 24          # top of ticker strip (leaves 8px: rows 24–31)
TICKER_H     = 8           # ticker strip height
TICKER_FONT  = 7           # px
SCROLL_SPEED = 1           # pixels per frame — increase for faster scroll
TICKER_GAP   = 40          # px gap between quote repeats


# ------------------------------------------------------------------ #
# Helpers                                                              #
# ------------------------------------------------------------------ #

def _font(size: int) -> ImageFont.FreeTypeFont:
    try:
        return ImageFont.truetype(FONT_PATH, size)
    except Exception:
        return ImageFont.load_default()


def _load_icon(mood: str) -> Image.Image:
    path = ICON_DIR / f"{mood}.png"
    if not path.exists():
        path = ICON_DIR / "sunny.png"
    return Image.open(path).convert("RGBA").resize((ICON_SIZE, ICON_SIZE), Image.LANCZOS)


def _text_width(text: str, font) -> int:
    bbox = font.getbbox(text)
    return bbox[2] - bbox[0]


# ------------------------------------------------------------------ #
# Scene                                                                #
# ------------------------------------------------------------------ #

class MainScene(BaseScene):
    def __init__(self, config: dict, fetcher):
        super().__init__(config, fetcher)
        self._ticker_x   = 0          # current scroll offset
        self._ticker_text = ""        # cached ticker string
        self._ticker_w    = 0         # pixel width of ticker text
        self._font_ticker = _font(TICKER_FONT)
        self._font_time   = _font(14)
        self._font_date   = _font(7)
        self._font_temp   = _font(7)
        self._last_mood   = None
        self._icon_cache  = {}

    def _get_icon(self, mood: str) -> Image.Image:
        if mood not in self._icon_cache:
            self._icon_cache[mood] = _load_icon(mood)
        return self._icon_cache[mood]

    def _build_ticker(self) -> str:
        data   = self.fetcher.get_quote()
        quote  = data.get("q", "")
        author = data.get("a", "")
        if not quote:
            return "Fetching quote..."
        return f"{quote}  — {author}" if author else quote

    def render(self, display):
        W, H = display.width, display.height
        img  = Image.new("RGB", (W, H), (15, 15, 15))
        draw = ImageDraw.Draw(img)

        # ── Weather ──────────────────────────────────────────────
        weather  = self.fetcher.get_weather()
        temp_f   = weather.get("temp_f")
        code     = weather.get("code", 0)
        wind     = weather.get("wind_mph", 0)
        cold_thr = self.config["weather"]["cold_threshold_f"]
        mood     = weather_mood(code, temp_f or 60, wind or 0, cold_thr)

        icon = self._get_icon(mood)
        img.paste(icon, (2, 2), mask=icon)

        temp_str = f"{temp_f:.0f}F" if temp_f is not None else "--F"
        draw.text((3, 25), temp_str, font=self._font_temp, fill=(255, 210, 80))

        # ── Divider ───────────────────────────────────────────────
        draw.line([(DIVIDER_X, 1), (DIVIDER_X, TICKER_Y - 2)],
                  fill=(45, 45, 45), width=1)

        # ── Clock ────────────────────────────────────────────────
        now      = datetime.now()
        time_str = now.strftime("%H:%M")
        date_str = now.strftime("%a %b %-d")

        draw.text((DIVIDER_X + 4, 1),  time_str, font=self._font_time, fill=(255, 220, 80))
        draw.text((DIVIDER_X + 4, 17), date_str, font=self._font_date, fill=(100, 170, 255))

        # ── Ticker strip ─────────────────────────────────────────
        draw.rectangle([(0, TICKER_Y), (W, H)], fill=(10, 10, 25))

        # Rebuild ticker text if quote changed
        fresh = self._build_ticker()
        if fresh != self._ticker_text:
            self._ticker_text = fresh
            self._ticker_w    = _text_width(fresh, self._font_ticker)
            self._ticker_x    = W   # restart from right edge

        full_w = self._ticker_w + TICKER_GAP

        # Draw ticker — repeat so it loops seamlessly
        x = self._ticker_x
        while x < W:
            draw.text((x, TICKER_Y + 1), self._ticker_text,
                      font=self._font_ticker, fill=(160, 140, 210))
            x += full_w

        # Advance scroll
        self._ticker_x -= SCROLL_SPEED
        if self._ticker_x < -self._ticker_w:
            self._ticker_x = TICKER_GAP   # seamless loop

        display.render_image(img)

    def should_show(self) -> bool:
        return True
