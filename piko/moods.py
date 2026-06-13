"""
Maps weather codes and time-of-day to Piko mood names.
Mood names correspond to sprite sheet filenames in assets/sprites/.
"""

from datetime import datetime


# Open-Meteo WMO weather codes → icon name (matches assets/icons/<name>.png)
# https://open-meteo.com/en/docs#weathervariable
WEATHER_CODE_TO_MOOD = {
    range(0,   1):  "sunny",        # Clear sky
    range(1,   2):  "mostly_clear", # Mainly clear
    range(2,   4):  "partly_cloudy",# Partly cloudy
    range(4,   5):  "cloudy",       # Overcast
    range(45, 50):  "foggy",        # Fog
    range(51, 68):  "rainy",        # Drizzle / rain
    range(71, 78):  "snow",         # Snow
    range(80, 83):  "rainy",        # Rain showers
    range(85, 87):  "snow",         # Snow showers
    range(95, 100): "stormy",       # Thunderstorm
}

WIND_THRESHOLD_MPH = 15


def weather_mood(code: int, temp_f: float, wind_mph: float,
                 cold_threshold_f: int = 50) -> str:
    if wind_mph and wind_mph >= WIND_THRESHOLD_MPH:
        return "windy"
    if temp_f and temp_f < cold_threshold_f:
        return "cold"
    for code_range, mood in WEATHER_CODE_TO_MOOD.items():
        if code in code_range:
            return mood
    return "sunny"  # default


def time_mood(hour: int) -> str:
    if 6 <= hour < 21:
        return None   # daytime — weather mood takes over
    return "sleeping"


def is_daytime(hour: int = None) -> bool:
    if hour is None:
        hour = datetime.now().hour
    return 6 <= hour < 21
