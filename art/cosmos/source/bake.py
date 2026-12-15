"""Recreate the static sky texture with Python 3, NumPy, Pillow and clang++."""
from pathlib import Path
from tempfile import TemporaryDirectory
import subprocess
import numpy as np
from PIL import Image

here = Path(__file__).resolve().parent
width, height = 8192, 4096
rng = np.random.default_rng(8813)
with TemporaryDirectory() as tmp:
    binary = Path(tmp) / "vault"
    subprocess.run(["clang++", "-std=c++17", "-O3", "-ffast-math", here / "vault.cpp", "-o", binary], check=True)
    with (Path(tmp) / "light").open("wb") as out:
        subprocess.run([binary, str(width), "0"], stdout=out, check=True)
    data = np.fromfile(Path(tmp) / "light", dtype=np.uint8).reshape(height,width,4)

# Isotropic stellar distribution, with a denser concentration along the dust plane.
for count, radius, scale, power in [(115000, 2, .54, 94), (14500, 3, .75, 185), (1650, 8, .90, 319), (107, 18, 1.2, 490)]:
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
        brightness = profile * lum[s,None] * data[yp,xp,3] / 255
        rgb = data[yp,xp,:3] + brightness[:,:,None]*tints[s,None,:]
        data[yp,xp,:3] = np.clip(rgb,0,255).astype(np.uint8)

Image.fromarray(data[:,:,:3]).save(here.parent / 'firmament.jpg', quality=97, subsampling=0, optimize=True)
