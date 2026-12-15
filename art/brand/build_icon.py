#!/usr/bin/env python3
"""Generate the Vesperwake app icon (1024x1024 PNG, transparent corners).

Source of truth for the icon geometry. Run from anywhere:
    python3 art/brand/build_icon.py
Then rebuild the .icns (see README note at bottom of this file).
Requires only Pillow (free, local).
"""
import math
import os
from PIL import Image, ImageDraw, ImageFilter, ImageChops

HERE = os.path.dirname(os.path.abspath(__file__))
OUT_PNG = os.path.join(HERE, "vesperwake_icon_1024.png")

OUT = 1024          # final size
S = 2               # supersample factor
W = OUT * S

# Palette
NAVY_TOP = (24, 46, 86)
NAVY_BOTTOM = (5, 11, 26)
IVORY = (244, 239, 226)
IVORY_SHADE = (34, 52, 84)      # shading overlay on the starboard half
TURQUOISE = (52, 232, 212)
TURQUOISE_HOT = (190, 255, 246)
ORANGE = (255, 138, 61)
ORANGE_HOT = (255, 206, 150)


def P(x, y):
    """1024-unit design coordinates -> supersampled pixel coordinates."""
    return (x * S, y * S)


def polyP(points):
    return [P(x, y) for x, y in points]


# ---------------------------------------------------------------- squircle
def squircle_points(cx, cy, half, n=5.0, steps=720):
    pts = []
    for i in range(steps):
        t = 2 * math.pi * i / steps
        c, s = math.cos(t), math.sin(t)
        x = cx + half * math.copysign(abs(c) ** (2 / n), c)
        y = cy + half * math.copysign(abs(s) ** (2 / n), s)
        pts.append((x * S, y * S))
    return pts


squircle = Image.new("L", (W, W), 0)
ImageDraw.Draw(squircle).polygon(squircle_points(512, 512, 412), fill=255)

# ---------------------------------------------------------------- background
bg = Image.new("RGB", (W, W), NAVY_TOP)
bgd = ImageDraw.Draw(bg)
for y in range(W):
    t = y / (W - 1)
    c = tuple(round(NAVY_TOP[i] + (NAVY_BOTTOM[i] - NAVY_TOP[i]) * t) for i in range(3))
    bgd.line([(0, y), (W, y)], fill=c)

# soft radial lift behind the ship, upper centre
glow_bg = Image.new("L", (W, W), 0)
ImageDraw.Draw(glow_bg).ellipse([P(212, 170), P(812, 730)], fill=70)
glow_bg = glow_bg.filter(ImageFilter.GaussianBlur(120 * S / 2))
bg = Image.composite(Image.new("RGB", (W, W), (46, 84, 138)), bg, glow_bg)

canvas = Image.new("RGBA", (W, W), (0, 0, 0, 0))
canvas.paste(bg.convert("RGBA"), (0, 0), squircle)

# ---------------------------------------------------------------- orbital arc
orbit = Image.new("L", (W, W), 0)
ImageDraw.Draw(orbit).ellipse(
    [P(512 - 392, 512 - 128), P(512 + 392, 512 + 128)], outline=255, width=9 * S
)
orbit = orbit.rotate(-16, resample=Image.BICUBIC, center=(W / 2, W / 2))
orbit_layer = Image.new("RGBA", (W, W), (150, 240, 232, 0))
orbit_layer.putalpha(orbit.point(lambda v: int(v * 0.55)))
orbit_mask = Image.new("L", (W, W), 0)
orbit_mask.paste(squircle, (0, 0))
orbit_layer.putalpha(ImageChops.multiply(orbit_layer.getchannel("A"), orbit_mask))
canvas.alpha_composite(orbit_layer)

# ---------------------------------------------------------------- ship geometry
RIGHT = [
    (512, 172),   # nose
    (536, 300),
    (566, 372),   # shoulder
    (842, 628),   # wing tip (leading)
    (806, 664),   # wing tip (trailing)
    (676, 650),
    (600, 612),   # wing root trailing edge
    (574, 700),
    (540, 778),   # tail
    (512, 752),   # tail centre notch
]
FULL = RIGHT + [(1024 - x, y) for (x, y) in reversed(RIGHT[1:-1])]

