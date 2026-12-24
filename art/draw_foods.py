# Usage: python3 art/draw_foods.py art
# Draws the beer, ramen and chicken source images (art/<food>_orig.png) in the same flat,
# black-outlined clip-art style as pizza_orig.png. Shapes are drawn at 2x and scaled down.
import sys, math
from PIL import Image, ImageDraw

OUT = sys.argv[1] if len(sys.argv) > 1 else 'art'
S = 2            # supersampling
OW = 9           # outline width (in 1000-unit space)
K = (20, 14, 10)


class Pic:
    def __init__(self, w, h):
        self.im = Image.new('RGBA', (w * S, h * S), (0, 0, 0, 0))
        self.d = ImageDraw.Draw(self.im)

    def P(self, pts):
        return [(x * S, y * S) for x, y in pts]

    # Black outline pass, then fill pass. Draw every outline of a group before its fills to
    # merge shapes into one outlined silhouette.
    def poly_o(self, pts, ow=OW):
        self.d.polygon(self.P(pts), fill=K)
        self.d.line(self.P(list(pts) + [pts[0], pts[1]]), fill=K, width=int(2 * ow * S), joint='curve')

    def poly_f(self, pts, c):
        self.d.polygon(self.P(pts), fill=c)

    def poly(self, pts, c, ow=OW):
        self.poly_o(pts, ow)
        self.poly_f(pts, c)

    def ell_o(self, b, ow=OW):
        x0, y0, x1, y1 = b
        self.d.ellipse([(x0 - ow) * S, (y0 - ow) * S, (x1 + ow) * S, (y1 + ow) * S], fill=K)

    def ell_f(self, b, c):
        x0, y0, x1, y1 = b
        self.d.ellipse([x0 * S, y0 * S, x1 * S, y1 * S], fill=c)

    def ell(self, b, c, ow=OW):
        self.ell_o(b, ow)
        self.ell_f(b, c)

    def line(self, pts, w, c, ow=OW, outline=True):
        if outline:
            self.d.line(self.P(pts), fill=K, width=int((w + 2 * ow) * S), joint='curve')
            for x, y in (pts[0], pts[-1]):
                r = w / 2 + ow
                self.d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=K)
        self.d.line(self.P(pts), fill=c, width=int(w * S), joint='curve')
        for x, y in (pts[0], pts[-1]):
            r = w / 2
            self.d.ellipse([(x - r) * S, (y - r) * S, (x + r) * S, (y + r) * S], fill=c)

    def save(self, name):
        im = self.im.resize((self.im.width // S, self.im.height // S), Image.LANCZOS)
        im = im.crop(im.getbbox())
        im.save(f'{OUT}/{name}_orig.png')
        print(name, im.size)


def ellipse_pts(cx, cy, rx, ry, a0=0, a1=360, n=90, rot=0):
    pts = []
    for i in range(n + 1):
        t = math.radians(a0 + (a1 - a0) * i / n)
        x, y = rx * math.cos(t), ry * math.sin(t)
        r = math.radians(rot)
        pts.append((cx + x * math.cos(r) - y * math.sin(r), cy + x * math.sin(r) + y * math.cos(r)))
    return pts


# ---------------------------------------------------------------- beer: a mug of lager
def beer():
    p = Pic(1000, 1000)
    gl = (214, 236, 242)         # glass
    beer_c = (246, 172, 28)
    beer_d = (214, 128, 14)
    foam = (255, 251, 238)
    # handle (behind the body): a thick rounded ring
    p.d.rounded_rectangle([600 * S, 380 * S, 860 * S, 780 * S], radius=110 * S, outline=K, width=int((70 + 2 * OW) * S))
    p.d.rounded_rectangle([(600 + OW) * S, (380 + OW) * S, (860 - OW) * S, (780 - OW) * S], radius=100 * S, outline=gl, width=int(70 * S))
    # body: glass, slightly tapered
    body = [(150, 250), (690, 250), (668, 930), (172, 930)]
    p.poly(body, gl)
    # beer inside
    p.poly_f([(178, 300), (662, 300), (644, 860), (196, 860)], beer_c)
    # darker facets
    for x0, x1 in ((250, 262), (420, 426), (585, 580)):
        p.poly_f([(x0, 300), (x0 + 34, 300), (x1 + 34, 860), (x1, 860)], beer_d)
    # bubbles
    for cx, cy, r in ((300, 760, 13), (330, 640, 9), (480, 720, 11), (520, 560, 8), (360, 470, 10),
                      (560, 800, 9), (450, 400, 7), (290, 380, 8), (600, 450, 9)):
        p.ell_f([cx - r, cy - r, cx + r, cy + r], (255, 226, 120))
    # thick glass bottom and a highlight
    p.poly_f([(196, 860), (644, 860), (668, 930), (172, 930)], (190, 222, 232))
    p.line([(204, 330), (220, 820)], 26, (255, 255, 255), outline=False)
    # foam head: a row of bubbly circles overflowing the rim
    blobs = [(170, 250, 70), (260, 200, 88), (380, 175, 98), (510, 185, 92), (620, 220, 78),
             (690, 262, 52), (220, 300, 52), (330, 290, 58), (450, 295, 56), (570, 290, 58)]
    drip = [(640, 270), (700, 270), (706, 360), (690, 395), (672, 360), (668, 300)]
    for cx, cy, r in blobs:
        p.ell_o([cx - r, cy - r, cx + r, cy + r])
    p.poly_o(drip)
    for cx, cy, r in blobs:
        p.ell_f([cx - r, cy - r, cx + r, cy + r], foam)
    p.poly_f(drip, foam)
    for cx, cy, r in ((300, 190, 16), (420, 160, 12), (540, 200, 14), (240, 260, 10)):
        p.ell_f([cx - r, cy - r, cx + r, cy + r], (232, 224, 206))
    p.save('beer')


# ---------------------------------------------------------------- ramen: a bowl of noodles
def ramen():
    p = Pic(1300, 1000)
    red, red_d = (214, 48, 38), (168, 30, 26)
    broth = (236, 160, 70)
    nood = (255, 224, 110)
    cx, cy, rx, ry = 620, 430, 500, 120
    # nori sheet behind the rim
    p.poly([(330, 200), (460, 180), (470, 420), (330, 430)], (34, 70, 44))
    p.poly_f([(350, 215), (440, 202), (446, 300), (352, 310)], (52, 96, 62))
    # bowl body: the lower half of the rim ellipse, down to a foot
    body = ellipse_pts(cx, cy, rx, ry, 0, 180) + [(cx - rx, cy)]
    body = [(cx + rx, cy)] + [(cx + (x - cx) * 1.0, cy + (y - cy) * 3.3) for x, y in ellipse_pts(cx, cy, rx, ry, 0, 180)]
    foot = [(cx - 170, 790), (cx + 170, 790), (cx + 150, 860), (cx - 150, 860)]
    p.poly_o(foot)
    p.poly_o(body)
    p.poly_f(foot, red_d)
    p.poly_f(body, red)
    # white wave band on the bowl
    band = []
    for i in range(41):
        x = cx - rx * 0.92 + rx * 1.84 * i / 40
        band.append((x, cy + 190 + 22 * math.sin(i / 40 * math.pi * 6)))
    p.line(band, 22, (255, 245, 235), outline=False)
    p.line([(cx - rx * 0.78, cy + 260), (cx + rx * 0.78, cy + 260)], 10, red_d, outline=False)
    # rim and broth
    p.ell([cx - rx, cy - ry, cx + rx, cy + ry], red)
    p.ell_f([cx - rx + 26, cy - ry + 18, cx + rx - 26, cy + ry - 14], broth)
    # noodles: wavy strands clipped to the broth
    nm = Image.new('L', p.im.size, 0)
    ImageDraw.Draw(nm).ellipse([(cx - rx + 40) * S, (cy - ry + 26) * S, (cx + rx - 40) * S, (cy + ry - 22) * S], fill=255)
    layer = Image.new('RGBA', p.im.size, (0, 0, 0, 0))
    ld = ImageDraw.Draw(layer)
    for k in range(9):
        y0 = cy - ry + 30 + k * 24
        pts = [((cx - rx + 30 + j * 12) * S, (y0 + 10 * math.sin(j * 0.55 + k)) * S) for j in range(80)]
        ld.line(pts, fill=(200, 150, 50), width=int(16 * S), joint='curve')
        ld.line(pts, fill=nood, width=int(10 * S), joint='curve')
    p.im.paste(layer, (0, 0), Image.composite(layer.split()[3], Image.new('L', p.im.size, 0), nm))
    p.d = ImageDraw.Draw(p.im)
    # toppings: chashu, half egg, naruto, spring onion
    p.ell([500, 340, 690, 430], (196, 116, 88))
    p.ell_f([520, 352, 670, 418], (226, 160, 130))
    p.ell([700, 330, 860, 440], (255, 255, 250))
    p.ell_f([740, 352, 820, 420], (250, 150, 30))
    p.ell([860, 380, 980, 460], (255, 250, 250))
    p.d.arc([890 * S, 396 * S, 950 * S, 444 * S], 0, 300, fill=(236, 80, 130), width=int(9 * S))
    for gx, gy in ((420, 450), (460, 470), (560, 470), (1010, 430), (640, 490), (380, 420)):
        p.ell([gx - 17, gy - 12, gx + 17, gy + 12], (110, 190, 60), ow=6)
        p.ell_f([gx - 7, gy - 5, gx + 7, gy + 5], (200, 240, 150))
    # chopsticks resting on the rim
    p.line([(560, 400), (1240, 120)], 30, (222, 170, 100))
    p.line([(620, 420), (1270, 190)], 30, (204, 150, 84))
    p.save('ramen')


# ---------------------------------------------------------------- chicken: a fried drumstick
def chicken():
    p = Pic(1300, 900)
    cream, cream_d = (248, 240, 216), (220, 206, 176)
    brown, brown_l, brown_d = (204, 118, 36), (238, 166, 64), (160, 82, 22)
    # bone: shaft and the double knob at the end
    shaft = [(760, 430), (1080, 200)]
    knobs = [(1110, 150, 70), (1170, 230, 70)]
    p.line(shaft, 86, cream)
    for kx, ky, r in knobs:
        p.ell_o([kx - r, ky - r, kx + r, ky + r])
    p.line(shaft, 86, cream, outline=False)
    for kx, ky, r in knobs:
        p.ell_f([kx - r, ky - r, kx + r, ky + r], cream)
    p.line([(830, 370), (1060, 210)], 18, cream_d, outline=False)
    # meat: a big crispy teardrop pointing at the bone, with a softly scalloped outline
    pts = []
    n = 360
    for i in range(n):
        t = 2 * math.pi * i / n
        c = math.cos(t)
        if c > 0:
            x = 330 * c + 200 * c ** 3
            y = 250 * math.sin(t) * (1 - 0.55 * c ** 2)
        else:
            x = 330 * c
            y = 250 * math.sin(t)
        bump = 1 + 0.028 * abs(math.sin(t * 9))
        x, y = x * bump, y * bump
        a = math.radians(-33)
        pts.append((480 + x * math.cos(a) - y * math.sin(a), 560 + x * math.sin(a) + y * math.cos(a)))
    p.poly(pts, brown)
    # texture on its own layer, clipped to the meat
    tex = Pic(1300, 900)
    hi = [(x * 0.84 + 480 * 0.16 - 18, y * 0.8 + 560 * 0.2 - 36) for x, y in pts]
    tex.poly_f(hi, brown_l)
    for cx, cy, r in ((330, 600, 14), (420, 480, 12), (560, 520, 13), (470, 640, 11), (640, 430, 10),
                      (380, 690, 10), (520, 420, 9), (700, 470, 9), (280, 520, 10)):
        tex.ell_f([cx - r, cy - r * 0.7, cx + r, cy + r * 0.7], brown)
    for (x0, y0), (x1, y1) in (((300, 560), (350, 585)), ((470, 540), (515, 522)), ((600, 560), (635, 525)),
                               ((420, 700), (470, 690)), ((360, 450), (400, 440)), ((620, 390), (655, 372))):
        tex.line([(x0, y0), (x1, y1)], 12, brown_d, outline=False)
    tex.line([(330, 470), (420, 420)], 22, (255, 214, 140), outline=False)
    m = Image.new('L', p.im.size, 0)
    ImageDraw.Draw(m).polygon(p.P(pts), fill=255)
    m = Image.composite(tex.im.split()[3], Image.new('L', p.im.size, 0), m)
    p.im.paste(tex.im, (0, 0), m)
    p.save('chicken')


beer()
ramen()
chicken()
