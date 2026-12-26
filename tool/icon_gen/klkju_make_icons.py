# -*- coding: utf-8 -*-
"""生成KLYou全部图标产物（沿用 XDYou 原版结构，文字换为 KLYou）。"""
import os, sys, shutil
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import klkju_icon_gen as g
from PIL import Image

ROOT = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..'))
ASSETS = os.path.join(ROOT, 'assets')
WEIGHT, TRACKING = 6, -6

# 1) Android 应用内图标 / 启动图（纯色蓝底）
g.compose('android', 512, weight=WEIGHT, tracking=TRACKING).save(
    os.path.join(ASSETS, 'icon.png'))

# 2) iOS 图标（竖向渐变蓝底）
g.compose('ios', 512, bg='gradient', weight=WEIGHT, tracking=TRACKING).convert('RGB').save(
    os.path.join(ASSETS, 'Icon-App-iTunes.png'))

# 3) iOS 背景层（透明底白色图形，1024）
g.shape_only('ios', 1024, weight=WEIGHT, tracking=TRACKING).save(
    os.path.join(ASSETS, 'Icon-App-iTunes-Background.png'))

# 4) Android 自适应图标前景（1024 画布，图形缩到中心安全区）
shape = g.shape_only('android', 1024, weight=WEIGHT, tracking=TRACKING)
small = shape.resize((626, 626), Image.LANCZOS)
fg = Image.new('RGBA', (1024, 1024), (255, 255, 255, 0))
fg.paste(small, (196, 199), small)
fg.save(os.path.join(ROOT, 'assets', 'icon_foreground.png'))

print('icons generated')
for f in ['icon.png', 'Icon-App-iTunes.png', 'Icon-App-iTunes-Background.png', 'icon_foreground.png']:
    p = os.path.join(ASSETS, f)
    im = Image.open(p)
    print(' ', f, im.size, im.mode, os.path.getsize(p))
