"""Generate tortotrack icons from the owner's logo (source is read-only).

Usage: python3 tools/make_icons.py <repo-root> <preview-dir> [--mono-only]
The source is the newest drawing, <repo-root>/Tortotrack-logo-v2.png. It stays
on the owner's machine and is git-ignored.
Needs Pillow + numpy. See assets/branding/README.md for the crop maths.
--mono-only regenerates just the Android 13 themed (monochrome) layer from
assets/branding/logo_centered.png, without needing the owner's source file.
"""
import sys, os
from PIL import Image, ImageDraw, ImageFilter, ImageChops
import numpy as np


def make_monochrome(repo, out):
    """Android 13 themed-icon layer: white shell silhouette, transparent bg.

    Source is logo_centered.png (its 1024 px side = the 66 dp safe zone, as
    for the foreground). Threshold every pixel that differs from the dark
    background (#20201F), fill enclosed holes, then cut out the bright inner
    details (cream shell lines, gold hand, orange ticks) so the shell clock
    stays recognisable. The outer outline is kept, so the silhouette does not
    shrink. Written per density at the 108 dp canvas size of the foreground.
    """
    bg = (32, 32, 31)
    m = np.array(Image.open(f'{repo}/assets/branding/logo_centered.png')
                 .convert('RGB')).astype(int)
    n = m.shape[0]
    shape = np.abs(m - np.array(bg)).sum(-1) > 20
    # Fill holes: flood the background from the border; all else is shell.
    img = Image.fromarray((shape * 255).astype('uint8'))
    pad = Image.new('L', (n + 2, n + 2), 0); pad.paste(img, (1, 1))
    ImageDraw.floodfill(pad, (0, 0), 128)
    full = np.array(pad)[1:-1, 1:-1] != 128
    # Interior = shell eroded by 15 px, i.e. away from the outer outline.
    inner = np.array(Image.fromarray((full * 255).astype('uint8'))
                     .filter(ImageFilter.MinFilter(31))) > 0
    bright = m[..., 0] > 170  # cream, gold and orange; the greens are R < 130
    mask = full & ~(bright & inner)
    alpha = Image.fromarray((mask * 255).astype('uint8'))
    # Place the 66 dp logo square in the 108 dp canvas (continuous box).
    big = 2 * n
    canvas = Image.new('L', (n + 2 * big,) * 2, 0); canvas.paste(alpha, (big, big))
    half = n / 2 * 108 / 66
    c = big + n / 2
    res = f'{repo}/android/app/src/main/res'
    for d, s in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144,
                 'xxxhdpi': 192}.items():
        f = s * 108 // 48
        a = canvas.resize((f, f), Image.LANCZOS, box=(c - half, c - half, c + half, c + half))
        icon = Image.new('RGBA', (f, f), (255, 255, 255, 0)); icon.putalpha(a)
        os.makedirs(f'{res}/drawable-{d}', exist_ok=True)
        icon.save(f'{res}/drawable-{d}/ic_launcher_monochrome.png', optimize=True)
    # Preview: the xxxhdpi layer tinted like a themed launcher, plus masks.
    a = Image.open(f'{res}/drawable-xxxhdpi/ic_launcher_monochrome.png').split()[3]
    s = a.width; px = s * 72 // 108; o = (s - px) // 2
    a = a.crop((o, o, o + px, o + px))
    pv = Image.new('RGB', (3 * (px + 24) + 24 + 3 * 72, px + 48), (60, 60, 60))
    for i, (bgc, fg) in enumerate([((214, 232, 220), (25, 70, 45)),
                                   ((30, 50, 40), (190, 230, 205)),
                                   ((0, 0, 0), (255, 255, 255))]):
        circ = Image.new('L', (px, px), 0)
        ImageDraw.Draw(circ).ellipse([0, 0, px - 1, px - 1], fill=255)
        tile = Image.new('RGB', (px, px), bgc)
        tile.paste(Image.new('RGB', (px, px), fg), mask=a)
        pv.paste(tile, (24 + i * (px + 24), 24), circ)
    x = 24 + 3 * (px + 24)
    for sz in (64, 48, 24):  # small sizes as a launcher would draw them
        t = Image.new('RGB', (sz, sz), (214, 232, 220))
        t.paste(Image.new('RGB', (sz, sz), (25, 70, 45)), mask=a.resize((sz, sz), Image.LANCZOS))
        pv.paste(t, (x, 24)); x += sz + 8
    os.makedirs(out, exist_ok=True)
    pv.save(f'{out}/mono_preview.png')


