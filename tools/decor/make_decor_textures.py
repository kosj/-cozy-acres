"""월드 꾸미기용 그림을 만든다(이 프로젝트에서 직접 그림, 라이선스 걱정 없음).

- assets/textures/decor/leaves.png: 덤불 잎(512×512, 바둑판처럼 이어짐). 나무(tree_oak)와 비슷한 잎 무더기 붓질.
- assets/textures/decor/wildflowers.png: 들꽃 4종 아틀라스(1024×256, 칸마다 꽃 무더기, 투명 바탕).
  0 데이지(흰), 1 미나리아재비(노랑), 2 코스모스(분홍), 3 제비꽃(보라). 칸 아래가 땅이다.

    python3 tools/decor/make_decor_textures.py
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

OUT = Path(__file__).resolve().parents[2] / "assets" / "textures" / "decor"
GREENS = [(74, 112, 46), (92, 132, 52), (112, 150, 60), (134, 168, 66), (156, 182, 72), (60, 94, 40)]


def leaf_poly(cx, cy, length, width, angle):
    pts = []
    for i in range(12):
        t = i / 11.0
        x = (t - 0.5) * length
        y = math.sin(t * math.pi) * width * 0.5
        pts.append((x, y))
    for i in range(12):
        t = 1.0 - i / 11.0
        x = (t - 0.5) * length
        y = -math.sin(t * math.pi) * width * 0.5
        pts.append((x, y))
    ca, sa = math.cos(angle), math.sin(angle)
    return [(cx + x * ca - y * sa, cy + x * sa + y * ca) for x, y in pts]


def leaves(n=512, seed=3):
    rnd = random.Random(seed)
    img = Image.new("RGB", (n, n), GREENS[1])
    d = ImageDraw.Draw(img)
    for layer, count in enumerate([700, 900, 700]):
        for _ in range(count):
            cx, cy = rnd.uniform(0, n), rnd.uniform(0, n)
            length = rnd.uniform(18, 34)
            width = length * rnd.uniform(0.45, 0.7)
            ang = rnd.uniform(0, math.pi)
            shade = GREENS[min(len(GREENS) - 1, max(0, rnd.choice([0, 1, 1, 2, 2, 3]) + layer - 1))]
            if layer == 2 and rnd.random() < 0.18:
                shade = GREENS[4]
            for ox in (-n, 0, n):
                for oy in (-n, 0, n):
                    d.polygon(leaf_poly(cx + ox, cy + oy, length, width, ang), fill=shade)
    img = img.filter(ImageFilter.GaussianBlur(0.6))
    img.save(OUT / "leaves.png")


def flower_head(d, cx, cy, r, petals, petal_color, center_color, rnd, petal_len=1.0, petal_w=0.42):
    rot = rnd.uniform(0, math.tau)
    for i in range(petals):
        a = rot + math.tau * i / petals
        px, py = cx + math.cos(a) * r * 0.55 * petal_len, cy + math.sin(a) * r * 0.42 * petal_len
        d.polygon(leaf_poly(px, py, r * 1.05 * petal_len, r * petal_w * 1.6, a), fill=petal_color)
    shade = tuple(max(0, c - 40) for c in petal_color)
    d.ellipse([cx - r * 0.22, cy - r * 0.18, cx + r * 0.22, cy + r * 0.18], fill=center_color, outline=shade)


def wildflowers(cell=256, seed=7):
    kinds = [
        # 꽃잎 수, 꽃잎 색, 가운데 색, 크기, 꽃 개수
        (12, (246, 244, 236), (236, 196, 60), 31, 6),
        (5, (246, 208, 58), (196, 150, 36), 26, 7),
        (8, (236, 140, 178), (230, 196, 90), 33, 5),
        (5, (150, 112, 206), (238, 214, 110), 21, 8),
    ]
    atlas = Image.new("RGBA", (cell * len(kinds), cell), (0, 0, 0, 0))
    for k, (petals, pc, cc, size, count) in enumerate(kinds):
        rnd = random.Random(seed + k)
        img = Image.new("RGBA", (cell, cell), (0, 0, 0, 0))
        d = ImageDraw.Draw(img)
        heads = []
        for i in range(count):
            bx = cell * 0.5 + rnd.uniform(-0.32, 0.32) * cell
            top = cell * rnd.uniform(0.3, 0.62)
            heads.append((bx + rnd.uniform(-14, 14), top, bx))
        # 잎(아래) → 줄기 → 꽃(위)
        for _ in range(count * 3):
            x = cell * 0.5 + rnd.uniform(-0.38, 0.38) * cell
            y = cell * rnd.uniform(0.78, 0.97)
            d.polygon(leaf_poly(x, y, rnd.uniform(26, 44), rnd.uniform(9, 14), rnd.uniform(-2.4, -0.7)), fill=rnd.choice(GREENS[:4]) + (255,))
        for hx, hy, bx in heads:
            d.line([(bx, cell - 2), ((bx + hx) * 0.5, (hy + cell) * 0.5), (hx, hy)], fill=(70, 104, 44, 255), width=4, joint="curve")
        for hx, hy, _ in sorted(heads, key=lambda h: h[1], reverse=True):
            flower_head(d, hx, hy, size * rnd.uniform(0.85, 1.15), petals, pc + (255,), cc + (255,), rnd)
        atlas.paste(img, (k * cell, 0))
    atlas.save(OUT / "wildflowers.png")


if __name__ == "__main__":
    OUT.mkdir(parents=True, exist_ok=True)
    leaves()
    wildflowers()
    print("wrote", OUT / "leaves.png", OUT / "wildflowers.png")
