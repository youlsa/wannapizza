# Usage: python3 art/make_slices.py art/pizza_orig.png resources/drawables 18,24,32,42,54,70,90,116
# Build crisp slice bitmaps (colour + grey "ghost") at several heights from pizza_orig.png.
import sys, os
from PIL import Image, ImageFilter, ImageEnhance, ImageOps
src, out = sys.argv[1], sys.argv[2]
heights = [int(h) for h in sys.argv[3].split(',')]
os.makedirs(out, exist_ok=True)
orig = Image.open(src).convert('RGBA')
orig = orig.crop(orig.getbbox())

def outlined(im, px):
    # Dark outline around the whole slice, px pixels wide at the source resolution.
    a = im.split()[3].point(lambda v: 255 if v > 40 else 0)
    grown = a.filter(ImageFilter.MaxFilter(px * 2 + 1)) if px > 0 else a
    base = Image.new('RGBA', im.size, (60, 30, 10, 0)); base.putalpha(grown)
    base.alpha_composite(im)
    return base

for h in heights:
    scale = orig.height / h
    # aim for ~1px outline at the target size
    pad = int(scale * 0.8)
    src_im = Image.new('RGBA', (orig.width + 2 * pad + 2, orig.height + 2 * pad + 2), (0, 0, 0, 0))
    src_im.paste(orig, (pad + 1, pad + 1))
    src_im = outlined(src_im, pad)
    w = round(src_im.width * h / src_im.height)
    rgb = src_im.convert('RGB'); a = src_im.split()[3]
    rgb = ImageEnhance.Color(rgb).enhance(1.25)
    rgb = ImageEnhance.Contrast(rgb).enhance(1.08)
    small = Image.merge('RGBA', (*rgb.split(), a)).resize((w, h), Image.LANCZOS)
    r, g, b, a = small.split()
    rgb = Image.merge('RGB', (r, g, b)).filter(ImageFilter.UnsharpMask(radius=0.8, percent=80, threshold=2))
    # 1-bit friendly alpha: snap near-transparent/opaque edges
    a = a.point(lambda v: 0 if v < 70 else (255 if v > 185 else v))
    col = Image.merge('RGBA', (*rgb.split(), a))
    col.save(f'{out}/slice{h}.png', optimize=True)
    # ghost: flat grey with a darker outline, readable on white and black backgrounds
    grey = ImageOps.grayscale(rgb).point(lambda v: 110 + v * 70 // 255)
    ghost = Image.merge('RGBA', (grey, grey, grey, a))
    ghost.save(f'{out}/ghost{h}.png', optimize=True)
    print(h, w)
