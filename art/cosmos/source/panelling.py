"""Create a repeatable carrier hull tile. The channel map and file name come from contract.json.

    python3 panelling.py [--size PIXELS] [--output PATH]

The layout is authored on a 1024 unit tile and scaled to PIXELS (default 1024, the shipped size).
"""
import argparse
import math
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import numpy as np
import contract

DESIGN = 1024
here = Path(__file__).resolve().parent
parser = argparse.ArgumentParser()
parser.add_argument("--size", type=int, default=DESIGN, help="tile edge in pixels (a multiple of the column count)")
parser.add_argument("--output", type=Path, default=here.parent / contract.PANELS["output"])
args = parser.parse_args()
columns = contract.PANELS["columns"]
if args.size < 16 * columns or args.size % columns:
    parser.error(f"--size must be a multiple of {columns} and at least {16 * columns}")
size = args.size
scale = size / DESIGN


def S(v):
    """Design units to pixels, rounded to the nearest pixel."""
    return int(round(v * scale))


def pts(points):
    """Scale polygon points. The extreme edges snap inward to whole pixels, so every panel keeps its
    margin and the tile still repeats seamlessly when it is smaller than the design size."""
    low = [min(p[axis] for p in points) for axis in (0, 1)]
    high = [max(p[axis] for p in points) for axis in (0, 1)]
    out = []
    for p in points:
        q = []
        for axis in (0, 1):
            v = p[axis]
            if v == low[axis]:
                q.append(math.ceil(v * scale))
            elif v == high[axis]:
                q.append(math.floor((v + 1) * scale) - 1)
            else:
                q.append(S(v))
        out.append(tuple(q))
    # Features thinner than a pixel stay one pixel instead of inverting.
    for axis in (0, 1):
        start = math.ceil(low[axis] * scale)
        out = [tuple(max(c, start) if i == axis and p[axis] == high[axis] else c for i, c in enumerate(q))
               for p, q in zip(points, out)]
    return out


def width(v):
    return max(1, S(v))


rng = np.random.default_rng(19345)
albedo = Image.new('L', (size, size), 48)
draw = ImageDraw.Draw(albedo)
height = Image.new('L', (size, size), 26)
depth = ImageDraw.Draw(height)


def chamfer(x, y, w, h, k):
    return [(x+k,y),(x+w-k,y),(x+w,y+k),(x+w,y+h-k),(x+w-k,y+h),(x+k,y+h),(x,y+h-k),(x,y+k)]


def ellipse(d, cx, cy, r, **style):
    d.ellipse(sum(pts([(cx - r, cy - r), (cx + r, cy + r)]), ()), **style)


column_width = DESIGN // columns
for ix in range(columns):
    y = 0
    while y < DESIGN:
        h = min(int(rng.choice([128,192,256,384,448])), DESIGN - y)
        w = column_width
        if ix in (1, 2):
            h = min(256, DESIGN - y)
        x = ix * w
        cut = int(rng.choice([4,7,13,21]))
        value = int(rng.uniform(132,175))
        poly = chamfer(x+2, y+2, w-4, h-4, cut)
        sp = pts(poly)
        draw.polygon(sp, fill=value, outline=102, width=width(2))
        depth.polygon(sp, fill=156)
        draw.line(sp[0:3], fill=193, width=width(2))
        draw.line(sp[4:7], fill=76, width=width(2))
        for xx in [x+14, x+w-14]:
            for yy in [y+14, y+h-14]:
                ellipse(draw, xx, yy, 3, fill=89, outline=179)
                ellipse(depth, xx, yy, 3, fill=98)
        if h > 90:
            for xx in [x+42, x+w-66]:
                draw.rounded_rectangle(sum(pts([(xx, y+6), (xx+24, y+12)]), ()), S(2), fill=79, outline=112)
                depth.rectangle(sum(pts([(xx, y+6), (xx+24, y+12)]), ()), fill=80)
            if rng.random() < .35:
                poly = chamfer(x+20, y+30, 206, h-60, 8)
                sp = pts(poly)
                draw.polygon(sp, fill=value-11, outline=89, width=width(2))
                depth.polygon(sp, fill=136, outline=58, width=width(2))
                for k in range(4):
                    yy = y+h-44-k*7
                    draw.rectangle(sum(pts([(x+151, yy), (x+206, yy+2)]), ()), fill=84)
            if rng.random() < .3:
                for j in range(9):
                    draw.line(sum(pts([(x+22+j*3, y+h-36), (x+22+j*3, y+h-26)]), ()),
                              fill=int(rng.uniform(140,220)), width=width(1))
        y += h
for _ in range(650):
    x, y = rng.uniform(0, DESIGN, 2)
    # Scratches keep fractional coordinates, as authored.
    x1, y1 = x+rng.uniform(-1,1), y+rng.uniform(2,78)
    draw.line((x*scale, y*scale, x1*scale, y1*scale), fill=int(rng.uniform(116,181)))


def grain(w, h):
    return np.asarray(Image.fromarray(rng.normal(0,1,(h,w)).astype('float32')).resize((size,size),Image.Resampling.BICUBIC))


v = np.asarray(albedo).astype('float32')
h = np.asarray(height.filter(ImageFilter.GaussianBlur(scale))).astype('float32')
wear = grain(36,8)*4 + grain(256,48)*3 + grain(1024,1024)*6
gloss = grain(12,6)*21 + grain(63,17)*15 + grain(512,64)*9 + wear*2
planes = {"paint": v+wear, "height": h+wear*.17, "gloss": 151+gloss}
channel_of = contract.PANELS["channels"]
assert sorted(channel_of.values()) == [0, 1, 2], "contract.json must map paint, height and gloss to distinct RGB channels"
rgb = np.stack([planes[name] for name, _ in sorted(channel_of.items(), key=lambda item: item[1])], axis=-1)
Image.fromarray(rgb.clip(0,255).astype('uint8')).save(args.output)
