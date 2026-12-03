from pathlib import Path
from PIL import Image, ImageDraw


ROOT = Path(__file__).resolve().parents[1]
OUT = ROOT / "Lofi/Resources/Settings/SettingsArtwork.xcassets/AppIcon.appiconset"
OUT.mkdir(parents=True, exist_ok=True)

SIZE = 1024
SCALE = 3
img = Image.new("RGB", (SIZE * SCALE, SIZE * SCALE), "#FFFFFF")
draw = ImageDraw.Draw(img)
navy = "#12346F"
gold = "#F2AD32"
stroke = 19 * SCALE


def xy(point):
    return tuple(round(value * SCALE) for value in point)


def line(points, fill=navy, width=stroke):
    draw.line([xy(point) for point in points], fill=fill, width=width, joint="curve")


def rounded_box(box, radius, fill):
    scaled = tuple(round(value * SCALE) for value in box)
    draw.rounded_rectangle(scaled, radius=radius * SCALE, fill=fill)


# Stopwatch top button and stem.
rounded_box((427, 116, 597, 176), 30, navy)
draw.rectangle((489 * SCALE, 167 * SCALE, 535 * SCALE, 235 * SCALE), fill=navy)

# Side pusher, set at the upper-right of the dial.
line([(751, 318), (808, 261)], width=21 * SCALE)
rounded_box((778, 230, 850, 286), 24, navy)

# Main stopwatch dial.
bounds = tuple(round(value * SCALE) for value in (164, 214, 860, 910))
draw.ellipse(bounds, outline=navy, width=stroke)

# Three simple open-bottom buildings, rising from a shared baseline.
line([(309, 786), (309, 606), (432, 561), (432, 786)], width=18 * SCALE)
line([(432, 786), (432, 478), (568, 438), (568, 786)], width=18 * SCALE)
line([(568, 786), (568, 592), (718, 631), (718, 786)], width=18 * SCALE)

# Small warm window marks, matching the selected lower-left reference.
windows = [
    (346, 656), (389, 656), (346, 713), (389, 713),
    (476, 539), (476, 599), (476, 659), (476, 719),
    (622, 657), (667, 657), (622, 713), (667, 713),
]
window_width, window_height = 17 * SCALE, 36 * SCALE
for x, y in windows:
    box = (x * SCALE, y * SCALE, x * SCALE + window_width, y * SCALE + window_height)
    draw.rounded_rectangle(box, radius=window_width // 2, fill=gold)

img = img.resize((SIZE, SIZE), Image.Resampling.LANCZOS)
img.save(OUT / "AppIcon.png", format="PNG", optimize=True)
(OUT / "Contents.json").write_text(
    '{\n  "images" : [\n    {\n      "filename" : "AppIcon.png",\n'
    '      "idiom" : "universal",\n      "platform" : "ios",\n'
    '      "size" : "1024x1024"\n    }\n  ],\n'
    '  "info" : {\n    "author" : "xcode",\n    "version" : 1\n  }\n}\n'
)
