"""
simulator.py — Piko 480x320 LCD display simulator for Mac.

Renders the full display design in a pygame window.
Use this to visualize and iterate before the LCD arrives.

Usage:
    python3 simulator.py
    python3 simulator.py --weather sunny|rainy|foggy|cold|windy|stormy
    python3 simulator.py --hour 8   # force a time-of-day

Controls:
    Click Piko   → surprise reaction
    R            → cycle weather moods
    T            → cycle time of day
    Q            → quit
"""

import pygame
import math
import random
import time
import argparse
import requests
from datetime import datetime
from pathlib import Path

# ------------------------------------------------------------------ #
# Config                                                               #
# ------------------------------------------------------------------ #

W, H       = 480, 320
FPS        = 30
PIKO_ZONE  = pygame.Rect(20, 60, 200, 200)   # Piko's home
INFO_X     = 250                               # info panel left edge
FONT_PATH  = "/System/Library/Fonts/Monaco.ttf"

# Sky colours at different hours  (hour → (top_rgb, bottom_rgb))
SKY_PALETTE = {
    0:  ((5,   5,  20),   (15,  10,  40)),   # midnight
    5:  ((20,  10,  40),  (60,  30,  60)),   # pre-dawn
    6:  ((180, 80,  40),  (240, 160,  80)),  # sunrise
    8:  ((80,  140, 200), (160, 200, 240)),  # morning
    12: ((50,  120, 200), (140, 190, 235)),  # noon
    17: ((220, 120,  40), (240, 180,  80)),  # golden hour
    19: ((160,  60,  40), (80,  40,  80)),   # sunset
    21: ((20,  20,  60),  (10,  10,  40)),   # dusk
    23: ((5,    5,  20),  (15,  10,  40)),   # night
}

MOODS = ["sunny", "rainy", "foggy", "cold", "windy", "stormy", "sleeping"]


# ------------------------------------------------------------------ #
# Helpers                                                              #
# ------------------------------------------------------------------ #

def lerp(a, b, t):
    return a + (b - a) * t

def lerp_color(c1, c2, t):
    return tuple(int(lerp(a, b, t)) for a, b in zip(c1, c2))

def font(size):
    try:    return pygame.font.Font(FONT_PATH, size)
    except: return pygame.font.SysFont("monospace", size)

def get_sky_colors(hour):
    hours = sorted(SKY_PALETTE.keys())
    for i in range(len(hours) - 1):
        h0, h1 = hours[i], hours[i+1]
        if h0 <= hour < h1:
            t = (hour - h0) / (h1 - h0)
            top    = lerp_color(SKY_PALETTE[h0][0], SKY_PALETTE[h1][0], t)
            bottom = lerp_color(SKY_PALETTE[h0][1], SKY_PALETTE[h1][1], t)
            return top, bottom
    return SKY_PALETTE[0]

def draw_gradient(surf, top_col, bot_col):
    for y in range(H):
        t   = y / H
        col = lerp_color(top_col, bot_col, t)
        pygame.draw.line(surf, col, (0, y), (W, y))


# ------------------------------------------------------------------ #
# Weather particles                                                    #
# ------------------------------------------------------------------ #

class RainDrop:
    def __init__(self):
        self.reset()
    def reset(self):
        self.x = random.randint(0, W)
        self.y = random.randint(-H, 0)
        self.speed = random.randint(8, 16)
        self.length = random.randint(8, 18)
    def update(self):
        self.y += self.speed
        self.x -= 2
        if self.y > H: self.reset()
    def draw(self, surf):
        alpha_surf = pygame.Surface((2, self.length), pygame.SRCALPHA)
        alpha_surf.fill((160, 200, 255, 140))
        surf.blit(alpha_surf, (int(self.x), int(self.y)))

class SnowFlake:
    def __init__(self):
        self.reset()
    def reset(self):
        self.x = random.randint(0, W)
        self.y = random.randint(-H, 0)
        self.speed = random.uniform(1, 3)
        self.radius = random.randint(2, 5)
        self.drift = random.uniform(-0.5, 0.5)
    def update(self):
        self.y += self.speed
        self.x += self.drift
        if self.y > H: self.reset()
    def draw(self, surf):
        pygame.draw.circle(surf, (220, 235, 255), (int(self.x), int(self.y)), self.radius)

