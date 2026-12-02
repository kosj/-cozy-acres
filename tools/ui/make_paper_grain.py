"""크라프트지 결 무늬(바둑판처럼 이어지는 256×256)를 만든다.

흰색 + 알파(섬유 짙기)로 저장해서 PaperStyle.grain_color 로 색과 세기를 정한다.
    python3 tools/ui/make_paper_grain.py
"""
import math
import random
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

N = 256
OUT = Path(__file__).resolve().parents[2] / "assets" / "ui" / "paper_grain.png"


def main() -> None:
    rnd = random.Random(7)
    # 큰 얼룩: 저해상도 무작위 값을 부드럽게 키운다(가장자리를 감싸 이어지게).
    small = Image.new("L", (16, 16))
    small.putdata([rnd.randint(0, 255) for _ in range(256)])
    tiled = Image.new("L", (48, 48))
    for x in range(3):
        for y in range(3):
            tiled.paste(small, (x * 16, y * 16))
    blot = tiled.resize((N * 3, N * 3), Image.BICUBIC).crop((N, N, N * 2, N * 2))
    blot = blot.point(lambda v: int(max(0, v - 120) * 0.55))

    # 섬유: 짧고 살짝 휜 선. 가장자리를 넘으면 반대편에도 그린다.
    fib = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(fib)
    for _ in range(900):
        x, y = rnd.uniform(0, N), rnd.uniform(0, N)
        ang = rnd.uniform(0, math.pi)
        length = rnd.uniform(3, 14)
        bend = rnd.uniform(-0.4, 0.4)
        val = rnd.randint(60, 190)
        pts = []
        for i in range(6):
            t = i / 5
            a = ang + bend * t
            pts.append((x + math.cos(a) * length * t, y + math.sin(a) * length * t))
        for ox in (-N, 0, N):
            for oy in (-N, 0, N):
                d.line([(px + ox, py + oy) for px, py in pts], fill=val, width=1)
    # 점 티끌
    for _ in range(500):
        x, y = rnd.randrange(N), rnd.randrange(N)
        d.point((x, y), fill=rnd.randint(80, 220))
    fib = fib.filter(ImageFilter.GaussianBlur(0.4))

    alpha = ImageChops.add(fib, blot)
    img = Image.new("RGBA", (N, N), (255, 255, 255, 0))
    img.putalpha(alpha)
    img.save(OUT)
    print(OUT, img.size)


if __name__ == "__main__":
    main()
