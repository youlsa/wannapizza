# Usage: python3 art/make_mono.py <out dir> <heights> [--dark]
# Black-and-white slices for 1-bit screens (Instinct and the like), redrawn from the parts of
# art/pizza_orig.png: a white slice with black pepperoni, peppers, crust line and (from 90 px)
# mushrooms, and a black outer edge, so it reads on black and on white backgrounds. The ghost
# (the part not earned yet) is the outer outline only:
#   ghost<h>.png   black outline, for light backgrounds
#   ghostb<h>.png  white outline, for dark backgrounds
# --dark (watch faces, always black): ghost<h>.png is the white outline and no ghostb is made.
import sys, math
import numpy as np
from PIL import Image, ImageDraw
from collections import deque

import os
SRC = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'pizza_orig.png')
src = Image.open(SRC).convert('RGBA'); src = src.crop(src.getbbox())
a = np.array(src).astype(int); R, G, B, A = a[..., 0], a[..., 1], a[..., 2], a[..., 3]
H, W = A.shape
sil = A > 128
def near(c, tol=18):
    return (abs(R - c[0]) <= tol) & (abs(G - c[1]) <= tol) & (abs(B - c[2]) <= tol) & sil
def components(mask, step=2, minpix=40):
    m = mask[::step, ::step]; h, w = m.shape
    lab = np.zeros(m.shape, int); out = []; n = 0
    for y in range(h):
        for x in range(w):
            if m[y, x] and not lab[y, x]:
                n += 1; q = deque([(y, x)]); lab[y, x] = n; pts = []
                while q:
                    cy, cx = q.popleft(); pts.append((cy, cx))
                    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        yy, xx = cy + dy, cx + dx
                        if 0 <= yy < h and 0 <= xx < w and m[yy, xx] and not lab[yy, xx]:
                            lab[yy, xx] = n; q.append((yy, xx))
                if len(pts) >= minpix / step / step:
                    out.append(np.array(pts) * step)
    return out

def to_mask(comps, step=2):
    m = np.zeros(sil.shape, bool)
    for p in comps:
        for dy in range(step):
            for dx in range(step):
                m[np.minimum(p[:, 0] + dy, H - 1), np.minimum(p[:, 1] + dx, W - 1)] = True
    return m
pale = near((235, 194, 117), 6)          # the crust's bottom edge, and one mushroom in the same colour
pale_parts = sorted(components(pale, minpix=100), key=len)
crust = near((161, 97, 33)) | (to_mask(pale_parts[-1:]) & pale)
mush = near((204, 184, 148), 6) | near((217, 188, 135), 6) | near((148, 133, 71), 8) | (to_mask(pale_parts[:-1]) & pale)
pep = near((205, 50, 4), 25) | near((218, 65, 0), 25)
green = near((64, 128, 0), 30) | near((128, 255, 0), 40) | near((97, 161, 33), 30)
# pepperoni: circles from each red blob (mushrooms cover parts, so use the blob's extent)
peps = []
for p in components(pep):
    cy, cx = p.mean(0); ext = (p.max(0) - p.min(0)).max()
    r = max(math.sqrt(len(p) * 4 / math.pi), ext / 2 * 0.92)
    peps.append((cx, cy, r))
# green peppers: centre lines (points along the blob's main axis)
peppers = []
gm = green.copy()
for _ in range(5):        # join the light and dark halves of each pepper (and their outline)
    pp = np.pad(gm, 1); gm = gm | pp[:-2, 1:-1] | pp[2:, 1:-1] | pp[1:-1, :-2] | pp[1:-1, 2:]
gm &= green | (sil & (R + G + B < 120))
for p in components(gm, minpix=120):
    c = p.mean(0); u, s, vt = np.linalg.svd(p - c, full_matrices=False); ax = vt[0]
    t = (p - c) @ ax; lo, hi = t.min(), t.max(); pts = []
    for k in range(7):
        t0 = lo + (hi - lo) * k / 6; sel = np.abs(t - t0) < (hi - lo) / 10 + 2
        if sel.any():
            pts.append(p[sel].mean(0)[::-1])
    width = len(p) * 4 / max(hi - lo, 1) * 0.7
    peppers.append((pts, width))
mushes = components(mush, minpix=400)

# crust lines: where the brown crust meets the cheese (left edge of the crust, row by row) and
# the top of the light bottom crust (column by column), as smooth polylines
def smooth(pts, k=2):
    pts = np.array(pts, float)
    out = pts.copy()
    for i in range(len(pts)):
        out[i] = pts[max(0, i - k):i + k + 1].mean(0)
    return [tuple(p) for p in out]
brown = near((161, 97, 33))
ys = [y for y in range(0, H, 6) if brown[y].any()]
crust_line = smooth([(np.argmax(brown[y]), y) for y in ys])
bottom = to_mask(pale_parts[-1:]) & pale
xs = [x for x in range(0, W, 6) if bottom[:, x].any() and x < np.argmax(brown.any(0)) + 40]
bottom_line = smooth([(x, np.argmax(bottom[:, x])) for x in xs])

def down(mask, w, h, t=0.5):
    im = Image.fromarray((mask * 255).astype('uint8'))
    return np.array(im.resize((w, h), Image.BOX)) > t * 255
