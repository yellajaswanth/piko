from pathlib import Path
from PIL import Image, ImageFont
from piko.moods import is_daytime
from .base import BaseScene

FONT_PATH = "/System/Library/Fonts/Monaco.ttf"
ICON_DIR  = Path(__file__).parent.parent / "assets" / "icons"
ICON_SIZE = 28


def _load_font(size: int):
    try:
        return ImageFont.truetype(FONT_PATH, size)
    except Exception:
        return ImageFont.load_default()


def _load_icon(name: str) -> Image.Image:
    path = ICON_DIR / f"{name}.png"
    if not path.exists():
        path = ICON_DIR / "mostly_clear.png"
    return Image.open(path).convert("RGBA").resize((ICON_SIZE, ICON_SIZE), Image.LANCZOS)


class AstroScene(BaseScene):
    def render(self, display):
        data      = self.fetcher.get_astro()
        events    = data.get("events", [])
        has_event = bool(events)

        icon = _load_icon("telescope" if has_event else "sleeping")
        img, draw = display.new_canvas()

        # Icon — left, vertically centred
        icon_y = (display.height - ICON_SIZE) // 2
        img.paste(icon, (2, icon_y), mask=icon)

        font_large = _load_font(9)
        font_small = _load_font(7)
        text_x = ICON_SIZE + 6

        if has_event:
            label = events[0].get("messageType", "Astro event")
            draw.text((text_x, 4),  "Tonight:",    font=font_small, fill=(180, 140, 255))
            draw.text((text_x, 15), label[:14],    font=font_large, fill=(220, 180, 255))
        else:
            draw.text((text_x, 8),  "Goodnight",   font=font_large, fill=(80, 80, 160))
            draw.text((text_x, 20), "clear skies", font=font_small, fill=(60, 60, 120))

        display.render_image(img)

    def should_show(self) -> bool:
        if not is_daytime():
            return True
        return bool(self.fetcher.get_astro().get("events"))
