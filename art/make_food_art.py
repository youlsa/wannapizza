# Usage: python3 art/make_food_art.py
# Builds every food bitmap from art/<food>_orig.png:
#   resources/drawables/<food><h>.png   colour, 15 colours + transparent (4 bits per pixel)
#   resources/drawables/<food>g<h>.png  grey "ghost" for the part not yet earned, 3 greys +
#                                       transparent (2 bits per pixel)
# One more palette entry doubles the size: transparency takes a slot of its own.
# Pizza goes in resources/, the other foods in resources-foods/ (left out of the 16 KB
# Connect IQ 1.x devices, see monkey.jungle), and pizza flattened onto white in
# resources-ciq1/ (CIQ 1.x has no transparency). Writes the drawables.xml files (with explicit palettes, which keep the .prg small) and
# source/FoodArt.mc (sizes, aspect ratios and resource lookup).
import os
from PIL import Image, ImageFilter, ImageEnhance, ImageOps

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
FOODS = ['pizza', 'beer', 'ramen', 'chicken']        # order = the "food" setting's values
HEIGHTS = [18, 24, 32, 42, 54, 70, 90]
GREYS = [(0x60, 0x60, 0x60), (0x88, 0x88, 0x88), (0xB0, 0xB0, 0xB0)]
OUT = os.path.join(ROOT, 'resources', 'drawables')
OUT1 = os.path.join(ROOT, 'resources-ciq1', 'drawables')
OUTF = os.path.join(ROOT, 'resources-foods', 'drawables')


def rgb565(c):
    # Colours that a 16-bit display shows exactly; other palettes are not packed.
    return (c[0] & 0xF8, c[1] & 0xFC, c[2] & 0xF8)


def outlined(im, px):
    a = im.split()[3].point(lambda v: 255 if v > 40 else 0)
    grown = a.filter(ImageFilter.MaxFilter(px * 2 + 1)) if px > 0 else a
    base = Image.new('RGBA', im.size, (60, 30, 10, 0))
    base.putalpha(grown)
    base.alpha_composite(im)
    return base


def render(orig, h):
    scale = orig.height / h
    pad = int(scale * 0.8)
    im = Image.new('RGBA', (orig.width + 2 * pad + 2, orig.height + 2 * pad + 2), (0, 0, 0, 0))
    im.paste(orig, (pad + 1, pad + 1))
    im = outlined(im, pad)
    w = round(im.width * h / im.height)
    rgb, a = im.convert('RGB'), im.split()[3]
    rgb = ImageEnhance.Color(rgb).enhance(1.25)
    rgb = ImageEnhance.Contrast(rgb).enhance(1.08)
    small = Image.merge('RGBA', (*rgb.split(), a)).resize((w, h), Image.LANCZOS)
    r, g, b, a = small.split()
    rgb = Image.merge('RGB', (r, g, b)).filter(ImageFilter.UnsharpMask(radius=0.8, percent=80, threshold=2))
    a = a.point(lambda v: 255 if v >= 110 else 0)      # palettes need on/off transparency
    return rgb, a


def quantize(rgb, a, n, bg=None):
    """Reduce to n colours (RGB565-exact). Returns (RGBA image, list of hex colours)."""
    if bg is not None:
        rgb = Image.composite(rgb, Image.new('RGB', rgb.size, bg), a)
        a = Image.new('L', rgb.size, 255)
    # Fill transparent pixels with an opaque neighbour colour so they do not take palette slots.
    fill = rgb.filter(ImageFilter.MedianFilter(5))
    src = Image.composite(rgb, fill, a)
    q = src.quantize(n, method=Image.Quantize.MEDIANCUT, kmeans=3, dither=Image.Dither.NONE)
    pal = q.getpalette()[:n * 3]
    cols = [rgb565(pal[i:i + 3]) for i in range(0, len(pal), 3)]
    px = [cols[i] for i in q.getdata()]
    out = Image.new('RGB', rgb.size)
    out.putdata(px)
    used = sorted({c for c, al in zip(px, a.getdata()) if al})
    return Image.merge('RGBA', (*out.split(), a)), used


def ghostify(rgb, a, bg=None):
    g = ImageOps.grayscale(rgb)
    lut = []
    for v in range(256):
        if bg is None:
            lut.append(0 if v < 80 else 1 if v < 170 else 2)
        else:
            lut.append(0 if v < 80 else 2)
    idx = g.point(lut)
    px = [GREYS[i] for i in idx.getdata()]
    out = Image.new('RGB', rgb.size)
    out.putdata(px)
    if bg is not None:
        out = Image.composite(out, Image.new('RGB', rgb.size, bg), a)
        a = Image.new('L', rgb.size, 255)
    used = sorted({c for c, al in zip(out.getdata(), a.getdata()) if al})
    return Image.merge('RGBA', (*out.split(), a)), used


