"""모델에서 풀린 텍스처를 VRAM 압축으로 가져오게 .png.import 를 고치고, 웹 다운로드 크기에 맞춰 해상도 상한을 건다.

Godot은 glb 안의 텍스처를 처음 가져올 때 무손실(compress/mode=0)로 두고,
3D에서 쓰이는 걸 알아채면 그제야 압축 설정을 바꾼다(detect_3d). 헤드리스 가져오기에서는 그 단계가 늦어서
압축 안 된 텍스처가 빌드에 들어가므로 직접 바꿔 둔다. 노멀맵(_normal.png)은 노멀맵 압축도 켠다.

VRAM 압축(mode=2)은 웹 빌드에 데스크톱(S3TC)과 모바일(ETC2) 두 벌이 들어가므로, Basis Universal(mode=4)로 한 벌만 담는다.
게임이 불러올 때 그 기기 GPU 형식으로 바꾼다. UASTC라 품질은 ETC2보다 낫고, RDO 손실 2로 크기를 줄인다(두 벌보다 약 35% 작다).
또 가져올 때 해상도 상한을 건다(process/size_limit, 원본 PNG는 그대로). 카메라가 14m 위에서 내려다보므로
노멀맵은 색 텍스처의 절반이면 충분하다.
  건물·캐릭터·나무: 색 1024, 노멀 512
  작물·소품·도구·잔해: 색 512, 노멀 256
assets/textures/ 의 꾸미기 텍스처(들꽃 아틀라스, 잎)도 같은 압축을 쓰고 밉맵을 만든다(멀리서 반짝이지 않게).

  python3 tools/fix_texture_imports.py && godot --headless --path . --import
"""

import glob
import re

BIG = ("/buildings/", "/characters/", "/trees/")


def size_limit(path: str) -> int:
    big = any(b in path for b in BIG)
    if path.endswith("_normal.png.import"):
        return 512 if big else 256
    return 1024 if big else 512


changed = 0
paths = glob.glob("assets/models/**/*.png.import", recursive=True) + glob.glob("assets/textures/**/*.png.import", recursive=True)
for path in paths:
    s = open(path, encoding="utf-8").read()
    t = re.sub(r"compress/mode=\d", "compress/mode=4", s)
    t = re.sub(r"compress/rdo_quality_loss=[\d.]+", "compress/rdo_quality_loss=2.0", t)
    t = re.sub(r"detect_3d/compress_to=\d", "detect_3d/compress_to=0", t)
    if path.endswith("_normal.png.import"):
        t = re.sub(r"compress/normal_map=\d", "compress/normal_map=1", t)
    t = re.sub(r"process/size_limit=\d+", f"process/size_limit={size_limit(path)}", t)
    if "/textures/" in path:
        t = re.sub(r"mipmaps/generate=\w+", "mipmaps/generate=true", t)
    if t != s:
        open(path, "w", encoding="utf-8").write(t)
        changed += 1
        print("fixed", path)
print(f"{changed} files changed")
