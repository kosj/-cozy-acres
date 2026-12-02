"""구운(bake) 텍스처 아틀라스의 검은 바탕을 가까운 섬 색으로 채운다.

VARCO 모델을 다시 UV 펴고 구우면 작은 섬 수백 개가 검은 바탕 위에 놓인다(구울 때 둘레 8px만 채움).
게임 카메라 거리에서는 텍스처를 1/8~1/16 크기 밉맵으로 읽으므로 섬 하나가 2~3px 이 되고,
검은 바탕이 섞여 들어 캐릭터 얼굴·옷에 거무스름한 얼룩이 생긴다(코가 갈색으로 보이던 것).

삼각형이 덮지 않는 곳(덮는 곳 둘레 2px 은 남김)을 가장 가까운 섬 픽셀 색으로 채운다(보로노이 채움).
구울 때 채운 둘레(8px)도 바깥쪽이 검정과 섞여 탁하므로 함께 다시 채운다. 몇 번을 돌려도 결과가 같다.
섬마다 자기 칸을 넓게 차지하므로 작은 밉맵에서도 옆 섬이나 검정과 덜 섞인다.
노멀맵도 같은 방법으로 채운다(검은 바탕은 잘못된 노멀이라 가장자리가 어둡게 비친다).

glb 안의 이미지를 바꿔 끼우고(뼈대·동작·메시는 그대로), Godot 이 풀어 둔 PNG 도 같이 덮어쓴다.

  python3 tools/textures/fill_atlas.py assets/models/characters/char_player.glb [...]
  python3 tools/textures/fill_atlas.py --all          # assets/models 아래 전부(바탕이 거의 없으면 건너뜀)
  python3 tools/textures/fill_atlas.py --check FILE   # 바꾸지 않고 비율만
"""
import glob
import io
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

sys.path.insert(0, os.path.dirname(__file__))
import glb_io  # noqa: E402

# 삼각형이 덮은 곳에서 이만큼(px)은 원래 색을 지킨다(구울 때 채운 둘레 안쪽)
KEEP = 2


def coverage(uv_tris, size):
    w, h = size
    mask = Image.new("L", size, 0)
    d = ImageDraw.Draw(mask)
    for tri in uv_tris:
        d.polygon([(u * w, v * h) for u, v in tri], fill=255)
    m = np.array(mask) > 0
    return ndimage.binary_dilation(m, iterations=KEEP)


def fill(img, valid):
    """valid 가 아닌 픽셀을 가장 가까운 valid 픽셀 색으로"""
    a = np.array(img)
    _, (iy, ix) = ndimage.distance_transform_edt(~valid, return_indices=True)
    return Image.fromarray(a[iy, ix], img.mode)


def process(path, check_only=False):
    j, binary = glb_io.read(path)
    if not j.get("images"):
        return None
    _, uv = glb_io.triangles(j, binary)
    names = [im.get("name") for im in j["images"]]
    albedo_name = next((n for n in names if n and "albedo" in n), None) or names[0]
    albedo = Image.open(io.BytesIO(glb_io.image_bytes(j, binary, albedo_name)))
    cov = coverage(uv, albedo.size)
    background = ~cov
    ratio = background.mean()
    report = f"{os.path.relpath(path)}: 바탕 {ratio * 100:.1f}%"
    if check_only or ratio < 0.01:
        return report + (" (건너뜀)" if ratio < 0.01 and not check_only else "")
    valid = ~background
    folder = os.path.dirname(path)
    stem = os.path.splitext(os.path.basename(path))[0]
    for name in names:
        data = glb_io.image_bytes(j, binary, name)
        img = Image.open(io.BytesIO(data))
        if img.size != albedo.size:
            v = np.array(Image.fromarray(valid).resize(img.size, Image.NEAREST))
        else:
            v = valid
        out = fill(img, v)
        buf = io.BytesIO()
        out.save(buf, "PNG", optimize=True)
        j, binary = glb_io.replace_image(j, binary, name, buf.getvalue())
        # Godot 이 풀어 둔 PNG(<glb 이름>_<이미지 이름>.png)도 같이 바꾼다
        extracted = os.path.join(folder, f"{stem}_{name}.png")
        if os.path.exists(extracted):
            out.save(extracted, "PNG", optimize=True)
    glb_io.write(path, j, binary)
    return report + " → 채움"


def main():
    args = sys.argv[1:]
    check = "--check" in args
    args = [a for a in args if a != "--check"]
    if "--all" in args:
        args = sorted(glob.glob("assets/models/**/*.glb", recursive=True))
    for p in args:
        r = process(p, check)
        if r:
            print(r)


if __name__ == "__main__":
    main()