ship_mask = Image.new("L", (W, W), 0)
ImageDraw.Draw(ship_mask).polygon(polyP(FULL), fill=255)

# drop shadow for separation from the orbit and background
shadow = ship_mask.filter(ImageFilter.GaussianBlur(16 * S))
shadow_layer = Image.new("RGBA", (W, W), (2, 6, 16, 0))
shadow_layer.putalpha(shadow.point(lambda v: int(v * 0.6)))
canvas.alpha_composite(ImageChops.offset(shadow_layer, 0, 14 * S))

# ---------------------------------------------------------------- engine glow
ENGINES = [
    [(512, 748), (512, 884)],
    [(470, 740), (470, 846)],
    [(554, 740), (554, 846)],
]
glow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
gd = ImageDraw.Draw(glow)
for a, b in ENGINES:
    gd.line(polyP([a, b]), fill=TURQUOISE + (255,), width=26 * S)
# orange canopy glow
gd.ellipse([P(512 - 26, 430 - 70), P(512 + 26, 430 + 70)], fill=ORANGE + (255,))
glow_blur = glow.filter(ImageFilter.GaussianBlur(20 * S))
glow_blur.putalpha(glow_blur.getchannel("A").point(lambda v: int(v * 0.85)))
canvas.alpha_composite(glow_blur)

# ---------------------------------------------------------------- ship body
body = Image.new("RGBA", (W, W), IVORY + (0,))
body.putalpha(ship_mask)
canvas.alpha_composite(body)

# starboard half shading (depth without extra detail)
half = Image.new("L", (W, W), 0)
ImageDraw.Draw(half).rectangle([P(512, 0), (W, W)], fill=255)
shade_mask = ImageChops.multiply(ship_mask, half)
shade_mask = shade_mask.point(lambda v: int(v * 0.12))
shade = Image.new("RGBA", (W, W), IVORY_SHADE + (0,))
shade.putalpha(shade_mask)
canvas.alpha_composite(shade)

# ---------------------------------------------------------------- crisp accents
accents = Image.new("RGBA", (W, W), (0, 0, 0, 0))
ad = ImageDraw.Draw(accents)
# engine cores
for a, b in ENGINES:
    ad.line(polyP([a, b]), fill=TURQUOISE_HOT + (255,), width=8 * S)
    # round caps
    for x, y in (a, b):
        r = 4 * S
        ad.ellipse([x * S - r, y * S - r, x * S + r, y * S + r], fill=TURQUOISE_HOT + (255,))
# orange cockpit sliver
ad.ellipse([P(512 - 15, 430 - 56), P(512 + 15, 430 + 56)], fill=ORANGE + (255,))
ad.ellipse([P(512 - 6, 430 - 30), P(512 + 6, 430 - 2)], fill=ORANGE_HOT + (255,))
canvas.alpha_composite(accents)

# ---------------------------------------------------------------- finishing
# hairline inner rim on the squircle for a crisp edge
rim = Image.new("L", (W, W), 0)
ImageDraw.Draw(rim).polygon(squircle_points(512, 512, 412), outline=255, width=3 * S)
rim_layer = Image.new("RGBA", (W, W), (200, 225, 255, 0))
rim_layer.putalpha(rim.point(lambda v: int(v * 0.16)))
canvas.alpha_composite(rim_layer)

# apply squircle as the final alpha so corners are fully transparent
final_alpha = ImageChops.multiply(canvas.getchannel("A"), squircle)
canvas.putalpha(final_alpha)

out = canvas.resize((OUT, OUT), Image.LANCZOS)
out.save(OUT_PNG, "PNG", optimize=True)
print("wrote", OUT_PNG, out.size, out.mode)

# README note:
# iconset: sips -z <px> <px> vesperwake_icon_1024.png --out <name>.png for each size, then
#          iconutil -c icns <dir>.iconset -o vesperwake_icon.icns
