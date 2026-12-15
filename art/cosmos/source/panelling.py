"""Create a repeatable carrier hull tile. R is paint value, G height, B gloss."""
from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import numpy as np

rng = np.random.default_rng(19345)
size = 1024
albedo = Image.new('L',(size,size),48)
draw = ImageDraw.Draw(albedo)
height = Image.new('L',(size,size),26)
depth = ImageDraw.Draw(height)
def chamfer(x,y,w,h,k):
    return [(x+k,y),(x+w-k,y),(x+w,y+k),(x+w,y+h-k),(x+w-k,y+h),(x+k,y+h),(x,y+h-k),(x,y+k)]

for ix in range(4):
    y=0
    while y < size:
        h=min(int(rng.choice([128,192,256,384,448])),size-y)
        w=256
        if ix in (1,2):
            h=min(256,size-y)
        x=ix*w
        cut=int(rng.choice([4,7,13,21]))
        value=int(rng.uniform(132,175))
        poly=chamfer(x+2,y+2,w-4,h-4,cut)
        draw.polygon(poly,fill=value,outline=102,width=2)
        depth.polygon(poly,fill=156)
        draw.line(poly[0:3],fill=193,width=2)
        draw.line(poly[4:7],fill=76,width=2)
        for xx in [x+14,x+w-14]:
            for yy in [y+14,y+h-14]:
                draw.ellipse((xx-3,yy-3,xx+3,yy+3),fill=89,outline=179)
                depth.ellipse((xx-3,yy-3,xx+3,yy+3),fill=98)
        if h>90:
            for xx in [x+42,x+w-66]:
                draw.rounded_rectangle((xx,y+6,xx+24,y+12),2,fill=79,outline=112)
                depth.rectangle((xx,y+6,xx+24,y+12),fill=80)
            if rng.random()<.35:
                poly=chamfer(x+20,y+30,206,h-60,8)
                draw.polygon(poly,fill=value-11,outline=89,width=2)
                depth.polygon(poly,fill=136,outline=58,width=2)
                for k in range(4):
                    yy=y+h-44-k*7
                    draw.rectangle((x+151,yy,x+206,yy+2),fill=84)
            if rng.random()<.3:
                for j in range(9):
                    draw.line((x+22+j*3,y+h-36,x+22+j*3,y+h-26),fill=int(rng.uniform(140,220)),width=1)
        y+=h
for _ in range(650):
    x,y=rng.uniform(0,size,2)
    draw.line((x,y,x+rng.uniform(-1,1),y+rng.uniform(2,78)),fill=int(rng.uniform(116,181)))
def grain(w,h):
    return np.asarray(Image.fromarray(rng.normal(0,1,(h,w)).astype('float32')).resize((size,size),Image.Resampling.BICUBIC))
v=np.asarray(albedo).astype('float32')
h=np.asarray(height.filter(ImageFilter.GaussianBlur(1))).astype('float32')
wear=grain(36,8)*4+grain(256,48)*3+grain(1024,1024)*6
gloss=grain(12,6)*21+grain(63,17)*15+grain(512,64)*9+wear*2
rgb=np.stack((v+wear,h+wear*.17,151+gloss),axis=-1)
Image.fromarray(rgb.clip(0,255).astype('uint8')).save(Path(__file__).resolve().parents[1]/'ceramic.png')
