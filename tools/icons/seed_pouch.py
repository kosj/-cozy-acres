"""씨앗 아이콘: 기존 씨앗 주머니 그림에 작물 아이콘을 얹는다.

사용 예
  python3 tools/icons/seed_pouch.py assets/ui/icons strawberry cauliflower garlic

assets/ui/icons/<작물>.png 를 줄여 주머니 가운데에 붙여 <작물>_seeds.png 로 저장한다.
주머니 바탕은 carrot_seeds.png 에서 당근을 지워 만든다(색이 주머니 색과 다른 픽셀만 지운다).
"""

import sys
from pathlib import Path

from PIL import Image

FILL = (214, 184, 138, 255)
BAND = (150, 112, 72, 255)


def pouch(icons: Path) -> Image.Image:
    """carrot_seeds.png 에서 당근을 지운 빈 주머니."""
    base = Image.open(icons / "carrot_seeds.png").convert("RGBA")
    px = base.load()
    # 주머니 목 아래 어두운 띠(42~46행)를 다시 칠한다. 당근 잎이 덮고 있던 곳이다.
    for y in range(42, 47):
        for x in range(41, 88):
            px[x, y] = BAND
    # 몸통 안쪽은 한 가지 색이다. 당근이 있던 자리를 그 색으로 덮는다.
    for y in range(47, 106):
        for x in range(30, 99):
            px[x, y] = FILL
    return base


def main():
    icons = Path(sys.argv[1])
    base = pouch(icons)
    for crop in sys.argv[2:]:
        icon = Image.open(icons / f"{crop}.png").convert("RGBA")
        bbox = icon.getbbox()
        if bbox:
            icon = icon.crop(bbox)
        scale = 58.0 / max(icon.size)
        icon = icon.resize((max(1, round(icon.size[0] * scale)), max(1, round(icon.size[1] * scale))), Image.LANCZOS)
        out = base.copy()
        out.alpha_composite(icon, (64 - icon.size[0] // 2, 76 - icon.size[1] // 2))
        out.save(icons / f"{crop}_seeds.png")
        print("saved", icons / f"{crop}_seeds.png")


if __name__ == "__main__":
    main()
