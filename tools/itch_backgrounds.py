"""itch.io 테마 그림 두 장을 만든다.

  docs/itch/background.png  페이지 바깥 배경. 사방으로 이어 붙는 640×640 무늬(먹초록 바탕에 작물 아이콘 그림자)
  docs/itch/embed_bg.png    게임 창에서 "Run game" 단추 뒤에 보이는 1280×720 그림
                            (docs/itch/embed_scene.jpg: 게임 안 장면. tools/itch_shots.sh 가 다시 찍는다)

  python3 tools/itch_backgrounds.py [결과 폴더]
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
BASE = (38, 53, 43)
MARK = (53, 72, 58)
SIZE = 640
GRID = 4
ICONS = ["turnip", "corn", "strawberry", "pumpkin", "carrot", "chestnut", "tomato", "garlic"]


def tile(out):
    big = SIZE * 2  # 두 배로 그려 줄인다
    img = Image.new("RGB", (big, big), BASE)
    step = big // GRID
    for row in range(GRID):
        for col in range(GRID):
            icon = Image.open(os.path.join(ROOT, "assets/ui/icons", ICONS[(col + row * 3) % len(ICONS)] + ".png")).convert("RGBA")
            icon = icon.resize((150, 150), Image.LANCZOS).rotate((-16, 12, -8, 18)[(row + col * 2) % 4], Image.BICUBIC, expand=True)
            # 밝은 곳과 어두운 곳을 조금 남겨 무슨 작물인지 알아보게 한다
            lum = icon.convert("L").point(lambda v: 150 + int(v * 0.4))
            mask = Image.composite(lum, Image.new("L", icon.size, 0), icon.getchannel("A"))
            x = col * step + (step // 2 if row % 2 else 0) + (step - icon.width) // 2
            y = row * step + (step - icon.height) // 2
            # 오른쪽 끝을 넘는 것은 왼쪽에도 그려 이음새를 없앤다
            for dx in (0, -big):
                img.paste(MARK, (x + dx, y), mask)
    img.resize((SIZE, SIZE), Image.LANCZOS).save(out, optimize=True)


def embed(out):
    img = Image.open(os.path.join(ROOT, "docs/itch/embed_scene.jpg")).convert("RGB").resize((1280, 720), Image.LANCZOS)
    # 단추가 놓이는 가운데를 부드럽게 어둡게
    mask = Image.new("L", img.size, 0)
    ImageDraw.Draw(mask).ellipse([340, 210, 940, 510], fill=120)
    mask = mask.filter(ImageFilter.GaussianBlur(90))
    Image.composite(Image.new("RGB", img.size, (22, 30, 24)), img, mask).save(out, optimize=True)


if __name__ == "__main__":
    folder = sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "docs/itch")
    for name, make in (("background.png", tile), ("embed_bg.png", embed)):
        path = os.path.join(folder, name)
        make(path)
        print("saved", path, os.path.getsize(path), "bytes")