def edge(m):
    p = np.pad(m, 1)
    return m & ~(p[:-2, 1:-1] & p[2:, 1:-1] & p[1:-1, :-2] & p[1:-1, 2:])
def grow(m):
    p = np.pad(m, 1)
    return m | p[:-2, 1:-1] | p[2:, 1:-1] | p[1:-1, :-2] | p[1:-1, 2:]

def slice_masks(h):
    """ink and body masks (target size) of the earned slice, and the outline."""
    w = round(W * h / H); S = 8; sc = h / H
    s = down(sil, w, h)
    out = edge(s)
    if h >= 90:
        out = out | edge(s & ~out)            # 2 px outline on the big ones
    body = s & ~out
    ink = out.copy()
    # supersampled drawing for lines, round shapes and strokes
    lw_line = (1.0 if h < 90 else 1.7) * S
    lines_im = Image.new('L', (w * S, h * S), 0); dl = ImageDraw.Draw(lines_im)
    dl.line([(x * sc * S, y * sc * S) for x, y in crust_line], fill=255, width=int(lw_line), joint='curve')
    if h >= 32:
        dl.line([(x * sc * S, y * sc * S) for x, y in bottom_line], fill=255, width=int(lw_line), joint='curve')
    ink |= (np.array(lines_im.resize((w, h), Image.BOX)) > 100) & body
    big = Image.new('L', (w * S, h * S), 0); d = ImageDraw.Draw(big)
    strokes = Image.new('L', (w * S, h * S), 0); ds = ImageDraw.Draw(strokes)
    keep = sorted(peps, key=lambda c: -c[2])
    if h < 32:
        keep = keep[:3]
    for cx, cy, r in keep:
        rr = max(r * sc, 1.2) * S
        d.ellipse((cx * sc * S - rr, cy * sc * S - rr, cx * sc * S + rr, cy * sc * S + rr), fill=255)
    if h >= 32:
        for pts, pw in peppers:
            lw = max(pw * sc, 1.2 if h < 70 else 1.8) * S
            ds.line([(x * sc * S, y * sc * S) for x, y in pts], fill=255, width=int(lw), joint='curve')
    dots = np.array(big.resize((w, h), Image.BOX)) > 110
    strk = np.array(strokes.resize((w, h), Image.BOX)) > 110
    ink |= (dots | (strk & ~grow(dots))) & body     # a paper gap where a pepper meets a pepperoni
    if h >= 90:
        # mushrooms on top, cut out of whatever is under them: their own outline and the clip
        # art's black lines inside them
        black = sil & (R + G + B < 150)
        for p in mushes:
            m = np.zeros(sil.shape, bool)
            y0, x0 = p.min(0) - 10; y1, x1 = p.max(0) + 10
            m[max(y0, 0):y1, max(x0, 0):x1] = True
            region = m & (mush | black) & ~pep
            area = down(region, w, h, 0.45) & body
            lines = down(black & m & grow(grow(region)), w, h, 0.4)
            ink[area] = (lines | edge(area))[area]
    if h >= 70:
        # a fat speck on each pepperoni
        for cx, cy, r in keep:
            if r * sc >= 3.2:
                x, y = int(round(cx * sc - r * sc * 0.3)), int(round(cy * sc - r * sc * 0.3))
                if 0 <= y < h and 0 <= x < w and ink[y, x] and body[y, x]:
                    ink[y, x] = False
                    if r * sc >= 5 and x + 1 < w:
                        ink[y, x + 1] = False
    return s, ink, out

def images(h):
    s, ink, out = slice_masks(h)
    hh, ww = s.shape
    col = np.zeros((hh, ww, 4), 'uint8')
    col[s] = (255, 255, 255, 255); col[s & ink] = (0, 0, 0, 255)
    gl = edge(s)
    if h >= 70:
        gl = gl | edge(s & ~gl)
    gw = np.zeros((hh, ww, 4), 'uint8'); gw[gl] = (255, 255, 255, 255)
    gk = np.zeros((hh, ww, 4), 'uint8'); gk[gl] = (0, 0, 0, 255)
    return Image.fromarray(col), Image.fromarray(gw), Image.fromarray(gk)

if __name__ == '__main__':
    out_dir, heights = sys.argv[1], [int(v) for v in sys.argv[2].split(',')]
    dark = '--dark' in sys.argv[3:]
    os.makedirs(out_dir, exist_ok=True)
    ids = []
    for h in heights:
        col, gw, gk = images(h)
        col.save(f'{out_dir}/slice{h}.png', optimize=True)
        if dark:
            gw.save(f'{out_dir}/ghost{h}.png', optimize=True)
            ids += [f'slice{h}', f'ghost{h}']
        else:
            gk.save(f'{out_dir}/ghost{h}.png', optimize=True)
            gw.save(f'{out_dir}/ghostb{h}.png', optimize=True)
            ids += [f'slice{h}', f'ghost{h}', f'ghostb{h}']
    with open(f'{out_dir}/drawables.xml', 'w') as f:
        f.write('<!-- Black-and-white slices for 1-bit screens, made by art/make_mono.py -->\n<drawables>\n')
        for i in ids:
            f.write(f'    <bitmap id="{i}" filename="{i}.png" />\n')
        f.write('</drawables>\n')
    print(out_dir, ', '.join(ids))