class FogLayer:
    def __init__(self, y, speed, alpha):
        self.x     = random.randint(-W, W)
        self.y     = y
        self.speed = speed
        self.alpha = alpha
        self.w     = random.randint(200, 400)
        self.h     = random.randint(40, 80)
    def update(self):
        self.x += self.speed
        if self.x > W + self.w: self.x = -self.w
    def draw(self, surf):
        s = pygame.Surface((self.w, self.h), pygame.SRCALPHA)
        for row in range(self.h):
            edge = min(row, self.h - row) / (self.h / 2)
            a    = int(self.alpha * edge)
            pygame.draw.line(s, (200, 210, 220, a), (0, row), (self.w, row))
        surf.blit(s, (int(self.x), int(self.y)))

class SunRay:
    def __init__(self, index, total):
        self.angle  = (index / total) * math.pi * 2
        self.length = random.randint(60, 120)
        self.width  = random.randint(8, 24)
        self.phase  = random.uniform(0, math.pi * 2)
    def draw(self, surf, cx, cy, t):
        pulse  = 0.7 + 0.3 * math.sin(t * 2 + self.phase)
        length = self.length * pulse
        ex     = cx + math.cos(self.angle) * length
        ey     = cy + math.sin(self.angle) * length
        s      = pygame.Surface((W, H), pygame.SRCALPHA)
        pygame.draw.line(s, (255, 220, 80, 40), (cx, cy), (int(ex), int(ey)), self.width)
        surf.blit(s)

