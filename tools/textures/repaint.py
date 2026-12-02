"""구운 텍스처의 얼룩을 3D 자리로 골라 고친다(텍스처 섬이 흩어져 있어 그림판으로는 찾기 어렵다).

규칙마다 모델 공간(glTF: +Y 위, +Z 앞, 캐릭터는 T자세) 상자 두 개를 준다.
- ref: 바른 색을 가진 곳(예: 볼). 그 삼각형 텍셀의 밝은 쪽 중앙값을 기준색으로 쓴다.
- box: 고칠 곳(예: 코끝). 이 삼각형 텍셀 중 기준색과 많이 다른 것을 기준색으로 바꾸되 밝기 차이는 조금 남겨 형태를 지킨다.
고친 뒤 fill_atlas.py 로 바탕을 다시 채워야 둘레도 맞는다(아래 main 이 함께 한다). 여러 번 돌려도 된다.

  python3 tools/textures/repaint.py            # RULES 에 적힌 모델 전부(원본은 git 에서 다시 꺼내 쓴다)
"""
import io
import os
import sys

import numpy as np
from PIL import Image, ImageDraw
from scipy import ndimage

sys.path.insert(0, os.path.dirname(__file__))
import fill_atlas  # noqa: E402
import glb_io  # noqa: E402

RULES = {
    "assets/models/characters/char_player.glb": [
        # 코끝: 머리카락 색이 구워져 갈색 얼룩이 됐다 → 볼 피부색. 눈(y 1.45 위)은 건드리지 않게 좁게 잡는다.
        {"box": ((-0.045, 1.365, 0.165), (0.045, 1.435, 0.3)), "ref": ((-0.12, 1.31, 0.1), (0.12, 1.35, 0.3))},
    ],
}


def _select(centers, box):
    lo, hi = np.array(box[0]), np.array(box[1])
    return np.all((centers >= lo) & (centers <= hi), axis=1)


def _mask(uv_tris, size, dilate=0):
    w, h = size
    m = Image.new("L", size, 0)
    d = ImageDraw.Draw(m)
    for tri in uv_tris:
        d.polygon([(u * w, v * h) for u, v in tri], fill=255)
    a = np.array(m) > 0
    return ndimage.binary_dilation(a, iterations=dilate) if dilate else a


def repaint(path, rules):
    j, binary = glb_io.read(path)
    pos, uv = glb_io.triangles(j, binary)
    centers = pos.mean(1)
    name = next(im["name"] for im in j["images"] if "albedo" in im.get("name", ""))
    img = Image.open(io.BytesIO(glb_io.image_bytes(j, binary, name))).convert("RGB")
    a = np.array(img).astype(np.float32)
    for rule in rules:
        ref_m = _mask(uv[_select(centers, rule["ref"])], img.size)
        px = a[ref_m]
        lum = px.mean(1)
        ref = np.median(px[lum >= np.percentile(lum, 40)], axis=0)
        sel = _select(centers, rule["box"])
        m = _mask(uv[sel], img.size, dilate=1)
        cur = a[m]
        dist = np.linalg.norm(cur - ref, axis=1)
        # 15 이하 차이는 그대로, 45 이상은 완전히 바꿈
        w = np.clip((dist - 15.0) / 30.0, 0.0, 1.0)[:, None]
        shade = np.clip(cur.mean(1) / ref.mean(), 0.86, 1.04)[:, None] ** 0.5
        a[m] = cur * (1 - w) + (ref * shade) * w
        print(f"{os.path.relpath(path)}: 삼각형 {sel.sum()}개, 텍셀 {m.sum()}개, 기준색 {ref.astype(int)}")
    out = Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))
    buf = io.BytesIO()
    out.save(buf, "PNG", optimize=True)
    j, binary = glb_io.replace_image(j, binary, name, buf.getvalue())
    glb_io.write(path, j, binary)


def main():
    for path, rules in RULES.items():
        repaint(path, rules)
        print(fill_atlas.process(path))


if __name__ == "__main__":
    main()
