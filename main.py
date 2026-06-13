"""
Piko — pixel desk display
Single always-on screen: weather icon + temp | time + date | scrolling quote ticker.
"""

import time
import yaml
from dotenv import load_dotenv

from data.fetcher import DataFetcher
from display import Display
from scenes.main_scene import MainScene

load_dotenv()

with open("config.yaml") as f:
    config = yaml.safe_load(f)

FRAME_DELAY = 0.05   # seconds per frame (~20 fps) — controls ticker scroll speed


def main():
    display = Display(config)
    fetcher = DataFetcher(config)
    fetcher.start()

    scene = MainScene(config, fetcher)

    try:
        while True:
            scene.render(display)
            time.sleep(FRAME_DELAY)
    except KeyboardInterrupt:
        display.clear()


if __name__ == "__main__":
    main()
