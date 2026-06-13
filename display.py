"""
Thin wrapper around rpi-rgb-led-matrix.
Falls back to PIL-only preview when the native library isn't available
(useful for development on a non-RPi machine).
"""

from PIL import Image, ImageDraw


class Display:
    def __init__(self, config: dict):
        cfg = config["display"]
        self.width  = cfg["cols"] * cfg.get("chain_length", 1)
        self.height = cfg["rows"]
        self._matrix = None
        self._init_matrix(cfg)

    def _init_matrix(self, cfg: dict):
        try:
            from rgbmatrix import RGBMatrix, RGBMatrixOptions
            options = RGBMatrixOptions()
            options.rows             = cfg["rows"]
            options.cols             = cfg["cols"]
            options.chain_length     = cfg.get("chain_length", 1)
            options.brightness       = cfg.get("brightness", 60)
            options.gpio_slowdown    = 4   # RPi 5 requires slowdown ≥ 4
            options.hardware_mapping = cfg.get("gpio_mapping", "regular")
            self._matrix = RGBMatrix(options=options)
        except ImportError:
            print("[display] rgbmatrix not available — running in preview mode")

    def render_image(self, image: Image.Image):
        img = image.convert("RGB").resize((self.width, self.height))
        if self._matrix:
            self._matrix.SetImage(img)
        else:
            img.save("/tmp/piko_preview.png")

    def clear(self):
        self.render_image(Image.new("RGB", (self.width, self.height), (0, 0, 0)))

    def new_canvas(self) -> tuple[Image.Image, ImageDraw.ImageDraw]:
        img  = Image.new("RGB", (self.width, self.height), (0, 0, 0))
        draw = ImageDraw.Draw(img)
        return img, draw