if len(sys.argv) > 3 and sys.argv[3] == '--mono-only':
    make_monochrome(sys.argv[1], sys.argv[2])
    sys.exit(0)

REPO = sys.argv[1]
OUT = sys.argv[2]  # preview dir
SRC = f'{REPO}/Tortotrack-logo-v2.png'
BG = (32, 32, 31)
PAD = 400  # padding so expanded boxes stay inside the canvas

os.makedirs(OUT, exist_ok=True)
src = Image.open(SRC).convert('RGBA')
assert src.size == (500, 500)
rgb = Image.new('RGB', src.size, BG); rgb.paste(src, mask=src.split()[3])
# Continuous coords (pixel i spans [i, i+1)): centre and size of the drawing.
_ys, _xs = np.nonzero(np.abs(np.array(rgb).astype(int) - np.array(BG)).sum(-1) > 30)
X0, X1, Y0, Y1 = _xs.min(), _xs.max() + 1, _ys.min(), _ys.max() + 1
CX, CY = (X0 + X1) / 2, (Y0 + Y1) / 2
# Square icons (legacy, Linux): 5 % margin beside the longer side.
HALF = max(X1 - X0, Y1 - Y0) / 2 / 0.9
# Adaptive icon: the farthest point touches the 66 dp safe circle, so no
# launcher mask can cut into the drawing.
SAFE_HALF = float(np.hypot(_xs + 0.5 - CX, _ys + 0.5 - CY).max()) + 1
canvas = Image.new('RGB', (500 + 2 * PAD,) * 2, BG); canvas.paste(rgb, (PAD, PAD))


def render(size, half=HALF):
    box = (CX - half + PAD, CY - half + PAD, CX + half + PAD, CY + half + PAD)
    return canvas.resize((size, size), Image.LANCZOS, box=box)


res = f'{REPO}/android/app/src/main/res'
os.makedirs(f'{REPO}/assets/branding', exist_ok=True)
render(1024, SAFE_HALF).save(f'{REPO}/assets/branding/logo_centered.png', optimize=True)
os.makedirs(f'{REPO}/linux/runner/resources', exist_ok=True)
render(256).save(f'{REPO}/linux/runner/resources/app_icon.png', optimize=True)
for d, s in {'mdpi': 48, 'hdpi': 72, 'xhdpi': 96, 'xxhdpi': 144, 'xxxhdpi': 192}.items():
    render(s).save(f'{res}/mipmap-{d}/ic_launcher.png', optimize=True)
    f = s * 108 // 48  # 108dp foreground canvas
    os.makedirs(f'{res}/drawable-{d}', exist_ok=True)
    # SAFE_HALF maps to 33 dp of the 108 dp canvas
    render(f, SAFE_HALF * 108 / 66).save(f'{res}/drawable-{d}/ic_launcher_foreground.png', optimize=True)
make_monochrome(REPO, OUT)  # Android 13 themed icon, from logo_centered.png

