"""glb 를 직접 읽고 쓰는 작은 도구(Blender 없이). 메시 삼각형(위치·UV)을 꺼내고, 안에 든 이미지를 바꿔 끼운다.
뼈대·동작·재질은 건드리지 않으므로 캐릭터 glb 를 다시 내보낼 때 생기는 위험이 없다.
"""
import json
import struct

import numpy as np

_COMP = {5120: np.int8, 5121: np.uint8, 5122: np.int16, 5123: np.uint16, 5125: np.uint32, 5126: np.float32}
_NCOMP = {"SCALAR": 1, "VEC2": 2, "VEC3": 3, "VEC4": 4, "MAT4": 16}


def read(path):
    d = open(path, "rb").read()
    magic, version, length = struct.unpack("<4sII", d[:12])
    assert magic == b"glTF" and version == 2
    jl, jt = struct.unpack("<II", d[12:20])
    j = json.loads(d[20:20 + jl])
    off = 20 + jl
    bl, bt = struct.unpack("<II", d[off:off + 8])
    binary = d[off + 8:off + 8 + bl]
    return j, binary


def write(path, j, binary):
    js = json.dumps(j, separators=(",", ":")).encode()
    js += b" " * ((4 - len(js) % 4) % 4)
    binary += b"\0" * ((4 - len(binary) % 4) % 4)
    total = 12 + 8 + len(js) + 8 + len(binary)
    with open(path, "wb") as f:
        f.write(struct.pack("<4sII", b"glTF", 2, total))
        f.write(struct.pack("<II", len(js), 0x4E4F534A))
        f.write(js)
        f.write(struct.pack("<II", len(binary), 0x004E4942))
        f.write(binary)


def accessor(j, binary, idx):
    a = j["accessors"][idx]
    bv = j["bufferViews"][a["bufferView"]]
    dt = _COMP[a["componentType"]]
    n = _NCOMP[a["type"]]
    start = bv.get("byteOffset", 0) + a.get("byteOffset", 0)
    stride = bv.get("byteStride", 0)
    item = np.dtype(dt).itemsize * n
    if stride and stride != item:
        raw = np.frombuffer(binary, dtype=np.uint8, count=stride * a["count"], offset=start).reshape(a["count"], stride)
        arr = raw[:, :item].copy().view(dt).reshape(a["count"], n)
    else:
        arr = np.frombuffer(binary, dtype=dt, count=a["count"] * n, offset=start).reshape(a["count"], n)
    return arr


def triangles(j, binary):
    """모든 메시의 모든 삼각형: (위치 [T,3,3], UV [T,3,2]). 위치는 메시 공간(노드 변환 전)."""
    pos_all, uv_all = [], []
    for prim in [p for m in j["meshes"] for p in m["primitives"]]:
        pos = accessor(j, binary, prim["attributes"]["POSITION"])
        uv = accessor(j, binary, prim["attributes"]["TEXCOORD_0"])
        idx = accessor(j, binary, prim["indices"]).reshape(-1, 3)
        pos_all.append(pos[idx])
        uv_all.append(uv[idx])
    return np.concatenate(pos_all), np.concatenate(uv_all)


def image_bytes(j, binary, name):
    for im in j["images"]:
        if im.get("name") == name:
            bv = j["bufferViews"][im["bufferView"]]
            o = bv.get("byteOffset", 0)
            return binary[o:o + bv["byteLength"]]
    raise KeyError(name)


def replace_image(j, binary, name, data):
    """이름이 name 인 이미지의 바이트를 data 로 바꾸고, 뒤따르는 bufferView 자리를 밀어 준다."""
    im = next(im for im in j["images"] if im.get("name") == name)
    target = im["bufferView"]
    bv = j["bufferViews"][target]
    old_off = bv.get("byteOffset", 0)
    old_len = bv["byteLength"]
    # 다른 bufferView 와 4바이트 정렬을 지키도록 길이를 맞춘다
    pad_old = (old_len + 3) // 4 * 4
    new_len = len(data)
    pad_new = (new_len + 3) // 4 * 4
    shift = pad_new - pad_old
    tail_start = old_off + pad_old
    binary = binary[:old_off] + data + b"\0" * (pad_new - new_len) + binary[tail_start:]
    bv["byteLength"] = new_len
    for other in j["bufferViews"]:
        if other is not bv and other.get("byteOffset", 0) >= tail_start:
            other["byteOffset"] = other.get("byteOffset", 0) + shift
    j["buffers"][0]["byteLength"] = len(binary)
    return j, binary
