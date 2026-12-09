"""
Genera los dibujos de papel con crayón de cera para el lobby navideño y la
textura de crayón para "Pintar cuadros".

Uso: python3 -I gen_crayon.py <carpeta_destino_del_proyecto>
"""
import math
import os
import sys

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

OUT = sys.argv[1]
S = 1024  # se dibuja a 1024 y se reduce a 512
FINAL = 512
rng = np.random.default_rng(7)


# ---------------------------------------------------------------- utilidades
def blank():
    return Image.new("L", (S, S), 0)


def grain(size=S, seed=0, fine=1.1, coarse=6.0):
    """Grano de papel: valles donde la cera no entra."""
    r = np.random.default_rng(abs(seed))
    a = Image.fromarray((r.random((size, size)) * 255).astype(np.uint8))
    f = np.asarray(a.filter(ImageFilter.GaussianBlur(fine)), dtype=np.float32)
    b = Image.fromarray((r.random((size, size)) * 255).astype(np.uint8))
    c = np.asarray(b.filter(ImageFilter.GaussianBlur(coarse)), dtype=np.float32)
    g = 0.7 * norm(f) + 0.3 * norm(c)
    return norm(g)


def norm(x):
    x = x - x.min()
    return x / max(1e-6, x.max())


G = grain(seed=1)


def arr(img):
    return np.asarray(img, dtype=np.float32) / 255.0


def dilate(mask, px):
    return mask.filter(ImageFilter.MaxFilter(px * 2 + 1)) if px > 0 else mask


def erode(mask, px):
    return mask.filter(ImageFilter.MinFilter(px * 2 + 1)) if px > 0 else mask


def wobble(points, amt=6, seed=0):
    r = np.random.default_rng(abs(seed))
    return [(x + r.normal(0, amt), y + r.normal(0, amt)) for x, y in points]


def hatch(mask, angle=-35, spacing=11, width=16, overshoot=6, seed=0, density=1.0):
    """Trazos de relleno de un niño: rayas paralelas que se salen un poco."""
    r = np.random.default_rng(abs(seed))
    area = dilate(mask, overshoot)
    strokes = blank()
    d = ImageDraw.Draw(strokes)
    a = math.radians(angle)
    ux, uy = math.cos(a), math.sin(a)
    nx, ny = -uy, ux
    diag = S * 1.5
    t = -diag
    while t < diag:
        if r.random() < density:
            cx, cy = S / 2 + nx * t, S / 2 + ny * t
            # cada raya, en dos o tres tramos con un poco de vaivén
            pts = []
            for k in np.linspace(-diag, diag, 40):
                jit = r.normal(0, 1.6)
                pts.append((cx + ux * k + nx * jit, cy + uy * k + ny * jit))
            d.line(pts, fill=int(255 * r.uniform(0.75, 1.0)), width=int(width * r.uniform(0.8, 1.2)))
        t += spacing * r.uniform(0.7, 1.25)
    # segunda pasada cruzada, más suave, para tapar huecos
    out = ImageChops.multiply(strokes, area)
    return out


def outline_mask(draw_fn, width=12, passes=2, seed=0):
    """Contorno a mano: se dibuja dos veces con un poco de temblor."""
    m = blank()
    d = ImageDraw.Draw(m)
    for p in range(passes):
        draw_fn(d, width, seed + p * 31)
    return m


def wax(coverage, color, pressure=0.8, seed=0):
    """Aplica el grano: alfa = cobertura × (grano por encima del umbral)."""
    cov = arr(coverage)
    g = grain(size=cov.shape[0], seed=seed)
    thr = 1.0 - pressure
    a = np.clip((g - thr) * 5.0, 0, 1) * cov
    rgba = np.zeros(cov.shape + (4,), np.float32)
    rgba[..., 0:3] = np.array(color, np.float32) / 255.0
    rgba[..., 3] = a
    return rgba


def over(dst, src):
    a = src[..., 3:4]
    dst[..., 0:3] = src[..., 0:3] * a + dst[..., 0:3] * (1 - a)
    dst[..., 3:4] = a + dst[..., 3:4] * (1 - a)
    return dst


