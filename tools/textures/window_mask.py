"""건물 창문 불빛 그림: 밤에 창문만 따뜻하게 빛나도록 알베도와 같은 UV 의 발광(emission) 그림을 만든다.

VARCO 건물은 창문이 따로 된 면이 아니라 벽 텍스처에 그려져 있다. 그래서 창문마다 모델 공간의 대략적인
상자(어느 벽 쪽인지 + x/z 범위 + 높이)를 적어 두고, 그 벽 면의 텍셀 중 상자 안에 들고 유리 색인 것만 칠한다.
  - glass: 푸른 유리이거나 어두운 유리창(창틀·덧문·꽃은 빠진다) → 따뜻한 불빛 색
  - all:   상자 안 전부(가게 진열창처럼 안이 보이는 곳) → 알베도에 불빛을 섞은 색
상자는 tools/textures/window_mask.py --sides /tmp/dir 로 찍은 벽 정사영(0.5m 격자)을 보고 정했다.

  python3 tools/textures/window_mask.py [--only bld_farmhouse] [--debug /tmp/dir]
결과: assets/models/buildings/<stem>_windows.png (게임에서는 WindowGlow 가 밤에 켠다)
"""
import argparse
import os
import sys

import numpy as np
from PIL import Image, ImageFilter

sys.path.insert(0, os.path.dirname(__file__))
import glb_io  # noqa: E402

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
DIR = os.path.join(ROOT, "assets", "models", "buildings")
WARM = np.array([1.0, 0.72, 0.38])

# (벽 쪽, 가로 범위, 높이 범위, 방식). 벽 쪽 z/-z 의 가로는 x, x/-x 의 가로는 z.
WINDOWS = {
    "bld_farmhouse": [
        ("z", (-2.25, -1.2), (1.4, 2.5), "glass"),
        ("z", (1.42, 2.47), (1.4, 2.5), "glass"),
        ("-z", (0.85, 2.5), (1.5, 2.5), "glass"),
    ],
    "bld_general_store": [
        ("z", (-2.45, 0.48), (1.62, 3.38), "all"),
        ("z", (1.5, 2.35), (2.05, 3.08), "glass"),
        ("x", (-1.4, 0.45), (1.4, 3.28), "glass"),
        ("-x", (-1.38, 0.46), (1.42, 3.3), "glass"),
    ],
    "bld_cottage_a": [
        ("z", (-0.68, 0.53), (3.72, 4.8), "glass"),
        ("z", (0.4, 1.72), (1.4, 2.6), "glass"),
        ("x", (-0.82, 0.8), (1.28, 2.6), "glass"),
        ("-z", (-0.76, 0.51), (3.8, 4.9), "glass"),
    ],
    "bld_cottage_b": [
        ("z", (-0.7, 1.43), (0.88, 2.28), "glass"),
        ("x", (-0.65, 0.5), (3.55, 4.62), "glass"),
        ("x", (0.88, 1.96), (1.07, 2.14), "glass"),
        ("-x", (-0.74, 0.57), (3.62, 4.7), "glass"),
        ("-x", (-2.12, -0.83), (1.0, 2.28), "glass"),
        ("-z", (-0.28, 0.99), (0.88, 2.14), "glass"),
    ],
}
SIDE = {"z": (2, 1.0), "-z": (2, -1.0), "x": (0, 1.0), "-x": (0, -1.0)}


def tri_normals(pos):
    n = np.cross(pos[:, 1] - pos[:, 0], pos[:, 2] - pos[:, 0])
    return n / np.maximum(np.linalg.norm(n, axis=1, keepdims=True), 1e-9)


def is_glass(rgb):
    r, g, b = rgb[..., 0], rgb[..., 1], rgb[..., 2]
    bluish = (b > r + 0.06) & (b >= g - 0.03)
    dark = rgb.max(-1) < 0.33
    return bluish | dark


def build(stem, debug=None):
    j, binary = glb_io.read(os.path.join(DIR, stem + ".glb"))
    pos, uv = glb_io.triangles(j, binary)
    albedo = np.asarray(Image.open(os.path.join(DIR, f"{stem}_{stem}_albedo.png")).convert("RGB"), dtype=np.float32) / 255.0
    size = albedo.shape[0]
    out = np.zeros_like(albedo)
    n = tri_normals(pos)
    for side, (h0, h1), (y0, y1), mode in WINDOWS[stem]:
        axis, sign = SIDE[side]
        across = 0 if axis == 2 else 2
        face = n[:, axis] * sign > 0.5
        lo_a = pos[:, :, across].min(1)
        hi_a = pos[:, :, across].max(1)
        lo_y = pos[:, :, 1].min(1)
        hi_y = pos[:, :, 1].max(1)
        cand = face & (hi_a >= h0) & (lo_a <= h1) & (hi_y >= y0) & (lo_y <= y1)
        for t in np.nonzero(cand)[0]:
            P = pos[t]
            U = uv[t] * size
            x0, x1 = int(max(0, np.floor(U[:, 0].min()))), int(min(size - 1, np.ceil(U[:, 0].max())))
            v0, v1 = int(max(0, np.floor(U[:, 1].min()))), int(min(size - 1, np.ceil(U[:, 1].max())))
            if x1 < x0 or v1 < v0:
                continue
            gx, gy = np.meshgrid(np.arange(x0, x1 + 1) + 0.5, np.arange(v0, v1 + 1) + 0.5)
            e0 = U[1] - U[0]
            e1 = U[2] - U[0]
            den = e0[0] * e1[1] - e1[0] * e0[1]
            if abs(den) < 1e-9:
                continue
            px = gx - U[0, 0]
            py = gy - U[0, 1]
            l1 = (px * e1[1] - e1[0] * py) / den
            l2 = (e0[0] * py - px * e0[1]) / den
            l0 = 1 - l1 - l2
            inside = (l0 >= -0.02) & (l1 >= -0.02) & (l2 >= -0.02)
            a = l0 * P[0, across] + l1 * P[1, across] + l2 * P[2, across]
            y = l0 * P[0, 1] + l1 * P[1, 1] + l2 * P[2, 1]
            inside &= (a >= h0) & (a <= h1) & (y >= y0) & (y <= y1)
            if not inside.any():
                continue
            ys, xs = np.nonzero(inside)
            ys = ys + v0
            xs = xs + x0
            rgb = albedo[ys, xs]
            if mode == "glass":
                keep = is_glass(rgb)
                col = np.tile(WARM, (len(ys), 1))
            else:
                keep = np.ones(len(ys), bool)
                col = np.clip(rgb * 0.7 + WARM * 0.35, 0, 1)
            out[ys[keep], xs[keep]] = col[keep]
    img = Image.fromarray((out * 255).astype(np.uint8)).filter(ImageFilter.GaussianBlur(0.8))
    path = os.path.join(DIR, f"{stem}_windows.png")
    img.save(path)
    lit = (out.max(-1) > 0).mean()
    if debug:
        os.makedirs(debug, exist_ok=True)
        img.save(os.path.join(debug, f"{stem}_windows.png"))
    print(f"{stem}: 창문 텍셀 {lit * 100:.2f}%")
    return path


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--only", default="")
    ap.add_argument("--debug", default="")
    args = ap.parse_args()
    for s in ([args.only] if args.only else list(WINDOWS)):
        build(s, args.debug or None)


if __name__ == "__main__":
    main()
