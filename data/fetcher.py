"""
Background thread that fetches all external data on schedule.
Scenes read from the cache — they never block on network.
"""

import os
import threading
import time
import requests
from .cache import Cache


class DataFetcher:
    WEATHER_TTL = 10 * 60
    QUOTE_TTL   = 24 * 60 * 60
    ASTRO_TTL   = 6  * 60 * 60

    def __init__(self, config: dict):
        self.config = config
        self.cache  = Cache()
        self._stop  = threading.Event()

    def start(self):
        t = threading.Thread(target=self._loop, daemon=True)
        t.start()
        self._fetch_all()  # immediate first fetch so scenes have data on boot

    def stop(self):
        self._stop.set()

    # ------------------------------------------------------------------ #
    # Public getters used by scenes                                        #
    # ------------------------------------------------------------------ #

    def get_weather(self) -> dict:
        return self.cache.get("weather") or {}

    def get_quote(self) -> dict:
        return self.cache.get("quote") or {"q": "", "a": ""}

    def get_astro(self) -> dict:
        return self.cache.get("astro") or {}

    # ------------------------------------------------------------------ #
    # Internal                                                             #
    # ------------------------------------------------------------------ #

    def _loop(self):
        intervals = {
            "weather": self.config["weather"]["fetch_interval_minutes"] * 60,
            "quote":   self.config["quote"]["fetch_interval_hours"] * 3600,
            "astro":   self.config["astronomy"]["fetch_interval_hours"] * 3600,
        }
        last = {k: 0.0 for k in intervals}

        while not self._stop.wait(timeout=30):
            now = time.time()
            for key, interval in intervals.items():
                if now - last[key] >= interval:
                    self._fetch(key)
                    last[key] = now

    def _fetch_all(self):
        for key in ("weather", "quote", "astro"):
            self._fetch(key)

    def _fetch(self, key: str):
        try:
            if key == "weather":
                self._fetch_weather()
            elif key == "quote":
                self._fetch_quote()
            elif key == "astro":
                self._fetch_astro()
        except Exception as e:
            print(f"[fetcher] {key} fetch failed: {e}")

    def _fetch_weather(self):
        lat = self.config["location"]["lat"]
        lon = self.config["location"]["lon"]
        url = (
            f"https://api.open-meteo.com/v1/forecast"
            f"?latitude={lat}&longitude={lon}"
            f"&current=temperature_2m,weathercode,windspeed_10m"
            f"&temperature_unit=fahrenheit&windspeed_unit=mph&timezone=auto"
        )
        data    = requests.get(url, timeout=10).json()
        current = data.get("current", {})
        self.cache.set("weather", {
            "temp_f":   current.get("temperature_2m"),
            "code":     current.get("weathercode"),
            "wind_mph": current.get("windspeed_10m"),
        }, ttl=self.WEATHER_TTL)

    def _fetch_quote(self):
        data  = requests.get("https://zenquotes.io/api/random", timeout=10).json()
        quote = data[0] if data else {"q": "", "a": ""}
        self.cache.set("quote", quote, ttl=self.QUOTE_TTL)

    def _fetch_astro(self):
        nasa_key = os.getenv("NASA_API_KEY", "DEMO_KEY")
        url  = f"https://api.nasa.gov/DONKI/notifications?api_key={nasa_key}&type=all"
        data = requests.get(url, timeout=10).json()
        self.cache.set("astro", {
            "events": data[:5] if isinstance(data, list) else []
        }, ttl=self.ASTRO_TTL)
