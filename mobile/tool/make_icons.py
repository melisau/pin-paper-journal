"""Draws the Pin & Paper icon and writes every size the apps need.

A cream journal page with ruled lines, held by a gold pin, on the sage
brand colour (app/themes.css --primary #345c4b, dark --primary #d9ba83).

Run from the repo root:  python3 mobile/tool/make_icons.py
Writes: mobile/assets/branding, Android mipmaps, iOS AppIcon set, and the
web app/icon.png, app/apple-icon.png and app/favicon.ico.
"""
import json
import os
from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MOBILE = os.path.join(ROOT, "mobile")
S = 4096  # supersampled canvas; everything is drawn at 4x then reduced

SAGE = (52, 92, 75, 255)
SAGE_DEEP = (36, 54, 45, 255)
PAPER = (255, 250, 240, 255)
LINE = (190, 208, 212, 255)
MARGIN = (227, 183, 183, 255)
GOLD = (217, 186, 131, 255)
GOLD_DARK = (170, 135, 80, 255)


def page_layer(scale: float) -> Image.Image:
    """The page and pin, transparent around them, centred, sized by scale."""
    layer = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    w, h = int(S * 0.50 * scale), int(S * 0.62 * scale)
    page = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(page)
    r = int(w * 0.07)
    d.rounded_rectangle([0, 0, w - 1, h - 1], radius=r, fill=PAPER)
    # ruled lines and the red margin, like the web's lined paper
    top, step = int(h * 0.30), int(h * 0.105)
    for i in range(6):
        y = top + i * step
        d.line([(int(w * 0.10), y), (int(w * 0.90), y)], fill=LINE, width=max(2, int(w * 0.018)))
    d.line([(int(w * 0.22), int(h * 0.06)), (int(w * 0.22), int(h * 0.94))], fill=MARGIN, width=max(2, int(w * 0.014)))

    # soft shadow under the page
    shadow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    sx, sy = (S - w) // 2, (S - h) // 2 + int(S * 0.03 * scale)
    ImageDraw.Draw(shadow).rounded_rectangle([sx, sy + int(S * 0.02), sx + w, sy + h + int(S * 0.02)], radius=r, fill=(0, 0, 0, 90))
    shadow = shadow.filter(ImageFilter.GaussianBlur(S * 0.02))
    layer.alpha_composite(shadow)

    rotated = page.rotate(-6, resample=Image.BICUBIC, expand=True)
    layer.alpha_composite(rotated, ((S - rotated.width) // 2, (S - rotated.height) // 2 + int(S * 0.03 * scale)))

    # the pin, at the top of the page
    d = ImageDraw.Draw(layer)
    cx, cy = S // 2 + int(S * 0.02 * scale), (S - h) // 2 + int(S * 0.07 * scale)
    pr = int(S * 0.075 * scale)
    d.ellipse([cx - pr + int(pr * .15), cy - pr + int(pr * .25), cx + pr + int(pr * .15), cy + pr + int(pr * .25)], fill=(0, 0, 0, 70))
    d.ellipse([cx - pr, cy - pr, cx + pr, cy + pr], fill=GOLD_DARK)
    d.ellipse([cx - int(pr * .86), cy - int(pr * .92), cx + int(pr * .80), cy + int(pr * .74)], fill=GOLD)
    hr = int(pr * 0.28)
    d.ellipse([cx - int(pr * .45) - hr, cy - int(pr * .45) - hr, cx - int(pr * .45) + hr, cy - int(pr * .45) + hr], fill=(255, 243, 214, 255))
    return layer


def background(rounded: bool) -> Image.Image:
    bg = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(bg)
    if rounded:
        d.rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.22), fill=SAGE)
    else:
        d.rectangle([0, 0, S, S], fill=SAGE)
    # gentle vignette towards the bottom
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse([-S * .4, S * .45, S * 1.4, S * 1.9], fill=SAGE_DEEP[:3] + (70,))
    glow = glow.filter(ImageFilter.GaussianBlur(S * 0.18))
    mask = bg.getchannel("A")
    bg.alpha_composite(glow)
    bg.putalpha(mask)
    return bg


def full_icon(rounded: bool) -> Image.Image:
    icon = background(rounded)
    icon.alpha_composite(page_layer(1.0))
    return icon


def save(img: Image.Image, path: str, size: int, opaque: bool = False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    out = img.resize((size, size), Image.LANCZOS)
    if opaque:
        out = out.convert("RGB")
    out.save(path)


square = full_icon(rounded=False)
rounded = full_icon(rounded=True)
foreground = page_layer(0.72)  # adaptive icons crop to the central 66%

brand = os.path.join(MOBILE, "assets", "branding")
save(square, os.path.join(brand, "icon-1024.png"), 1024, opaque=True)
save(square, os.path.join(brand, "play-store-icon-512.png"), 512, opaque=True)
save(foreground, os.path.join(brand, "icon-foreground-1024.png"), 1024)

# Android: legacy launcher icons plus adaptive (API 26+) foreground.
res = os.path.join(MOBILE, "android", "app", "src", "main", "res")
for density, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    save(rounded, os.path.join(res, f"mipmap-{density}", "ic_launcher.png"), size)
    save(foreground, os.path.join(res, f"mipmap-{density}", "ic_launcher_foreground.png"), size * 108 // 48)
os.makedirs(os.path.join(res, "mipmap-anydpi-v26"), exist_ok=True)
with open(os.path.join(res, "mipmap-anydpi-v26", "ic_launcher.xml"), "w") as f:
    f.write('<?xml version="1.0" encoding="utf-8"?>\n'
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <background android:drawable="@color/ic_launcher_background" />\n'
            '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
            '    <monochrome android:drawable="@mipmap/ic_launcher_foreground" />\n'
            '</adaptive-icon>\n')
os.makedirs(os.path.join(res, "values"), exist_ok=True)
with open(os.path.join(res, "values", "ic_launcher_background.xml"), "w") as f:
    f.write('<?xml version="1.0" encoding="utf-8"?>\n<resources>\n'
            '    <color name="ic_launcher_background">#345C4B</color>\n</resources>\n')

# iOS: every size in the AppIcon set, opaque (App Store rejects alpha).
iconset = os.path.join(MOBILE, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
with open(os.path.join(iconset, "Contents.json")) as f:
    for image in json.load(f)["images"]:
        points = float(image["size"].split("x")[0])
        save(square, os.path.join(iconset, image["filename"]), round(points * int(image["scale"][0])), opaque=True)

# Web (Next.js app router file conventions).
app = os.path.join(ROOT, "app")
save(rounded, os.path.join(app, "icon.png"), 512)
save(square, os.path.join(app, "apple-icon.png"), 180, opaque=True)
rounded.resize((256, 256), Image.LANCZOS).save(os.path.join(app, "favicon.ico"), sizes=[(16, 16), (32, 32), (48, 48)])
print("icons written")
