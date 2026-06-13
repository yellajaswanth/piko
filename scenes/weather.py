from pathlib import Path
from PIL import Image, ImageFont
from piko.moods import weather_mood
from .base import BaseScene

ICON_DIR  = Path(__file__).parent.parent / "assets" / "icons"
FONT_PATH = "/System/Library/Fonts/Monaco.ttf"
ICON_SIZE = 28   # slightly smaller than full height, centred with 2px padding


def _load_font(size: int):
    try:
        return ImageFont.truetype(FONT_PATH, size)
    except Exception:
        return ImageFont.load_default()


def _load_icon(mood: str) -> Image.Image:
    path = ICON_DIR / f"{mood}.png"
    if not path.exists():
        path = ICON_DIR / "sunny.png"   # fallback
    return Image.open(path).convert("RGBA").resize((ICON_SIZE, ICON_SIZE), Image.LANCZOS)


class WeatherScene(BaseScene):
    def render(self, display):
        data     = self.fetcher.get_weather()
        temp_f   = data.get("temp_f")
        code     = data.get("code", 0)
        wind     = data.get("wind_mph", 0)
        cold_thr = self.config["weather"]["cold_threshold_f"]

        mood = weather_mood(code, temp_f or 60, wind or 0, cold_thr)
        icon = _load_icon(mood)

        img, draw = display.new_canvas()

        # Icon — left side, vertically centred
        icon_y = (display.height - ICON_SIZE) // 2
        img.paste(icon, (2, icon_y), mask=icon)

        # Temperature — large, right of icon
        font_large = _load_font(14)
        font_small = _load_font(8)
        text_x = ICON_SIZE + 6

        temp_str = f"{temp_f:.0f}°F" if temp_f is not None else "--°F"
        draw.text((text_x, 2),  temp_str, font=font_large, fill=(255, 210, 80))

        # Condition label — small, below temp
        label = mood.replace("_", " ").capitalize()
        draw.text((text_x, 19), label, font=font_small, fill=(160, 210, 255))

        display.render_image(img)

    def should_show(self) -> bool:
        return bool(self.fetcher.get_weather())
