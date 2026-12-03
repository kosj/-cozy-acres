"""itch.io 표지 그림(630×500 비율, 2배 크기 1260×1000)을 만든다.

첫 화면 배경(assets/ui/title_bg.jpg, 게임 안 렌더)에서 오두막 쪽을 잘라 쓰고,
게임 화면과 같은 종이 카드(크라프트지 + 먹색 테두리)에 제목을 Gaegu Bold 로 얹는다. 순무 그림은 게임 아이콘(assets/ui/icons/turnip.png).

  python3 tools/itch_cover.py            # → docs/itch/cover.png
"""
import os
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = 1260, 1000
INK = (38, 53, 43)
KRAFT = (212, 181, 135)
KRAFT_LIGHT = (230, 208, 168)


def cover(out):
    bg = Image.open(os.path.join(ROOT, "assets/ui/title_bg.jpg")).convert("RGB")
    # 하늘을 조금 덜어 내고 오두막이 가운데쯤 오게 630:500 비율로 자른다
    ch = 940
    cw = round(ch * W / H)
    x0, y0 = 500, 110
    bg = bg.crop((x0, y0, x0 + cw, y0 + ch)).resize((W, H), Image.LANCZOS)
    img = bg.convert("RGBA")

    # 아래쪽을 살짝 어둡게 해 카드가 떠 보이게
    shade = Image.new("RGBA", (W, H), (0, 0, 0, 0))
    sd = ImageDraw.Draw(shade)
    for y in range(H // 2, H):
        a = int(70 * (y - H // 2) / (H // 2))
        sd.line([(0, y), (W, y)], fill=(20, 24, 18, a))
    img = Image.alpha_composite(img, shade)

    # 종이 카드(제목 너비에 맞춘다)
    font = ImageFont.truetype(os.path.join(ROOT, "assets/fonts/Gaegu-Bold.ttf"), 136)
    title = "Cozy Acres"
    probe = ImageDraw.Draw(Image.new("RGBA", (10, 10)))
    tb = probe.textbbox((0, 0), title, font=font)
    tw, th = tb[2] - tb[0], tb[3] - tb[1]
    ts, gap, pad = 136, 22, 64
    card_w, card_h = ts + gap + tw + pad * 2, 230
    cx, cy = (W - card_w) // 2, H - card_h - 64
    card = Image.new("RGBA", (card_w, card_h), KRAFT + (255,))
    grain_path = os.path.join(ROOT, "assets/ui/paper_grain.png")
    if os.path.exists(grain_path):
        grain = Image.open(grain_path).convert("L").resize((card_w, card_h))
        tint = Image.new("RGBA", (card_w, card_h), KRAFT_LIGHT + (255,))
        card = Image.composite(tint, card, grain.point(lambda v: int(v * 0.22)))
    d = ImageDraw.Draw(card)
    d.rectangle([2, 2, card_w - 3, card_h - 3], outline=INK, width=6)

    turnip = Image.open(os.path.join(ROOT, "assets/ui/icons/turnip.png")).convert("RGBA")
    turnip = turnip.resize((ts, ts), Image.LANCZOS)
    tx = pad
    card.alpha_composite(turnip, (tx, (card_h - ts) // 2 - 4))
    d.text((tx + ts + gap - tb[0], (card_h - th) // 2 - tb[1] - 6), title, font=font, fill=INK)

    # 그림자 → 살짝 기울여 얹기
    rot = card.rotate(-1.2, resample=Image.BICUBIC, expand=True)
    shadow = Image.new("RGBA", rot.size, (0, 0, 0, 0))
    shadow.putalpha(rot.getchannel("A").point(lambda v: int(v * 0.45)))
    shadow = shadow.filter(ImageFilter.GaussianBlur(12))
    ox, oy = cx - (rot.width - card_w) // 2, cy - (rot.height - card_h) // 2
    img.alpha_composite(shadow, (ox + 8, oy + 14))
    img.alpha_composite(rot, (ox, oy))
    img.convert("RGB").save(out, optimize=True)
    print("saved", out, img.size)


if __name__ == "__main__":
    cover(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "docs/itch/cover.png"))
