"""에셋 예산과 이름 규칙. docs/art-bible.md 의 예산 표와 같은 값을 유지한다.

이름 규칙: <종류>_<이름>[_<변형>]  예) crop_turnip_s2, prop_fence_wood_a, char_player
"""

import re

NAME_RE = re.compile(r"^(char|npc|pet|bld|prop|crop|tool|tree|rock|tile|fx)_[a-z0-9]+(_[a-z0-9]+)*$")

# 종류: (최대 삼각형 수, 최대 텍스처 한 변 px, 권장 높이 범위 m)
BUDGETS = {
    "char": (12000, 1024, (1.4, 1.9)),
    "npc": (8000, 1024, (1.2, 1.9)),
    "pet": (3000, 1024, (0.2, 1.0)),
    "bld": (8000, 1024, (2.0, 9.0)),
    "prop": (1500, 1024, (0.05, 3.0)),
    "crop": (1500, 1024, (0.05, 1.5)),
    "tool": (1500, 1024, (0.1, 1.5)),
    "tree": (3000, 1024, (1.5, 8.0)),
    "rock": (800, 1024, (0.05, 2.0)),
    "tile": (100, 2048, (0.0, 1.0)),
    "fx": (500, 512, (0.0, 5.0)),
}


def kind_of(name: str) -> str:
    return name.split("_", 1)[0]
