# Usage: python3 art/flatten_ciq1.py
# Connect IQ 1.x devices draw bitmaps without transparency. Make opaque copies of the
# slices in resources/drawables for them: on white (slice<h>, ghost<h>) for light
# backgrounds and on black (sliceb<h>, ghostb<h>) for dark ones, in resources-ciq1/drawables.
# The black copies stop at 70 px to keep the app small: most of these devices have only
# 16 KB for a data field and never load more than 32 px; on epix dark mode tops out at 70 px.
import os, re
from PIL import Image
src, out = 'resources/drawables', 'resources-ciq1/drawables'
DARK_MAX = 70
heights = sorted(int(m.group(1)) for f in os.listdir(src) if (m := re.fullmatch(r'slice(\d+)\.png', f)))
entries = []
for h in heights:
    for kind in ('ghost', 'slice'):
        im = Image.open(f'{src}/{kind}{h}.png').convert('RGBA')
        for suffix, bg in (('', (255, 255, 255, 255)), ('b', (0, 0, 0, 255))):
            if suffix == 'b' and h > DARK_MAX:
                continue
            flat = Image.new('RGBA', im.size, bg)
            flat.alpha_composite(im)
            name = f'{kind}{suffix}{h}'
            flat.convert('RGB').save(f'{out}/{name}.png', optimize=True)
            entries.append(name)
with open(f'{out}/drawables.xml', 'w') as f:
    f.write('<!-- Connect IQ 1.x devices draw bitmaps without transparency: these copies are flattened\n'
            '     onto white (slice/ghost) and black (sliceb/ghostb). Made by art/flatten_ciq1.py. -->\n<drawables>\n')
    for n in sorted(entries, key=lambda n: (n.rstrip('0123456789'), int(re.sub(r'\D', '', n)))):
        f.write(f'    <bitmap id="{n}" filename="{n}.png" />\n')
    f.write('</drawables>\n')
print(len(entries), 'bitmaps')
