"""Writes every Scraply icon size the apps need.

The artwork (a journal standing open, cream pages on a rose ground) lives in
mobile/tool/icon-src/:
  square-1024.png      full bleed, for every size above SMALL px
  small-512.png        fewer, thicker pages, for sizes up to SMALL px
  foreground-1024.png  journal and its shadow only, inside the adaptive-icon safe zone
  monochrome-1024.png  white silhouette for Android themed icons
  favicon-512.png      flat version for the browser tab
components/brand-mark.tsx holds the same flat shape as an SVG for the site header.

Run from the repo root:  python3 mobile/tool/make_icons.py
Writes: mobile/assets/branding, Android mipmaps, iOS AppIcon set, and the
web app/icon.png, app/apple-icon.png and app/favicon.ico.
"""
import json
import os
from PIL import Image, ImageDraw

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
MOBILE = os.path.join(ROOT, "mobile")
S = 4096  # supersampled canvas; everything is drawn at 4x then reduced

SMALL = 48  # up to this many px the detailed pages blur together
SRC = os.path.join(MOBILE, "tool", "icon-src")


def source(name: str, size: int = S) -> Image.Image:
    return Image.open(os.path.join(SRC, name)).convert("RGBA").resize((size, size), Image.LANCZOS)


def full_icon(name: str, rounded: bool) -> Image.Image:
    icon = source(name)
    if rounded:
        mask = Image.new("L", (S, S), 0)
        ImageDraw.Draw(mask).rounded_rectangle([0, 0, S - 1, S - 1], radius=int(S * 0.22), fill=255)
        icon.putalpha(mask)
    return icon


def save(img: Image.Image, path: str, size: int, opaque: bool = False):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    out = img.resize((size, size), Image.LANCZOS)
    if opaque:
        out = out.convert("RGB")
    out.save(path)


square, square_small = (full_icon(n, rounded=False) for n in ("square-1024.png", "small-512.png"))
rounded, rounded_small = (full_icon(n, rounded=True) for n in ("square-1024.png", "small-512.png"))
foreground = source("foreground-1024.png")  # already scaled into the 66% safe zone
monochrome = source("monochrome-1024.png")

brand = os.path.join(MOBILE, "assets", "branding")
save(square, os.path.join(brand, "icon-1024.png"), 1024, opaque=True)
save(square, os.path.join(brand, "play-store-icon-512.png"), 512, opaque=True)
save(foreground, os.path.join(brand, "icon-foreground-1024.png"), 1024)

# Android: legacy launcher icons plus adaptive (API 26+) foreground and themed (API 33+) silhouette.
res = os.path.join(MOBILE, "android", "app", "src", "main", "res")
for density, size in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
    save(rounded if size > SMALL else rounded_small, os.path.join(res, f"mipmap-{density}", "ic_launcher.png"), size)
    save(foreground, os.path.join(res, f"mipmap-{density}", "ic_launcher_foreground.png"), size * 108 // 48)
    save(monochrome, os.path.join(res, f"mipmap-{density}", "ic_launcher_monochrome.png"), size * 108 // 48)
os.makedirs(os.path.join(res, "mipmap-anydpi-v26"), exist_ok=True)
with open(os.path.join(res, "mipmap-anydpi-v26", "ic_launcher.xml"), "w") as f:
    f.write('<?xml version="1.0" encoding="utf-8"?>\n'
            '<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">\n'
            '    <background android:drawable="@drawable/ic_launcher_background" />\n'
            '    <foreground android:drawable="@mipmap/ic_launcher_foreground" />\n'
            '    <monochrome android:drawable="@mipmap/ic_launcher_monochrome" />\n'
            '</adaptive-icon>\n')
with open(os.path.join(res, "drawable", "ic_launcher_background.xml"), "w") as f:
    f.write('<?xml version="1.0" encoding="utf-8"?>\n'
            '<!-- The rose ground of the full icon: darker at the top, lighter at the bottom. -->\n'
            '<shape xmlns:android="http://schemas.android.com/apk/res/android" android:shape="rectangle">\n'
            '    <gradient android:angle="90" android:startColor="#B66579" android:endColor="#915060" />\n'
            '</shape>\n')

# iOS: every size in the AppIcon set, opaque (App Store rejects alpha).
iconset = os.path.join(MOBILE, "ios", "Runner", "Assets.xcassets", "AppIcon.appiconset")
with open(os.path.join(iconset, "Contents.json")) as f:
    for image in json.load(f)["images"]:
        points = float(image["size"].split("x")[0])
        size = round(points * int(image["scale"][0]))
        save(square if size > SMALL else square_small, os.path.join(iconset, image["filename"]), size, opaque=True)

# Web (Next.js app router file conventions).
app = os.path.join(ROOT, "app")
save(rounded, os.path.join(app, "icon.png"), 512)
save(square, os.path.join(app, "apple-icon.png"), 180, opaque=True)
source("favicon-512.png", 256).save(os.path.join(app, "favicon.ico"), sizes=[(16, 16), (32, 32), (48, 48)])
print("icons written")
