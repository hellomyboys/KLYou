# -*- coding: utf-8 -*-
"""把 Android 各密度启动图改成圆角方形（透明角），观感更像应用图标。"""
import os
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'android', 'app', 'src', 'main', 'res'))
SIZES = {
    'drawable-mdpi': 128,
    'drawable-hdpi': 192,
    'drawable-xhdpi': 256,
    'drawable-xxhdpi': 384,
    'drawable-xxxhdpi': 512,
}

src = Image.open(os.path.join(ROOT, 'drawable-xxxhdpi/splash.png')).convert('RGBA')
for d, size in SIZES.items():
    p = os.path.join(ROOT, d, 'splash.png')
    im = Image.open(p).convert('RGBA').resize((size, size), Image.LANCZOS)
    mask = Image.new('L', (size * 4, size * 4), 0)
    dr = ImageDraw.Draw(mask)
    r = int(size * 4 * 0.22)
    dr.rounded_rectangle((0, 0, size * 4 - 1, size * 4 - 1), radius=r, fill=255)
    mask = mask.resize((size, size), Image.LANCZOS)
    im.putalpha(mask)
    im.save(p)
    print('rounded', d, size)
