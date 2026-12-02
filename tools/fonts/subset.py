"""글꼴을 게임에 필요한 글자만 남겨 줄인다(웹 다운로드 크기).

남기는 글자: KS X 1001 한글 2,350자 + 한글 자모 + 기본 라틴·라틴-1 + 문장 부호·기호 몇 개.
현대 한국어 문장은 거의 다 이 안에 든다. 게임 글이 이 밖의 글자를 쓰면
tests/content_test.gd 의 글꼴 검사가 잡아낸다.

    python3 tools/fonts/subset.py <원본 폴더>
원본: https://github.com/google/fonts (ofl/gaegu/Gaegu-Bold.ttf, ofl/gowundodum/GowunDodum-Regular.ttf)
"""
import sys
from pathlib import Path

from fontTools import subset
from fontTools.pens.transformPen import TransformPen
from fontTools.pens.ttGlyphPen import TTGlyphPen

SRC = Path(sys.argv[1])
OUT = Path(__file__).resolve().parents[2] / "assets" / "fonts"
FONTS = {
    "gaegu/Gaegu-Bold.ttf": "Gaegu-Bold.ttf",
    "gowundodum/GowunDodum-Regular.ttf": "GowunDodum-Regular.ttf",
}
# Gaegu 한글은 1000 단위 칸에서 높이 460쯤으로 작고 칸(820)이 넓어, 영문 옆에서 작고 듬성해 보인다.
# 한글 글자만 GLYPH_SCALE 배로 키우고 칸은 ADVANCE_SCALE 배만 넓혀 영문과 크기·간격을 맞춘다.
HANGUL_FIX = {"Gaegu-Bold.ttf": (1.22, 1.17)}


def charset() -> str:
    chars = set()
    for cp in range(0xAC00, 0xD7A4):  # 한글 음절 중 KS X 1001에 있는 것
        ch = chr(cp)
        # 파이썬 euc-kr 코덱은 2,350자 밖의 음절을 8바이트 조합 순서로 바꾼다. 2바이트인 것만 고른다.
        if len(ch.encode("euc-kr")) == 2:
            chars.add(ch)
    chars.update(chr(cp) for cp in range(0x3131, 0x318F))  # 호환 자모 ㄱ ㅏ
    chars.update(chr(cp) for cp in range(0x20, 0x7F))  # 기본 라틴
    chars.update(chr(cp) for cp in range(0xA0, 0x100))  # 라틴-1 (é, ×, ·)
    chars.update("‘’“”…–—•※→←↑↓▲▼▶◀▴▾♥♡★☆○●◎△□■✓✔")
    return "".join(sorted(chars))


def enlarge_hangul(font, glyph_scale: float, advance_scale: float) -> None:
    """한글 음절·자모 글리프를 글자 칸 가운데(가로)와 한글 몸통 가운데(세로)를 기준으로 키운다."""
    cmap = font.getBestCmap()
    glyf = font["glyf"]
    hmtx = font["hmtx"]
    glyph_set = font.getGlyphSet()
    names = {cmap[cp] for cp in cmap if 0xAC00 <= cp <= 0xD7A3 or 0x3131 <= cp <= 0x318E}
    cy = 300  # 한글 몸통(대략 70~530)의 가운데
    for name in names:
        adv, _ = hmtx[name]
        new_adv = round(adv * advance_scale)
        cx = adv / 2
        dx = new_adv / 2 - cx * glyph_scale  # 키운 뒤 새 칸 가운데로
        dy = cy - cy * glyph_scale
        pen = TTGlyphPen(glyph_set)
        glyph_set[name].draw(TransformPen(pen, (glyph_scale, 0, 0, glyph_scale, dx, dy)))
        g = pen.glyph()
        g.recalcBounds(glyf)
        glyf[name] = g
        hmtx[name] = (new_adv, g.xMin if g.numberOfContours else 0)


def main() -> None:
    text = charset()
    for src, dst in FONTS.items():
        opts = subset.Options()
        opts.layout_features = ["kern", "liga", "calt"]
        opts.name_IDs = ["*"]
        opts.notdef_outline = True
        opts.hinting = False  # 화면 배율이 제각각이라 힌팅을 쓰지 않는다(Godot도 light 힌팅)
        opts.drop_tables += ["DSIG"]
        font = subset.load_font(str(SRC / src), opts)
        sub = subset.Subsetter(opts)
        sub.populate(text=text)
        sub.subset(font)
        if dst in HANGUL_FIX:
            enlarge_hangul(font, *HANGUL_FIX[dst])
        subset.save_font(font, str(OUT / dst), opts)
        cmap = font.getBestCmap()
        print(dst, (OUT / dst).stat().st_size // 1024, "KB,", len(cmap), "glyphs mapped")


if __name__ == "__main__":
    main()
