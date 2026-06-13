from pathlib import Path
from PIL import Image, ImageFont
from .base import BaseScene

FONT_PATH  = "/System/Library/Fonts/Monaco.ttf"
ICON_DIR   = Path(__file__).parent.parent / "assets" / "icons"


def _load_font(size: int):
    try:
        return ImageFont.truetype(FONT_PATH, size)
    except Exception:
        return ImageFont.load_default()


def _wrap(text: str, max_chars: int) -> list[str]:
    """Wrap text to max_chars per line, breaking on spaces."""
    words, lines, current = text.split(), [], ""
    for word in words:
        if len(current) + len(word) + 1 <= max_chars:
            current += (" " if current else "") + word
        else:
            if current:
                lines.append(current)
            current = word
    if current:
        lines.append(current)
    return lines


class QuoteScene(BaseScene):
    def render(self, display):
        data   = self.fetcher.get_quote()
        quote  = data.get("q", "")
        author = data.get("a", "")

        img, draw = display.new_canvas()

        font_quote  = _load_font(7)
        font_author = _load_font(7)

        # Quote icon — small bookmark/quote mark using the pointing icon
        icon_path = ICON_DIR / "sunny.png"   # placeholder; swap for a quote icon later
        icon = Image.open(icon_path).convert("RGBA").resize((10, 10), Image.LANCZOS)
        img.paste(icon, (2, 2), mask=icon)

        # Wrap quote to ~20 chars per line (leaves room for small leading icon)
        lines = _wrap(quote, 22)[:3]   # max 3 lines at 7px font on 32px height
        for i, line in enumerate(lines):
            draw.text((14, 2 + i * 9), line, font=font_quote, fill=(220, 220, 220))

        # Author — bottom right, dimmed
        author_short = f"— {author[:18]}" if author else ""
        draw.text((14, 23), author_short, font=font_author, fill=(130, 130, 180))

        display.render_image(img)

    def should_show(self) -> bool:
        return bool(self.fetcher.get_quote().get("q"))
