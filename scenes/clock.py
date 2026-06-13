from datetime import datetime
from PIL import ImageFont
from .base import BaseScene

FONT_PATH  = "/System/Library/Fonts/Monaco.ttf"


def _load_font(size: int):
    try:
        return ImageFont.truetype(FONT_PATH, size)
    except Exception:
        return ImageFont.load_default()


class ClockScene(BaseScene):
    def render(self, display):
        img, draw = display.new_canvas()
        now = datetime.now()

        time_str = now.strftime("%H:%M")
        date_str = now.strftime("%a %b %d")

        font_time = _load_font(16)
        font_date = _load_font(8)

        # Time — left, vertically centred-ish
        draw.text((4, 1),  time_str, font=font_time, fill=(255, 220, 80))
        # Date — below, dimmer
        draw.text((4, 21), date_str, font=font_date, fill=(100, 170, 255))

        display.render_image(img)

    def should_show(self) -> bool:
        return True