# ---- verification -------------------------------------------------------
print(f'bbox x {X0}-{X1} y {Y0}-{Y1}, centre ({CX}, {CY}), HALF {HALF:.1f}, SAFE_HALF {SAFE_HALF:.1f}')
m = np.array(render(1024, SAFE_HALF)).astype(int)
ys, xs = np.nonzero(np.abs(m - np.array(BG)).sum(-1) > 30)
rad = np.hypot(xs + 0.5 - 512, ys + 0.5 - 512).max()
print(f'max content radius = {rad/1024*66:.1f} dp (safe: 33 dp)')
print('legacy modes:', {d: Image.open(f'{res}/mipmap-{d}/ic_launcher.png').mode for d in ['mdpi', 'xxxhdpi']})
print('corner pixel', m[0, 0], m[1023, 1023])

# ---- previews ------------------------------------------------------------
sizes = [192, 144, 96, 72, 48, 32, 24, 16]
W = sum(sizes) + 20 * (len(sizes) + 1)
im = Image.new('RGB', (W, 444), (128, 128, 128))
for row, bgc in enumerate([(245, 245, 245), (20, 20, 20)]):
    ImageDraw.Draw(im).rectangle([0, row * 222, W, row * 222 + 221], fill=bgc)
    x = 20
    for s in sizes:
        im.paste(render(s), (x, row * 222 + 15)); x += s + 20
im.save(f'{OUT}/icon_preview.png')
# 4x nearest-neighbour zoom of small sizes so they can be inspected
z = Image.new('RGB', (48*4 + 24*4 + 16*4 + 80, 48*4 + 40), (245, 245, 245)); x = 20
for s in [48, 24, 16]:
    z.paste(render(s).resize((s*4, s*4), Image.NEAREST), (x, 20)); x += s*4 + 20
z.save(f'{OUT}/icon_small_zoom.png')


def masked(shape, px=192):
    # launcher shows the central 72dp of the 108dp foreground, then masks it
    f = render(int(px * 108 / 72), SAFE_HALF * 108 / 66)
    o = (f.width - px) // 2
    v = f.crop((o, o, o + px, o + px))
    a = Image.new('L', (px, px), 0); d = ImageDraw.Draw(a)
    if shape == 'circle':
        d.ellipse([0, 0, px - 1, px - 1], fill=255)
    elif shape == 'squircle':
        yy, xx = np.mgrid[0:px, 0:px]; n = 5
        u = np.abs((xx + 0.5 - px/2) / (px/2)) ** n + np.abs((yy + 0.5 - px/2) / (px/2)) ** n
        a = Image.fromarray(((u <= 1) * 255).astype('uint8'))
    elif shape == 'rounded':
        d.rounded_rectangle([0, 0, px - 1, px - 1], radius=px // 5, fill=255)
    elif shape == 'teardrop':
        d.ellipse([0, 0, px - 1, px - 1], fill=255); d.rectangle([px//2, px//2, px, px], fill=255)
    out = Image.new('RGBA', (px, px)); out.paste(v, mask=a); return out


shapes = ['circle', 'squircle', 'rounded', 'teardrop']
W = 4 * 192 + 5 * 24
im = Image.new('RGB', (W, 3 * 216), (0, 0, 0))
for r_, wc in enumerate([(240, 240, 240), (25, 25, 25), (70, 110, 160)]):
    ImageDraw.Draw(im).rectangle([0, r_ * 216, W, r_ * 216 + 215], fill=wc)
    for i, s in enumerate(shapes):
        mk = masked(s)
        im.paste(mk, (24 + i * 216, r_ * 216 + 12), mk)
im.save(f'{OUT}/icon_masks_wallpapers.png')
f = Image.open(f'{res}/drawable-xxxhdpi/ic_launcher_foreground.png').convert('RGB')
d = ImageDraw.Draw(f); s = f.width
for dp, col in [(66, (0, 255, 0)), (72, (255, 0, 0))]:
    rr = s * dp / 108 / 2; d.ellipse([s/2-rr, s/2-rr, s/2+rr, s/2+rr], outline=col, width=2)
f.save(f'{OUT}/icon_safezone_overlay.png')
