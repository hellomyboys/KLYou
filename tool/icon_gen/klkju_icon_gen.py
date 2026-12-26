# -*- coding: utf-8 -*-
"""KLYou图标生成器：沿用 XDYou 原版结构，仅把文字换成 KLYou。

结构（512 基准坐标）：
  - 蓝色背景（Android 纯色 #0089DC / iOS 竖向渐变）
  - 白色圆角方框，右侧竖边中段留开口
  - 框内两条圆头横线（上短下长）
  - 中间粗斜体白色文字，右侧字母穿过开口略微出框
"""
import os
from PIL import Image, ImageDraw, ImageFont

FONT = r"C:/Windows/Fonts/arialbi.ttf"  # Arial Bold Italic，接近原版粗斜体无衬线
SS = 4  # 超采样倍数

# 两个版本的版式参数（512 基准）
STYLES = {
    "android": dict(
        frame=(75, 77, 432, 434), stroke=23, radius=62,
        gap=(400, 250, 445, 385),
        line1=(198, 133, 385, 155), line2=(123, 189, 385, 211),
        text=(110, 248, 433, 374),
    ),
    "ios": dict(
        frame=(66, 66, 445, 445), stroke=25, radius=66,
        gap=(405, 250, 450, 392),
        line1=(197, 125, 395, 149), line2=(118, 185, 395, 209),
        text=(105, 245, 445, 375),
    ),
}

ANDROID_BG = (0, 137, 220)
IOS_TOP = (99, 180, 245)
IOS_BOTTOM = (22, 102, 192)


def render_text_layer(text, box, size, weight=0, tracking=0):
    """渲染粗斜体文字，按目标框压缩到指定矩形（保持原版的窄体感）。

    weight: 额外描边加粗的像素数（相对 600 号字）
    tracking: 字符间额外间距（相对 600 号字，负数收紧）
    """
    k = SS * size / 512
    x0, y0, x1, y1 = [v * k for v in box]
    tw, th = int(x1 - x0), int(y1 - y0)
    font = ImageFont.truetype(FONT, 600)
    tmp = Image.new("L", (5000, 1400), 0)
    d = ImageDraw.Draw(tmp)
    if tracking == 0:
        d.text((500, 400), text, font=font, fill=255,
               stroke_width=weight, stroke_fill=255)
    else:
        cx = 500
        for ch in text:
            d.text((cx, 400), ch, font=font, fill=255,
                   stroke_width=weight, stroke_fill=255)
            cx += font.getlength(ch) + tracking
    bbox = tmp.getbbox()
    glyph = tmp.crop(bbox)
    glyph = glyph.resize((tw, th), Image.LANCZOS)
    layer = Image.new("L", (size * SS, size * SS), 0)
    layer.paste(glyph, (int(x0), int(y0)))
    return layer


def build_shape_mask(style, size, text="KLYou", weight=0, tracking=0):
    """白色图形层（不透明），尺寸 size*SS。"""
    s = STYLES[style]
    n = size * SS
    mask = Image.new("L", (n, n), 0)
    d = ImageDraw.Draw(mask)

    def sc(v):
        return v * SS * size // 512

    # 外框
    fx0, fy0, fx1, fy1 = [sc(v) for v in s["frame"]]
    d.rounded_rectangle((fx0, fy0, fx1, fy1), radius=sc(s["radius"]), fill=255)
    # 挖空内部
    st = sc(s["stroke"])
    d.rounded_rectangle(
        (fx0 + st, fy0 + st, fx1 - st, fy1 - st),
        radius=max(sc(s["radius"]) - st, 1), fill=0,
    )
    # 右侧开口
    gx0, gy0, gx1, gy1 = [sc(v) for v in s["gap"]]
    d.rectangle((gx0, gy0, gx1, gy1), fill=0)
    # 两条圆头横线
    for key in ("line1", "line2"):
        lx0, ly0, lx1, ly1 = [sc(v) for v in s[key]]
        r = (ly1 - ly0) // 2
        d.rounded_rectangle((lx0, ly0, lx1, ly1), radius=r, fill=255)
    # 文字
    text_mask = render_text_layer(text, s["text"], size, weight=weight, tracking=tracking)
    mask = Image.composite(Image.new("L", mask.size, 255), mask, text_mask)
    mask = Image.eval(mask, lambda v: v)
    # 合并文字（取并集）
    merged = Image.new("L", mask.size, 0)
    merged.paste(mask)
    from PIL import ImageChops
    merged = ImageChops.lighter(merged, text_mask)
    return merged


def compose(style, size, text="KLYou", bg="solid", weight=0, tracking=0):
    mask = build_shape_mask(style, size, text, weight=weight, tracking=tracking)
    n = size * SS
    if bg == "gradient":
        base = Image.new("RGB", (n, n))
        px = base.load()
        for y in range(n):
            t = y / max(n - 1, 1)
            c = tuple(int(eval("a") + (b - a) * t) for a, b in zip(IOS_TOP, IOS_BOTTOM))
            for x in range(n):
                px[x, y] = c
    else:
        base = Image.new("RGB", (n, n), ANDROID_BG)
    white = Image.new("RGB", (n, n), (255, 255, 255))
    out = Image.composite(white, base, mask)
    return out.resize((size, size), Image.LANCZOS)


def shape_only(style, size, text="KLYou", weight=0, tracking=0):
    """透明底白色图形（用于 adaptive icon 前景 / iOS 背景层）。"""
    mask = build_shape_mask(style, size, text, weight=weight, tracking=tracking)
    n = size * SS
    img = Image.new("RGBA", (n, n), (255, 255, 255, 0))
    white = Image.new("RGBA", (n, n), (255, 255, 255, 255))
    img = Image.composite(white, img, mask)
    return img.resize((size, size), Image.LANCZOS)


if __name__ == "__main__":
    out_dir = os.path.abspath(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "build", "icon_preview"))
    os.makedirs(out_dir, exist_ok=True)
    compose("android", 512).save(os.path.join(out_dir, "android_512.png"))
    compose("ios", 512, bg="gradient").save(os.path.join(out_dir, "ios_512.png"))
    compose("android", 1024).save(os.path.join(out_dir, "android_1024.png"))
    print("preview done")
