"""Writes every Scraply icon size the apps need.

The artwork (a cream planner with a rose elastic band on a rose gradient)
lives in mobile/tool/icon-src/: square-1024.png (full bleed) and
foreground-1024.png (planner only, inside the adaptive-icon safe zone).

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

SRC = os.path.join(MOBILE, "tool", "icon-src")


def full_icon(rounded: bool) -> Image.Image:
    icon = Image.open(os.path.join(SRC, "square-1024.png")).convert("RGBA").resize((S, S), Image.LANCZOS)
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


square = full_icon(rounded=False)
rounded = full_icon(rounded=True)
foreground = Image.open(os.path.join(SRC, "foreground-1024.png")).convert("RGBA").resize((S, S), Image.LANCZOS)  # already scaled into the 66% safe zone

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
            '    <color name="ic_launcher_background">#8A4F5C</color>\n</resources>\n')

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