class Star:
    def __init__(self):
        self.x      = random.randint(0, W)
        self.y      = random.randint(0, H // 2)
        self.size   = random.randint(1, 3)
        self.phase  = random.uniform(0, math.pi * 2)
    def draw(self, surf, t):
        brightness = int(180 + 75 * math.sin(t + self.phase))
        col = (brightness, brightness, brightness)
        pygame.draw.circle(surf, col, (self.x, self.y), self.size)


# ------------------------------------------------------------------ #
# Piko — DALL-E image frames                                           #
# ------------------------------------------------------------------ #

FRAMES_DIR  = Path(__file__).parent / "assets" / "piko_frames"
PIKO_SIZE   = 200    # render size on screen (px)
FRAME_RATE  = 6      # animation frames per second

# Fallback mood mapping for moods without a raw image
MOOD_FALLBACK = {
    "stormy": "rainy",
    "cloudy": "foggy",
    "telescope": "sunny",
}


def _load_frames(mood: str) -> list:
    """Load all 4 PIL frames for a mood, convert to pygame surfaces at PIKO_SIZE."""
    actual = MOOD_FALLBACK.get(mood, mood)
    frames = []
    for i in range(1, 5):
        p = FRAMES_DIR / f"{actual}_f{i}.png"
        if p.exists():
            from PIL import Image as PILImage
            pil = PILImage.open(p).convert("RGBA")
            # Center-crop to square
            w, h   = pil.size
            side   = min(w, h)
            left   = (w - side) // 2
            top    = (h - side) // 2
            pil    = pil.crop((left, top, left + side, top + side))
            pil    = pil.resize((PIKO_SIZE, PIKO_SIZE), PILImage.LANCZOS)
            # Remove background: erase bright + unsaturated (gray/white) pixels.
            # Piko's colors (brown, yellow, pink, black) are either dark or saturated
            # so they won't be touched.
            data = pil.load()
            for y in range(pil.height):
                for x in range(pil.width):
                    r, g, b, a = data[x, y]
                    brightness   = (r + g + b) / 3
                    saturation   = max(r, g, b) - min(r, g, b)
                    if brightness > 200 and saturation < 30:
                        data[x, y] = (r, g, b, 0)

            # PIL → pygame surface
            raw    = pil.tobytes()
            surf   = pygame.image.fromstring(raw, (PIKO_SIZE, PIKO_SIZE), "RGBA")
            frames.append(surf)
    return frames or None


class Piko:
    """Piko rendered from DALL-E raw frames with breathing, bob, and reaction FX."""

    def __init__(self):
        self.mood          = "sunny"
        self.phase         = 0.0
        self.frame_t       = 0.0
        self.frame_idx     = 0
        self.reaction      = None
        self.reaction_timer = 0
        self._cache: dict  = {}
        self._frames       = self._get_frames("sunny")

    def _get_frames(self, mood: str) -> list:
        if mood not in self._cache:
            frames = _load_frames(mood)
            self._cache[mood] = frames
        return self._cache[mood]

    def set_mood(self, mood: str):
        if mood != self.mood:
            self.mood      = mood
            self._frames   = self._get_frames(mood)
            self.frame_idx = 0

    def tap(self):
        self.reaction       = random.choice(["jump", "wiggle", "spin", "star_burst"])
        self.reaction_timer = int(FPS * 1.5)

    def update(self, dt: float):
        self.phase   += dt * 2.0
        self.frame_t += dt
        if self.frame_t >= 1.0 / FRAME_RATE:
            self.frame_t  = 0
            n = len(self._frames) if self._frames else 1
            self.frame_idx = (self.frame_idx + 1) % n
        if self.reaction_timer > 0:
            self.reaction_timer -= 1
        else:
            self.reaction = None

    def draw(self, surf):
        if not self._frames:
            return

        frame = self._frames[self.frame_idx % len(self._frames)]

        # ── Breathing bob ──
        bob   = math.sin(self.phase) * 5
        scale = 1.0
        angle = 0.0
        shake = 0

        # ── Reaction transforms ──
        if self.reaction == "jump":
            progress = self.reaction_timer / (FPS * 1.5)
            bob -= abs(math.sin(progress * math.pi)) * 40
        elif self.reaction == "wiggle":
            shake = int(math.sin(self.reaction_timer * 0.6) * 12)
        elif self.reaction == "spin":
            progress = 1 - self.reaction_timer / (FPS * 1.5)
            angle    = progress * 360
        elif self.reaction == "star_burst":
            scale = 1.0 + 0.12 * abs(math.sin(self.reaction_timer * 0.3))

        cx = PIKO_ZONE.centerx + shake
        cy = int(PIKO_ZONE.centery + bob)

        # Apply scale
        size = int(PIKO_SIZE * scale)
        if size != PIKO_SIZE:
            frame = pygame.transform.scale(frame, (size, size))

        # Apply rotation
        if angle:
            frame = pygame.transform.rotate(frame, angle)

        # Blit centred
        r = frame.get_rect(center=(cx, cy))
        surf.blit(frame, r)

        # ── Zzz overlay for sleeping ──
        if self.mood == "sleeping":
            for i, z in enumerate(["z", "Z", "Z"]):
                zf  = font(12 + i * 5)
                zs  = zf.render(z, True, (180, 180, 230))
                off = int(math.sin(self.phase + i) * 4)
                surf.blit(zs, (cx + PIKO_SIZE // 2 - 10 + i * 14,
                               cy - PIKO_SIZE // 2 - 5 - i * 18 + off))


# ------------------------------------------------------------------ #
# Info panel                                                           #
# ------------------------------------------------------------------ #

def draw_info(surf, weather, quote, hour):
    x = INFO_X

    # Panel background (subtle)
    panel = pygame.Surface((W - x - 10, H - 20), pygame.SRCALPHA)
    panel.fill((0, 0, 0, 60))
    surf.blit(panel, (x, 10))

    now      = datetime.now()
    is_night = hour < 6 or hour >= 22
    fg       = (220, 220, 255) if is_night else (240, 240, 255)
    dim      = (140, 140, 180) if is_night else (160, 180, 220)

    # ── Time ──
    tf = font(42)
    ts = tf.render(now.strftime("%H:%M"), True, (255, 220, 80))
    surf.blit(ts, (x + 10, 18))

    # ── Date ──
    df = font(16)
    ds = df.render(now.strftime("%A, %b %-d"), True, dim)
    surf.blit(ds, (x + 12, 72))

    # ── Divider ──
    pygame.draw.line(surf, (80, 80, 120), (x + 10, 96), (W - 15, 96), 1)

    # ── Weather ──
    temp_f = weather.get("temp_f")
    mood   = weather.get("mood", "sunny")
    WEATHER_EMOJI = {
        "sunny": "☀", "rainy": "🌧", "foggy": "🌫", "cold": "❄",
        "windy": "💨", "stormy": "⛈", "sleeping": "🌙", "cloudy": "☁",
    }
    emoji = WEATHER_EMOJI.get(mood, "☀")
    wf    = font(18)

    temp_str = f"{temp_f:.0f}°F" if temp_f else "--°F"
    ws = wf.render(f"{emoji}  {temp_str}  ·  {mood.capitalize()}", True, fg)
    surf.blit(ws, (x + 10, 108))

    # AQI
    aqi     = weather.get("aqi", "--")
    aqi_col = (80, 200, 80) if isinstance(aqi, int) and aqi < 50 else \
              (255, 200, 0) if isinstance(aqi, int) and aqi < 100 else (255, 80, 80)
    af = font(15)
    aq = af.render(f"AQI  {aqi}", True, aqi_col)
    surf.blit(aq, (x + 10, 134))

    # ── Divider ──
    pygame.draw.line(surf, (80, 80, 120), (x + 10, 158), (W - 15, 158), 1)

    # ── Quote ──
    q_text  = quote.get("q", "")
    q_auth  = quote.get("a", "")
    qf      = font(13)
    max_w   = W - x - 24
    words   = q_text.split()
    lines, line = [], ""
    for w in words:
        test = (line + " " + w).strip()
        if qf.size(test)[0] <= max_w:
            line = test
        else:
            if line: lines.append(line)
            line = w
    if line: lines.append(line)

    for i, l in enumerate(lines[:5]):
        qs = qf.render(l, True, fg)
        surf.blit(qs, (x + 10, 168 + i * 18))

    if q_auth:
        af2   = font(12)
        auth  = af2.render(f"— {q_auth}", True, dim)
        surf.blit(auth, (x + 14, 168 + len(lines[:5]) * 18 + 4))


# ------------------------------------------------------------------ #
# Data fetching                                                        #
# ------------------------------------------------------------------ #

def fetch_weather():
    try:
        r = requests.get(
            "https://api.open-meteo.com/v1/forecast"
            "?latitude=37.7749&longitude=-122.4194"
            "&current=temperature_2m,weathercode,windspeed_10m"
            "&temperature_unit=fahrenheit&windspeed_unit=mph&timezone=auto",
            timeout=5
        ).json()
        c = r.get("current", {})
        return {"temp_f": c.get("temperature_2m"), "code": c.get("weathercode", 0),
                "wind_mph": c.get("windspeed_10m", 0), "aqi": "--"}
    except:
        return {"temp_f": None, "code": 0, "wind_mph": 0, "aqi": "--"}

def fetch_quote():
    try:
        d = requests.get("https://zenquotes.io/api/random", timeout=5).json()
        return d[0] if d else {}
    except:
        return {"q": "The obstacle is the way.", "a": "Marcus Aurelius"}

def code_to_mood(code, wind, temp_f, cold_thr=50):
    if wind and wind >= 15: return "windy"
    if temp_f and temp_f < cold_thr: return "cold"
    if code == 0: return "sunny"
    if 1 <= code <= 3: return "sunny"
    if 45 <= code < 50: return "foggy"
    if 51 <= code < 68: return "rainy"
    if 71 <= code < 78: return "cold"
    if 80 <= code < 83: return "rainy"
    if 95 <= code < 100: return "stormy"
    return "sunny"


# ------------------------------------------------------------------ #
# Main                                                                 #
# ------------------------------------------------------------------ #

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--weather", default=None, choices=MOODS)
    parser.add_argument("--hour",    default=None, type=int)
    args = parser.parse_args()

    pygame.init()
    screen = pygame.display.set_mode((W, H))
    pygame.display.set_caption("Piko — LCD Simulator")
    clock  = pygame.time.Clock()

    # Particles
    rain   = [RainDrop()   for _ in range(80)]
    snow   = [SnowFlake()  for _ in range(60)]
    fog    = [FogLayer(random.randint(80, 260), random.uniform(0.2, 0.6), random.randint(60, 100))
              for _ in range(6)]
    rays   = [SunRay(i, 8) for i in range(8)]
    stars  = [Star()       for _ in range(60)]
    piko   = Piko()

    # Data
    print("Fetching weather and quote...")
    weather = fetch_weather()
    quote   = fetch_quote()
    weather["mood"] = code_to_mood(
        weather["code"], weather.get("wind_mph", 0), weather.get("temp_f")
    )

    mood_idx  = 0
    hour_idx  = 0
    HOURS     = [0, 6, 8, 12, 17, 19, 21]
    last_fetch = time.time()
    t          = 0.0

    # Apply CLI overrides
    if args.weather:
        weather["mood"] = args.weather
    if args.hour is not None:
        forced_hour = args.hour
    else:
        forced_hour = None

    running = True
    while running:
        dt    = clock.tick(FPS) / 1000
        t    += dt
        hour  = forced_hour if forced_hour is not None else datetime.now().hour
        mood  = weather["mood"]

        # Night override
        if hour < 6 or hour >= 22:
            mood = "sleeping"
        piko.set_mood(mood)

        # Refetch every 10 min
        if time.time() - last_fetch > 600:
            weather = fetch_weather()
            quote   = fetch_quote()
            weather["mood"] = code_to_mood(
                weather["code"], weather.get("wind_mph", 0), weather.get("temp_f")
            )
            last_fetch = time.time()

        # ── Events ──
        for event in pygame.event.get():
            if event.type == pygame.QUIT:
                running = False
            elif event.type == pygame.KEYDOWN:
                if event.key == pygame.K_q:
                    running = False
                elif event.key == pygame.K_r:
                    mood_idx         = (mood_idx + 1) % len(MOODS)
                    weather["mood"]  = MOODS[mood_idx]
                    forced_hour      = None
                elif event.key == pygame.K_t:
                    hour_idx    = (hour_idx + 1) % len(HOURS)
                    forced_hour = HOURS[hour_idx]
            elif event.type == pygame.MOUSEBUTTONDOWN:
                if PIKO_ZONE.collidepoint(event.pos):
                    piko.tap()

        # ── Draw background ──
        top_col, bot_col = get_sky_colors(hour)
        draw_gradient(screen, top_col, bot_col)

        # ── Weather FX ──
        if mood == "sleeping" or hour < 6 or hour >= 21:
            for s in stars:
                s.draw(screen, t)

        if mood == "sunny" and hour >= 6 and hour < 19:
            sun_x, sun_y = 80, 60
            pygame.draw.circle(screen, (255, 240, 80), (sun_x, sun_y), 28)
            pygame.draw.circle(screen, (255, 255, 160), (sun_x, sun_y), 22)
            for ray in rays:
                ray.draw(screen, sun_x, sun_y, t)

        elif mood == "rainy" or mood == "stormy":
            for drop in rain:
                drop.update()
                drop.draw(screen)
            if mood == "stormy" and int(t * 3) % 20 == 0:
                flash = pygame.Surface((W, H), pygame.SRCALPHA)
                flash.fill((255, 255, 220, 30))
                screen.blit(flash)

        elif mood == "foggy":
            for layer in fog:
                layer.update()
                layer.draw(screen)

        elif mood == "cold":
            for flake in snow:
                flake.update()
                flake.draw(screen)

        # ── Ground / horizon ──
        ground_col = (30, 50, 30) if hour >= 6 and hour < 21 else (15, 25, 15)
        pygame.draw.ellipse(screen, ground_col, (-100, H - 60, W + 200, 120))

        # ── Piko ──
        piko.update(dt)
        piko.draw(screen)

        # ── Info panel ──
        draw_info(screen, weather, quote, hour)

        # ── HUD hint ──
        hf  = font(10)
        hs  = hf.render("R: weather  T: time  Click Piko: react  Q: quit", True, (100, 100, 140))
        screen.blit(hs, (8, H - 16))

        pygame.display.flip()

    pygame.quit()


if __name__ == "__main__":
    main()
