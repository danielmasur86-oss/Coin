"""Ikona Bite City: czerwony księżyc z odgryzionym kawałkiem nad sylwetką miasta.
Użycie: python3 tools/gen_icon.py assets/icon
Zapisuje icon_512.png (sklep), icon_192.png (launcher) oraz warstwy ikony adaptacyjnej 432x432."""
import sys, os, random
from PIL import Image, ImageDraw, ImageFilter

S = 4  # nadpróbkowanie dla gładkich krawędzi


def background(n):
    img = Image.new("RGB", (n, n))
    d = ImageDraw.Draw(img)
    for y in range(n):
        t = y / n
        c = (int(18 + 60 * t), int(8 + 10 * t), int(12 + 8 * t))
        d.line([(0, y), (n, y)], fill=c)
    glow = Image.new("RGBA", (n, n), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow)
    gd.ellipse([n * 0.15, n * 0.1, n * 0.85, n * 0.8], fill=(170, 25, 20, 120))
    glow = glow.filter(ImageFilter.GaussianBlur(n / 10))
    img.paste(glow, (0, 0), glow)
    return img


def city(n, img):
    d = ImageDraw.Draw(img)
    rnd = random.Random(7)
    x = 0
    while x < n:
        w = rnd.randint(n // 14, n // 7)
        h = rnd.randint(int(n * 0.12), int(n * 0.3))
        d.rectangle([x, n - h, x + w, n], fill=(14, 7, 9))
        for _ in range(rnd.randint(0, 2)):
            wx = x + rnd.randint(2, max(3, w - 6))
            wy = n - h + rnd.randint(4, max(5, h - 8))
            d.rectangle([wx, wy, wx + n // 90, wy + n // 90], fill=(255, 150, 70))
        x += w + rnd.randint(0, n // 60)


def moon(n, cx, cy, r):
    big = n * S
    m = Image.new("L", (big, big), 0)
    d = ImageDraw.Draw(m)
    d.ellipse([(cx - r) * S, (cy - r) * S, (cx + r) * S, (cy + r) * S], fill=255)
    # Odgryzienie: trzy koła w prawym górnym rogu (ślad zębów).
    br = r * 0.3
    for ang_x, ang_y in [(0.62, -0.55), (0.82, -0.18), (0.32, -0.82)]:
        bx, by = cx + r * ang_x, cy + r * ang_y
        d.ellipse([(bx - br) * S, (by - br) * S, (bx + br) * S, (by + br) * S], fill=0)
    m = m.resize((n, n), Image.LANCZOS)
    col = Image.new("RGBA", (n, n))
    cd = ImageDraw.Draw(col)
    for i in range(int(r), 0, -1):
        t = i / r
        c = (int(110 + 120 * (1 - t) ** 0.6), int(14 + 70 * (1 - t) ** 2), int(12 + 50 * (1 - t) ** 2), 255)
        ox, oy = cx - r * 0.25 * (1 - t), cy - r * 0.25 * (1 - t)
        cd.ellipse([ox - i, oy - i, ox + i, oy + i], fill=c)
    col.putalpha(m)
    # Krople krwi spod odgryzienia.
    dd = ImageDraw.Draw(col)
    for dx, ln in [(0.5, 0.5), (0.72, 0.32)]:
        x0 = cx + r * dx
        y0 = cy + (r * r - (r * dx) ** 2) ** 0.5 * 0.98
        w = r * 0.07
        dd.rectangle([x0 - w / 2, y0 - w, x0 + w / 2, y0 + r * ln], fill=(150, 12, 14, 255))
        dd.ellipse([x0 - w * 0.8, y0 + r * ln - w * 0.8, x0 + w * 0.8, y0 + r * ln + w * 0.8], fill=(150, 12, 14, 255))
    return col


def main(out):
    os.makedirs(out, exist_ok=True)
    full = background(1024)
    city(1024, full)
    full.paste(moon(1024, 500, 450, 300), (0, 0), moon(1024, 500, 450, 300))
    full.resize((512, 512), Image.LANCZOS).save(os.path.join(out, "icon_512.png"))
    full.resize((192, 192), Image.LANCZOS).save(os.path.join(out, "icon_192.png"))
    bg = background(432)
    city(432, bg)
    bg.save(os.path.join(out, "adaptive_background_432.png"))
    fg = moon(432, 212, 200, 100)
    fg.save(os.path.join(out, "adaptive_foreground_432.png"))


if __name__ == "__main__":
    main(sys.argv[1])