def paper_cut(shape_mask, margin=46, seed=0, hole_y=None):
    """Recorte de papel (tijera) alrededor del dibujo, con agujero para colgar."""
    r = np.random.default_rng(abs(seed))
    m = dilate(shape_mask, margin // 2)
    m = m.filter(ImageFilter.GaussianBlur(margin / 2))
    a = arr(m)
    # borde de tijera: tramos rectos irregulares → umbral con ruido grueso
    n = grain(size=a.shape[0], seed=seed + 50, fine=14, coarse=30)
    a = (a + (n - 0.5) * 0.18) > 0.16
    cut = Image.fromarray((a * 255).astype(np.uint8)).filter(ImageFilter.ModeFilter(9))
    cut = cut.filter(ImageFilter.GaussianBlur(1.2))
    cut = cut.point(lambda v: 255 if v > 128 else 0)
    # agujero de perforadora arriba
    ys, xs = np.nonzero(np.asarray(cut))
    top = ys.min()
    cxs = xs[ys < top + 30]
    cx = int(cxs.mean())
    hy = hole_y if hole_y is not None else top + 34
    d = ImageDraw.Draw(cut)
    # asegúrate de que haya papel alrededor del agujero
    d.ellipse((cx - 40, hy - 40, cx + 40, hy + 40), fill=255)
    d.ellipse((cx - 13, hy - 13, cx + 13, hy + 13), fill=0)
    return cut, (cx, hy)


def paper_base(cut, tint=(251, 248, 238)):
    n = cut.size[0]
    rgba = np.zeros((n, n, 4), np.float32)
    g = grain(size=n, seed=99, fine=2.5, coarse=40)
    base = np.array(tint, np.float32) / 255.0
    shade = (0.96 + 0.04 * g)[..., None]
    rgba[..., 0:3] = base * shade
    c = arr(cut)
    # canto un poco más oscuro (grosor del papel)
    edge = arr(cut) - arr(erode(cut, 5))
    rgba[..., 0:3] *= (1 - 0.12 * edge)[..., None]
    rgba[..., 3] = c
    return rgba


def save(rgba, name):
    img = Image.fromarray((np.clip(rgba, 0, 1) * 255).astype(np.uint8))
    # recorta al papel y centra en un cuadrado con un pequeño margen
    l, t, r, b = img.getbbox()
    side = int(max(r - l, b - t) * 1.04)
    sq = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    sq.paste(img.crop((l, t, r, b)), ((side - (r - l)) // 2, (side - (b - t)) // 2))
    img = sq.resize((FINAL, FINAL), Image.LANCZOS)
    img.save(os.path.join(OUT, name))
    print("ok", name)


class Drawing:
    """Capas de cera sobre un papel recortado."""

    def __init__(self, seed):
        self.seed = seed
        self.layers = []  # (cobertura, color, presión)
        self.shape = blank()

    def fill(self, mask, color, angle=-35, pressure=0.82, spacing=11, overshoot=5, include=True):
        self.layers.append((hatch(mask, angle, spacing, overshoot=overshoot, seed=self.seed + len(self.layers)), color, pressure))
        if include:
            self.shape = ImageChops.lighter(self.shape, mask)

    def line(self, mask, color, pressure=0.9, include=True):
        self.layers.append((mask, color, pressure))
        if include:
            self.shape = ImageChops.lighter(self.shape, mask)

    def render(self, name, margin=46):
        pad = 160

        def padded(m):
            big = Image.new("L", (S + 2 * pad, S + 2 * pad), 0)
            big.paste(m, (pad, pad))
            return big

        cut, _ = paper_cut(padded(self.shape), margin=margin, seed=self.seed)
        out = paper_base(cut)
        for i, (cov, color, p) in enumerate(self.layers):
            cov = padded(cov)
            out = over(out, wax(cov, color, p, seed=self.seed * 10 + i + 2))
        out[..., 3] *= arr(cut)  # nada se sale del papel
        save(out, name)


def poly(points):
    m = blank()
    ImageDraw.Draw(m).polygon(points, fill=255)
    return m


def ellipse(box):
    m = blank()
    ImageDraw.Draw(m).ellipse(box, fill=255)
    return m


def stroke_poly(points, width=14, closed=True, seed=0, passes=2):
    m = blank()
    d = ImageDraw.Draw(m)
    for p in range(passes):
        pts = wobble(points, 3.5, seed + p)
        if closed:
            pts = pts + [pts[0]]
        d.line(pts, fill=255, width=width, joint="curve")
        for x, y in (pts[0], pts[-1]):
            d.ellipse((x - width / 2, y - width / 2, x + width / 2, y + width / 2), fill=255)
    return m


def circle_pts(cx, cy, rx, ry=None, n=64, a0=0, a1=2 * math.pi):
    ry = ry or rx
    return [(cx + rx * math.cos(a0 + (a1 - a0) * k / n), cy + ry * math.sin(a0 + (a1 - a0) * k / n)) for k in range(n + 1)]


def stroke_ellipse(cx, cy, rx, ry=None, width=14, seed=0):
    return stroke_poly(circle_pts(cx, cy, rx, ry), width, closed=False, seed=seed)


# --------------------------------------------------------------- colores cera
RED = (214, 52, 52)
DRED = (150, 28, 36)
GREEN = (58, 160, 72)
DGREEN = (28, 100, 48)
YELLOW = (255, 206, 46)
ORANGE = (245, 140, 40)
GOLD = (232, 176, 40)
BROWN = (130, 82, 46)
BLUE = (70, 140, 225)
LBLUE = (130, 200, 245)
DBLUE = (40, 80, 160)
BLACK = (45, 42, 48)
WHITEWAX = (255, 255, 255)
GREY = (150, 165, 185)
PINK = (240, 110, 160)
PURPLE = (150, 90, 200)


# --------------------------------------------------------------- dibujos
def star_pts(cx, cy, r1, r2, n=5, rot=-math.pi / 2):
    pts = []
    for k in range(n * 2):
        r = r1 if k % 2 == 0 else r2
        a = rot + k * math.pi / n
        pts.append((cx + r * math.cos(a), cy + r * math.sin(a)))
    return pts


def draw_star():
    d = Drawing(11)
    pts = star_pts(512, 540, 370, 160)
    d.fill(poly(pts), YELLOW, angle=-30)
    d.fill(poly(star_pts(512, 540, 200, 85)), ORANGE, angle=40, pressure=0.55, include=False)
    d.line(stroke_poly(pts, 16, seed=3), ORANGE)
    d.render("star.png")


def draw_tree():
    d = Drawing(12)
    tiers = [
        [(512, 150), (330, 430), (694, 430)],
        [(512, 300), (270, 640), (754, 640)],
        [(512, 470), (210, 850), (814, 850)],
    ]
    trunk = [(455, 850), (569, 850), (569, 960), (455, 960)]
    d.fill(poly(trunk), BROWN, angle=60)
    d.line(stroke_poly(trunk, 12, seed=5), (90, 55, 30))
    for i, t in enumerate(tiers[::-1]):
        d.fill(poly(t), GREEN, angle=-35 + i * 10)
        d.line(stroke_poly(t, 14, seed=20 + i), DGREEN)
    # guirnalda
    for y0, x0, x1 in [(560, 340, 680), (760, 270, 760)]:
        pts = [(x, y0 + 40 * math.sin((x - x0) / (x1 - x0) * math.pi)) for x in np.linspace(x0, x1, 30)]
        d.line(stroke_poly(pts, 12, closed=False, seed=y0), GOLD, include=False)
    # bolas
    for (x, y, c) in [(420, 400, RED), (600, 380, BLUE), (380, 610, YELLOW), (560, 640, RED),
                      (680, 580, PURPLE), (330, 800, BLUE), (500, 820, YELLOW), (700, 790, RED)]:
        d.fill(ellipse((x - 30, y - 30, x + 30, y + 30)), c, overshoot=2, spacing=7, include=False)
    # estrella arriba
    sp = star_pts(512, 140, 95, 42)
    d.fill(poly(sp), YELLOW)
    d.line(stroke_poly(sp, 10, seed=8), ORANGE)
    d.render("tree.png")


def cane_mask(x, y_top, y_bot, r, w):
    """Bastón: palo vertical + gancho (semicírculo hacia la izquierda)."""
    m = blank()
    dd = ImageDraw.Draw(m)
    dd.line([(x, y_top), (x, y_bot)], fill=255, width=w)
    cx = x - r
    dd.arc((cx - r, y_top - r, cx + r, y_top + r), 180, 360, fill=255, width=w)
    # extremos redondeados
    for px, py in [(x, y_bot), (cx - r + w / 2 - w / 2, y_top)]:
        dd.ellipse((px - w / 2, py - w / 2 + (8 if py == y_top else 0), px + w / 2, py + w / 2), fill=255)
    # el arco de PIL va por dentro del cuadro: ajusta el extremo del gancho
    dd.line([(cx - r + w / 2, y_top), (cx - r + w / 2, y_top + 60)], fill=255, width=w)
    return m


def draw_cane():
    d = Drawing(13)
    m = cane_mask(600, 330, 930, 150, 110)
    d.fill(m, (252, 250, 245), angle=-35, pressure=0.35)
    # rayas rojas diagonales dentro del bastón
    stripes = blank()
    sd = ImageDraw.Draw(stripes)
    for k in range(-20, 30):
        off = k * 90
        sd.polygon([(0, off), (S, off - S * 0.8), (S, off - S * 0.8 + 42), (0, off + 42)], fill=255)
    stripes = ImageChops.multiply(stripes, m)
    d.fill(stripes, RED, angle=50, overshoot=2, include=False)
    edge = ImageChops.subtract(dilate(m, 7), m)
    d.line(edge, DRED, pressure=0.85, include=False)
    # lacito verde
    bow = [(600, 560), (500, 490), (500, 630)]
    bow2 = [(600, 560), (700, 490), (700, 630)]
    for b in (bow, bow2):
        d.fill(poly(b), GREEN, overshoot=3, include=False)
        d.line(stroke_poly(b, 10, seed=4), DGREEN, include=False)
    d.render("candy_cane.png")


def draw_gift():
    d = Drawing(14)
    box = [(250, 430), (774, 430), (774, 900), (250, 900)]
    lid = [(220, 340), (804, 340), (804, 450), (220, 450)]
    d.fill(poly(box), RED, angle=-35)
    d.fill(poly(lid), (232, 70, 70), angle=-25)
    rv = [(470, 340), (554, 340), (554, 900), (470, 900)]
    d.fill(poly(rv), GOLD, angle=70, overshoot=2)
    d.line(stroke_poly(box, 14, seed=1), DRED)
    d.line(stroke_poly(lid, 14, seed=2), DRED)
    # lazo: dos lazadas (elipses inclinadas) y un nudo
    for side in (-1, 1):
        pts = []
        for t in np.linspace(0, 2 * math.pi, 48):
            x, y = 95 * math.cos(t), 55 * math.sin(t)
            a = side * math.radians(-28)
            pts.append((512 + side * 95 + x * math.cos(a) - y * math.sin(a), 280 + x * math.sin(a) + y * math.cos(a)))
        d.fill(poly(pts), GOLD, angle=side * 40, overshoot=3)
        d.line(stroke_poly(pts, 11, seed=9 + side), ORANGE)
    d.fill(ellipse((478, 300, 546, 368)), ORANGE, overshoot=2)
    d.render("gift.png")


def draw_snowflake():
    d = Drawing(15)
    m = blank()
    dd = ImageDraw.Draw(m)
    cx, cy = 512, 540
    for k in range(6):
        a = k * math.pi / 3 - math.pi / 2
        ex, ey = cx + 360 * math.cos(a), cy + 360 * math.sin(a)
        dd.line([(cx, cy), (ex, ey)], fill=255, width=34)
        for t, L in [(0.45, 110), (0.72, 80)]:
            px, py = cx + 360 * t * math.cos(a), cy + 360 * t * math.sin(a)
            for s in (-1, 1):
                b = a + s * math.radians(42)
                dd.line([(px, py), (px + L * math.cos(b), py + L * math.sin(b))], fill=255, width=26)
        dd.ellipse((ex - 26, ey - 26, ex + 26, ey + 26), fill=255)
    dd.ellipse((cx - 60, cy - 60, cx + 60, cy + 60), fill=255)
    d.fill(m, LBLUE, angle=-35, spacing=9, overshoot=3)
    edge = ImageChops.subtract(dilate(m, 6), m)
    d.line(edge, DBLUE, pressure=0.85, include=False)
    d.render("snowflake.png")


def draw_snowman():
    d = Drawing(16)
    body = [(512, 760, 220), (512, 470, 150)]
    head = (512, 260, 110)
    for (x, y, r) in body + [head]:
        d.fill(ellipse((x - r, y - r, x + r, y + r)), (236, 244, 252), angle=-35, pressure=0.45)
        d.line(stroke_ellipse(x, y, r, width=14, seed=int(y)), GREY, include=False)
    # bufanda
    scarf = [(390, 345), (634, 345), (640, 395), (384, 395)]
    tail = [(560, 380), (620, 380), (640, 520), (585, 525)]
    for s in (scarf, tail):
        d.fill(poly(s), RED, angle=70)
        d.line(stroke_poly(s, 10, seed=3), DRED, include=False)
    # sombrero
    brim = [(380, 170), (644, 170), (644, 200), (380, 200)]
    top = [(430, 30), (594, 30), (594, 175), (430, 175)]
    for s in (top, brim):
        d.fill(poly(s), BLACK, angle=-40, pressure=0.9)
    d.fill(poly([(430, 140), (594, 140), (594, 170), (430, 170)]), RED, include=False)
    # cara
    for x in (470, 554):
        d.fill(ellipse((x - 16, 230, x + 16, 262)), BLACK, overshoot=1, include=False)
    nose = [(505, 268), (520, 290), (610, 300)]
    d.fill(poly(nose), ORANGE, overshoot=2, include=False)
    for k in range(5):
        x = 455 + k * 28
        y = 315 + 12 * math.sin((k / 4) * math.pi)
        d.fill(ellipse((x - 8, y - 8, x + 8, y + 8)), BLACK, overshoot=0, include=False)
    # botones
    for y in (430, 500, 700):
        d.fill(ellipse((496, y - 16, 528, y + 16)), BLACK, overshoot=1, include=False)
    # brazos de rama
    for s in (-1, 1):
        arm = stroke_poly([(512 + s * 140, 470), (512 + s * 290, 380), (512 + s * 330, 330)], 14, closed=False, seed=s + 19)
        d.line(arm, BROWN)
        d.line(stroke_poly([(512 + s * 260, 400), (512 + s * 300, 440)], 12, closed=False, seed=s + 5), BROWN)
    d.render("snowman.png")


def draw_bell():
    d = Drawing(17)
    pts = [(512, 250)]
    for t in np.linspace(0, 1, 20):
        pts.append((512 + 130 * t + 60 * t * t + 90 * t ** 4, 250 + 560 * t))
    pts += [(820, 830), (204, 830)]
    for t in np.linspace(1, 0, 20):
        pts.append((512 - 130 * t - 60 * t * t - 90 * t ** 4, 250 + 560 * t))
    body = poly(pts)
    d.fill(body, GOLD, angle=-35)
    d.fill(poly([(330, 600), (690, 600), (720, 660), (300, 660)]), ORANGE, angle=30, include=False)
    d.line(stroke_poly(pts, 15, seed=6), (180, 120, 20))
    d.fill(ellipse((460, 820, 564, 920)), (200, 140, 30))
    # lazo rojo arriba
    for side in (-1, 1):
        loop = [(512, 240), (512 + side * 190, 150), (512 + side * 210, 300)]
        d.fill(poly(loop), RED, overshoot=3)
        d.line(stroke_poly(loop, 10, seed=side + 5), DRED, include=False)
    d.fill(ellipse((478, 205, 546, 273)), RED)
    d.render("bell.png")


def draw_stocking():
    d = Drawing(18)
    sock = [(380, 260), (640, 260), (640, 640), (760, 740), (720, 880), (520, 900), (380, 760)]
    d.fill(poly(sock), RED, angle=-35)
    d.line(stroke_poly(sock, 14, seed=2), DRED)
    cuff = [(350, 160), (670, 160), (670, 290), (350, 290)]
    d.fill(poly(cuff), (250, 250, 250), angle=20, pressure=0.4)
    d.line(stroke_poly(cuff, 12, seed=3), GREY)
    heel = [(560, 820), (720, 880), (690, 760)]
    d.fill(poly(heel), GREEN, include=False)
    d.fill(poly([(380, 420), (640, 420), (640, 470), (380, 470)]), GREEN, angle=60, include=False)
    for x in (420, 500, 580):
        sp = star_pts(x, 560, 30, 13)
        d.fill(poly(sp), YELLOW, overshoot=2, include=False)
    d.render("stocking.png")


def draw_bauble():
    d = Drawing(19)
    d.fill(ellipse((222, 290, 802, 870)), BLUE, angle=-35)
    band = ImageChops.multiply(poly([(200, 540), (830, 540), (830, 620), (200, 620)]), ellipse((222, 290, 802, 870)))
    d.fill(band, YELLOW, angle=60, include=False)
    for x in (330, 450, 570, 690):
        d.fill(ellipse((x - 22, 680, x + 22, 724)), (250, 250, 250), overshoot=1, pressure=0.6, include=False)
    d.fill(ellipse((330, 370, 420, 440)), LBLUE, pressure=0.6, include=False)
    d.line(stroke_ellipse(512, 580, 290, width=15, seed=4), DBLUE)
    cap = [(450, 220), (574, 220), (574, 300), (450, 300)]
    d.fill(poly(cap), GOLD, angle=80)
    d.line(stroke_poly(cap, 10, seed=1), (180, 120, 20))
    d.render("bauble.png")


# --------------------------------------------------------- textura de crayón
def crayon_tile(size=512, seed=3):
    """Mosaico blanco (para teñir con ImageColor3) que se repite sin cortes."""
    r = np.random.default_rng(abs(seed))
    big = Image.new("L", (size * 3, size * 3), 0)
    d = ImageDraw.Draw(big)
    for _ in range(260):
        a = math.radians(-35 + r.normal(0, 8))
        L = r.uniform(120, 420)
        x0, y0 = r.uniform(0, size), r.uniform(0, size)
        w = int(r.uniform(12, 22))
        val = int(255 * r.uniform(0.7, 1.0))
        pts = [(x0 + math.cos(a) * t + r.normal(0, 1.2), y0 + math.sin(a) * t + r.normal(0, 1.2)) for t in np.linspace(0, L, 12)]
        for ox in (0, size, 2 * size):
            for oy in (0, size, 2 * size):
                d.line([(x + ox, y + oy) for x, y in pts], fill=val, width=w)
    cov = arr(big.crop((size, size, 2 * size, 2 * size)))
    # grano también periódico: ruido en un mosaico 3×3 y recorte del centro
    n = (np.random.default_rng(seed + 1).random((size, size)) * 255).astype(np.uint8)
    tiled = Image.fromarray(np.tile(n, (3, 3)))
    g = norm(np.asarray(tiled.filter(ImageFilter.GaussianBlur(1.2)), np.float32)[size:2 * size, size:2 * size])
    alpha = np.clip(0.55 + cov * 0.45, 0, 1) * np.clip((g - 0.12) * 4, 0.25, 1)
    rgba = np.ones((size, size, 4), np.float32)
    shade = 0.86 + 0.14 * cov
    rgba[..., 0:3] *= shade[..., None]
    rgba[..., 3] = alpha
    img = Image.fromarray((rgba * 255).astype(np.uint8))
    img.save(os.path.join(OUT, "crayon_fill.png"))
    print("ok crayon_fill.png")


if __name__ == "__main__":
    os.makedirs(OUT, exist_ok=True)
    which = sys.argv[2] if len(sys.argv) > 2 else "all"
    jobs = {
        "star": draw_star, "tree": draw_tree, "cane": draw_cane, "gift": draw_gift,
        "snowflake": draw_snowflake, "snowman": draw_snowman, "bell": draw_bell,
        "stocking": draw_stocking, "bauble": draw_bauble, "crayon": crayon_tile,
    }
    for k, f in jobs.items():
        if which in ("all", k):
            f()
