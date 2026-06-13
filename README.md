# Piko

Pixel desk display powered by Raspberry Pi 5 + dual HUB75 LED matrix panels.
Mascot named **Piko** (Japanese: *pika* = sparkle) reacts to weather, sleeps at night,
wakes up for meteor showers, and shares a daily Stoic quote.

## Hardware

| Component | Details |
|---|---|
| Compute | Raspberry Pi 5 |
| Display | 2x HUB75 RGB LED matrix panels (32x64 each) |

## Scenes

| Scene | Content |
|---|---|
| Clock | Time + date |
| Weather | Current temp + condition + Piko in weather mood |
| Quote | Daily Stoic quote + Piko pointing |
| Astro | Night: Piko sleeping / Event: Piko with telescope |

## Piko Moods

| Mood | Trigger |
|---|---|
| sunny | Clear sky — sunglasses on, bouncing with sparkles |
| foggy | Fog — squinting + holding a lantern |
| rainy | Rain — dancing in the rain |
| cold | < 50F — layered up with hot cocoa |
| windy | > 15mph — arms out, carried by wind |
| sleeping | Nighttime 21:00-06:00 |
| telescope | Astro event detected |
| pointing | Quote scene (LLM-adaptive in v2) |

## Setup (Raspberry Pi 5)

```bash
# 1. Install rpi-rgb-led-matrix from source
git clone https://github.com/hzeller/rpi-rgb-led-matrix
cd rpi-rgb-led-matrix && make build-python PYTHON=$(which python3)
sudo make install-python PYTHON=$(which python3)

# 2. Install Piko dependencies
cd ~/Projects/piko
pip install -r requirements.txt

# 3. Configure
cp .env.example .env   # add API keys

# 4. Run (sudo required for GPIO)
sudo python main.py
```

## Project Structure

```
piko/
├── main.py              # Boot + scene loop
├── display.py           # rpi-rgb-led-matrix wrapper
├── config.yaml          # Location, timing, brightness schedule
├── scenes/              # One file per scene
├── piko/                # Sprite loader + mood mapping
├── data/                # Background fetcher + TTL cache
└── assets/sprites/      # <mood>.png sprite sheets (16px frames)
```

## APIs

| Data | API | Key |
|---|---|---|
| Weather | Open-Meteo | None |
| Quote | ZenQuotes | None |
| Astro events | NASA DONKI | None |
| Astronomy data | astronomyapi.com | Free tier |
| Quote mood | Claude API | Yes |
