"""단색 배경 그림에서 물건만 오려 낸다(채집물 아이콘·땅에 세우는 그림).

가장자리에서부터 배경색과 비슷한 픽셀만 번져 나가며 지우므로(flood fill), 물건 안쪽의 흰색·회색(눈, 마늘 뿌리)은 남는다.
가장자리는 1px 깎고 살짝 흐리게 해 계단을 없앤다. 물건 크기에 맞춰 잘라 정사각형으로 맞춘다.

  python3 tools/icons/cutout.py IN.png OUT.png [--size 192] [--tol 22]
"""
import argparse
from collections import deque

import numpy as np
from PIL import Image, ImageFilter


def cutout(src, size=192, tol=22.0):
    im = np.asarray(Image.open(src).convert("RGB"), dtype=np.float32)
    h, w, _ = im.shape
    corners = np.array([im[2, 2], im[2, w - 3], im[h - 3, 2], im[h - 3, w - 3]])
    bg = np.median(corners, axis=0)
    near = np.linalg.norm(im - bg, axis=2) < tol
    seen = np.zeros((h, w), bool)
    q = deque()
    for x in range(w):
        for y in (0, h - 1):
            if near[y, x] and not seen[y, x]:
                seen[y, x] = True
                q.append((y, x))
    for y in range(h):
        for x in (0, w - 1):
            if near[y, x] and not seen[y, x]:
                seen[y, x] = True
                q.append((y, x))
    while q:
        y, x = q.popleft()
        for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            ny, nx = y + dy, x + dx
            if 0 <= ny < h and 0 <= nx < w and not seen[ny, nx] and near[ny, nx]:
                seen[ny, nx] = True
                q.append((ny, nx))
    # 잎 사이에 갇힌 배경(가장자리와 이어지지 않은 곳)도 배경색과 아주 가깝고 덩어리가 크면 지운다.
    from scipy import ndimage
    tight = (np.linalg.norm(im - bg, axis=2) < tol * 0.5) & ~seen
    lab, n = ndimage.label(tight)
    if n:
        sizes = ndimage.sum(tight, lab, range(1, n + 1))
        seen |= np.isin(lab, np.nonzero(sizes >= 30)[0] + 1)
    alpha = Image.fromarray(((~seen) * 255).astype(np.uint8))
    alpha = alpha.filter(ImageFilter.MinFilter(3)).filter(ImageFilter.GaussianBlur(1.2))
    rgba = Image.open(src).convert("RGBA")
    rgba.putalpha(alpha)
    box = alpha.point(lambda a: 255 if a > 20 else 0).getbbox()
    rgba = rgba.crop(box)
    side = int(max(rgba.size) * 1.06)
    canvas = Image.new("RGBA", (side, side), (0, 0, 0, 0))
    # 아래쪽에 붙여 둔다(땅에 세울 때 발이 바닥에 닿게)
    canvas.paste(rgba, ((side - rgba.size[0]) // 2, side - rgba.size[1] - int(side * 0.02)))
    return canvas.resize((size, size), Image.LANCZOS)


if __name__ == "__main__":
    ap = argparse.ArgumentParser()
    ap.add_argument("src")
    ap.add_argument("out")
    ap.add_argument("--size", type=int, default=192)
    ap.add_argument("--tol", type=float, default=22.0)
    a = ap.parse_args()
    cutout(a.src, a.size, a.tol).save(a.out, optimize=True)
