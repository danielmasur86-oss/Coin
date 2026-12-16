"""Generuje tekstury kęp liści (RGBA) dla proceduralnych drzew: liściaste i iglaste.
Uruchom: python3 tools/gen_leaves.py  (wymaga Pillow). Wynik: assets/trees/leaves_*.png"""
import math, random
from PIL import Image, ImageDraw, ImageFilter

S = 512
random.seed(7)


def leaf(dr, x, y, ang, L, W, col):
    pts = []
    for i in range(13):
        t = i / 12
        w = math.sin(t * math.pi) ** 0.8 * W
        pts.append((t * L, w))
    pts += [(t, -w) for (t, w) in reversed(pts[1:-1])]
    c, s = math.cos(ang), math.sin(ang)
    dr.polygon([(x + px * c - py * s, y + px * s + py * c) for px, py in pts], fill=col)


def broad(path, base):
    img = Image.new("RGBA", (S * 2, S * 2), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    C = S
    # gałązki
    for _ in range(9):
        a = random.uniform(0, math.tau)
        r = random.uniform(0.5, 0.85) * C
        dr.line([(C, C), (C + math.cos(a) * r, C + math.sin(a) * r)], fill=(70, 52, 36, 255), width=6)
    for i in range(900):
        # gęściej w środku, rzadziej na brzegu (postrzępiona kępa)
        r = C * 0.92 * math.sqrt(random.random()) ** 0.8
        a = random.uniform(0, math.tau)
        x, y = C + math.cos(a) * r, C + math.sin(a) * r
        depth = random.random()
        k = 0.55 + 0.6 * depth - 0.25 * (r / C)
        g = [int(min(255, max(0, base[j] * k + random.randint(-14, 14)))) for j in range(3)]
        if random.random() < 0.08:
            g = [min(255, int(g[0] * 1.25 + 20)), min(255, int(g[1] * 1.15 + 15)), g[2]]
        leaf(dr, x, y, random.uniform(0, math.tau), random.uniform(40, 62), random.uniform(13, 19), tuple(g) + (255,))
    img = img.resize((S, S), Image.LANCZOS)
    # wyostrzenie maski alfa (alpha scissor)
    a = img.split()[3].point(lambda v: 255 if v > 110 else 0)
    img.putalpha(a)
    # kolor pod przezroczystymi pikselami = średni kolor (brak ciemnych obwódek w mipmapach)
    bg = Image.new("RGBA", (S, S), tuple(int(c * 0.8) for c in base) + (0,))
    bg.paste(img, (0, 0), img)
    bg.putalpha(a)
    bg.save(path)


def needles(path, base):
    img = Image.new("RGBA", (S * 2, S * 2), (0, 0, 0, 0))
    dr = ImageDraw.Draw(img)
    # Gałązka świerka: oś pozioma, igły na boki, opadające końce.
    for row in range(5):
        y0 = S * 2 * (0.15 + row * 0.17)
        dr.line([(40, y0), (S * 2 - 40, y0 + 30)], fill=(60, 45, 32, 255), width=7)
        for i in range(300):
            t = random.random()
            x = 40 + t * (S * 2 - 80)
            y = y0 + t * 30
            side = random.choice([-1, 1])
            L = random.uniform(30, 70) * (1.0 - 0.5 * abs(t - 0.5))
            a = side * random.uniform(0.6, 1.3) + 0.3
            k = random.uniform(0.6, 1.15)
            col = tuple(int(min(255, base[j] * k)) for j in range(3)) + (255,)
            dr.line([(x, y), (x + math.cos(a) * L * 0.4, y + math.sin(a) * L)], fill=col, width=4)
    img = img.resize((S, S), Image.LANCZOS)
    a = img.split()[3].point(lambda v: 255 if v > 100 else 0)
    bg = Image.new("RGBA", (S, S), tuple(int(c * 0.8) for c in base) + (0,))
    bg.paste(img, (0, 0), img)
    bg.putalpha(a)
    bg.save(path)


broad("assets/trees/leaves_broad.png", (78, 112, 46))
needles("assets/trees/leaves_pine.png", (40, 70, 42))
