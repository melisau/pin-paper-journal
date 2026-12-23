"""Draws the light on the paper and on the desk as pictures (needs Pillow and numpy).

A picture is drawn the same way on every phone and needs no gradient shader
while a journal opens. Run from mobile/: python3 tool/make_light.py
"""
import numpy as np
from PIL import Image


def ramp(t, colours, stops):
    """ARGB colours along t as straight-alpha floats, blended like Flutter does (premultiplied)."""
    c = np.array([[(v >> 16 & 255) / 255, (v >> 8 & 255) / 255, (v & 255) / 255, (v >> 24) / 255] for v in colours])
    c[:, :3] *= c[:, 3:]
    return np.stack([np.interp(t, stops, c[:, i]) for i in range(4)], -1)


def save(premultiplied, path):
    a = premultiplied[..., 3:]
    rgb = np.divide(premultiplied[..., :3], a, out=np.zeros_like(premultiplied[..., :3]), where=a > 0)
    picture = Image.fromarray(np.round(np.concatenate([rgb, a], -1) * 255).astype(np.uint8), 'RGBA')
    (picture.convert('RGB') if a.min() == 1 else picture).save(path, lossless=True, quality=100, method=6)


# Lamp light from the top left, with the dip toward the spine over it.
w, h = 400, 571
y, x = np.mgrid[0:h, 0:w]
u, v = (x + .5) / w * 2 - 1, (y + .5) / h * 2 - 1
along = np.array([2 * w, 1.6 * h])  # from (-1, -.8) to (1, .8)
t = ((u + 1) * w * along[0] + (v + .8) * h * along[1]) / (along @ along)
lamp = ramp(t, [0x3DFFF4DC, 0x00FFF4DC, 0x142B190F], [0, .45, 1])
dip = ramp((x + .5) / w, [0x612B190F, 0x3D2B190F, 0x212B190F, 0x102B190F, 0x062B190F, 0x002B190F, 0x002B190F, 0x122B190F], [0, .015, .04, .08, .14, .22, .93, 1])
save(dip + lamp * (1 - dip[..., 3:]), 'assets/paper/light.webp')

# The desk, lit from the upper left; it covers the screen.
w, h = 270, 600
y, x = np.mgrid[0:h, 0:w]
t = np.hypot(x + .5 - w * .35, y + .5 - h * .2) / (1.1 * w)
for name, colours in {'desk': [0xFF36524A, 0xFF1F3A33, 0xFF142822], 'desk-dark': [0xFF243D36, 0xFF182C27, 0xFF0F1E1A]}.items():
    save(ramp(t, colours, [0, .5, 1]), f'assets/paper/{name}.webp')