def entry(rid, fn, cols):
    hexes = ''.join('<color>%02X%02X%02X</color>' % c for c in cols)
    return f'    <bitmap id="{rid}" filename="{fn}" dithering="none"><palette>{hexes}</palette></bitmap>\n'


def main():
    os.makedirs(OUT, exist_ok=True)
    os.makedirs(OUT1, exist_ok=True)
    os.makedirs(OUTF, exist_ok=True)
    for d in (OUT, OUT1, OUTF):
        for f in os.listdir(d):
            if f.endswith('.png') and f != 'launcher_icon.png':
                os.remove(os.path.join(d, f))
    xml = ['<drawables>\n', '    <bitmap id="LauncherIcon" filename="launcher_icon.png" />\n']
    xml1 = ['<!-- Connect IQ 1.x devices draw bitmaps without transparency: these copies are flattened onto white. -->\n',
            '<drawables>\n']
    xmlf = ['<!-- Foods other than pizza: not on the 16 KB Connect IQ 1.x devices. -->\n', '<drawables>\n']
    aspects = []
    for food in FOODS:
        orig = Image.open(os.path.join(ROOT, 'art', f'{food}_orig.png')).convert('RGBA')
        orig = orig.crop(orig.getbbox())
        for h in HEIGHTS:
            rgb, a = render(orig, h)
            targets = [(OUT, xml, None), (OUT1, xml1, (255, 255, 255))] if food == FOODS[0] else [(OUTF, xmlf, None)]
            for out, lines, bg in targets:
                # On CIQ 1.x white fills the slot transparency takes elsewhere.
                col, cols = quantize(rgb, a, 15 if bg is None else 14, bg)
                col.save(os.path.join(out, f'{food}{h}.png'), optimize=True)
                lines.append(entry(f'{food}{h}', f'{food}{h}.png', cols + ([(255, 255, 255)] if bg else [])))
                gh, gcols = ghostify(rgb, a, bg)
                gh.save(os.path.join(out, f'{food}g{h}.png'), optimize=True)
                lines.append(entry(f'{food}g{h}', f'{food}g{h}.png', gcols))
        aspects.append(rgb.width / rgb.height)
        print(food, 'aspect %.3f' % aspects[-1])
    xml.append('</drawables>\n')
    xml1.append('</drawables>\n')
    xmlf.append('</drawables>\n')
    open(os.path.join(OUTF, 'drawables.xml'), 'w').write(''.join(xmlf))
    open(os.path.join(OUT, 'drawables.xml'), 'w').write(''.join(xml))
    open(os.path.join(OUT1, 'drawables.xml'), 'w').write(''.join(xml1))

    def arr(food, g):
        return '[' + ', '.join(f'Rez.Drawables.{food}{"g" if g else ""}{h}' for h in HEIGHTS) + ']'
    mc = ['// Generated by art/make_food_art.py: do not edit.\n',
          'using Toybox.WatchUi;\n\n',
          '// Bitmap heights; width is height x FOOD_ASPECT[food].\n',
          'const FOOD_HEIGHTS = [' + ', '.join(map(str, HEIGHTS)) + '];\n',
          'const FOOD_ASPECT = [' + ', '.join('%.3f' % x for x in aspects) + '];\n\n',
          '// Resource id of food\'s colour (or grey "ghost") bitmap of size index i.\n',
          '(:foods)\n',
          'function foodResource(food, i, ghost) {\n']
    for k, food in enumerate(FOODS[1:], 1):
        mc.append(f'    if (food == {k}) {{\n')
        mc.append(f'        return ghost ? {arr(food, True)}[i]\n                     : {arr(food, False)}[i];\n    }}\n')
    mc.append(f'    return ghost ? {arr(FOODS[0], True)}[i]\n                 : {arr(FOODS[0], False)}[i];\n}}\n\n')
    mc.append('// 16 KB devices: pizza only.\n(:pizzaonly)\nfunction foodResource(food, i, ghost) {\n')
    mc.append(f'    return ghost ? {arr(FOODS[0], True)}[i]\n                 : {arr(FOODS[0], False)}[i];\n}}\n')
    open(os.path.join(ROOT, 'source', 'FoodArt.mc'), 'w').write(''.join(mc))


main()
