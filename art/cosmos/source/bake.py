"""Recreate the static sky texture with Python 3, NumPy, Pillow and clang++.

    python3 bake.py [--size WIDTH] [--output PATH]

WIDTH is the equirectangular width (the height is half of it); the default is the shipped 8192.
The sun direction, the file name and the layout of the C++ output come from contract.json.
"""
import argparse
import struct
import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory
import numpy as np
from PIL import Image
import contract

here = Path(__file__).resolve().parent
FULL_WIDTH = 8192
HEADER = struct.Struct("<4s3I")

parser = argparse.ArgumentParser()
parser.add_argument("--size", type=int, default=FULL_WIDTH, help="image width in pixels (even, at least 16)")
parser.add_argument("--output", type=Path, default=here.parent / contract.SKY["output"])
args = parser.parse_args()
if args.size < 16 or args.size % 2:
    parser.error("--size must be an even number of at least 16")
width = args.size
height = width // 2
channels = contract.SKY["bake_channels"]
mask_channel = contract.SKY["star_mask_channel"]
rng = np.random.default_rng(8813)


def read_bake(raw):
    """Validate the C++ header, then return the (height, width, channels) pixel array."""
    magic, got_width, got_height, got_channels = HEADER.unpack_from(raw)
    expected = (contract.SKY["bake_header_magic"].encode(), width, height, channels)
    if (magic, got_width, got_height, got_channels) != expected:
        raise SystemExit(f"vault output header {(magic, got_width, got_height, got_channels)} != {expected}")
    payload = np.frombuffer(raw, dtype=np.uint8, offset=HEADER.size)
    if payload.size != width * height * channels:
        raise SystemExit(f"vault output has {payload.size} bytes, expected {width * height * channels}")
    return payload.reshape(height, width, channels).copy()


with TemporaryDirectory() as tmp:
    binary = Path(tmp) / "vault"
    (Path(tmp) / "contract.h").write_text(contract.cpp_header())
    subprocess.run(["clang++", "-std=c++17", "-O3", "-ffast-math", "-I", tmp, here / "vault.cpp", "-o", binary], check=True)
    data = read_bake(subprocess.run([binary, str(width), "0"], stdout=subprocess.PIPE, check=True).stdout)

# Isotropic stellar distribution, with a denser concentration along the dust plane.
for count, radius, scale, power in [(115000, 2, .54, 94), (14500, 3, .75, 185), (1650, 8, .90, 319), (107, 18, 1.2, 490)]:
    count = max(1, round(count * (width / FULL_WIDTH) ** 2))
    x = rng.random(count) * width
    lat = np.arcsin(rng.random(count) * 2 - 1)
    subset = count // 4
    lat[:subset] = .425 * np.sin(x[:subset]*2*np.pi/width - np.pi) + rng.normal(0,.10,subset)
    y = (.5 - lat / np.pi) * height
    colors = np.array([[.69, .83, 1], [.8,.87,1], [.59,.96,1], [1,.96,.9], [1,.78,.58], [.82,.8,1]])
    tints = colors[rng.choice(len(colors),count,p=[.26,.24,.07,.23,.12,.08])]
    lum = power * rng.uniform(.24,1.04,count)**1.38
    for i in range(0,count,2048):
        s=slice(i,i+2048)
        dx,dy=np.meshgrid(np.arange(-radius,radius+1),np.arange(-radius,radius+1))
        xp=(x[s,None].astype(int)+dx.flatten()[None,:]) % width
        yp=(y[s,None].astype(int)+dy.flatten()[None,:]).clip(0,height-1)
        xx=(xp-x[s,None]) * np.cos(lat[s,None])
        yy=yp-y[s,None]
        r=(xx**2+yy**2)**.5
        profile=np.exp(-.5*(r/scale)**2)
        if radius > 3:
            profile+=.115*np.exp(-r/(radius*.35))
        if radius > 8:
            profile+=.13*np.exp(-np.abs(xx)*2.5-np.abs(yy)*.16)+.09*np.exp(-np.abs(yy)*2.5-np.abs(xx)*.16)
        brightness = profile * lum[s,None] * data[yp,xp,mask_channel] / 255
        rgb = data[yp,xp,:3] + brightness[:,:,None]*tints[s,None,:]
        data[yp,xp,:3] = np.clip(rgb,0,255).astype(np.uint8)

Image.fromarray(data[:,:,:3]).save(args.output, quality=97, subsampling=0, optimize=True)
