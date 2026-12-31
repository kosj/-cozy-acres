"""itch.io 움직이는 표지(630x500 GIF, 3MB 아래)를 만든다.

첫 장은 표지 그림(tools/itch_cover.py)을 2초 보여 주고, 게임 장면 네 개를 1.4초씩(10fps) 이어 붙인다.
장면마다 왼쪽 아래 종이 쪽지에 한 줄 영어 글. 장면마다 따로 색표(256색)를 만들어 이어 붙인다(gifsicle).
itch 목록에서는 첫 장(제목)이 보이고, 마우스를 올리면 움직인다.

  GODOT=/path/to/godot python3 tools/itch_cover_gif.py [out.gif]
필요한 것: xvfb-run, ffmpeg, gifsicle, Pillow
"""
import os
import shutil
import subprocess
import sys
import tempfile
from concurrent.futures import ThreadPoolExecutor

from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
W, H = 630, 500
FRAMES = 14
INK = (38, 53, 43)
KRAFT = (212, 181, 135)
KRAFT_LIGHT = (230, 208, 168)
# (이름, 쪽지 글, screenshot.tscn 인자)
CLIPS = [
    ("sunset", "Grow your farm", "--nomail --season=1 --day=12 --time=18:40 --demo --field=tomato,corn,eggplant,watermelon "
     "--at=5.5,5.5 --face=8,6 --cam=13.5,4.6,13:5,0.3,3:45"),
    ("yard", "Make it home", "--nomail --life --spouse=yunseul --season=1 --day=10 --time=17:20 --at=-2.6,-1.3 --face=-1.6,1 "
     "--npc=yunseul:-1.7,-1.5:-3,1 --pet=-3.5,-0.7:-2,2 --cam=0.6,3.4,4.6:-2.6,0.7,-3.4:42"),
    ("wedding", "Marry in the square", "--location=town --wedding=yunseul --projects --season=1 --day=10 --time=11:00 "
     "--cam=-4.5,3.6,8.8:0,1.2,3.8:40 --confetti=3 --confetti_wait=0.5"),
    ("stars", "Festivals all year", "--location=town --season=3 --day=25 --time=20:30 --projects --play=stars --after=9"),
]


def capture(godot, tmp, name, extra):
    out = os.path.join(tmp, name)
    os.makedirs(out, exist_ok=True)
    cmd = ["xvfb-run", "-a", godot, "--path", ROOT, "--rendering-driver", "opengl3", "--resolution", "945x750",
           "--fixed-fps", "10", "res://tests/screenshot.tscn", "--", "--fast", "--lang=en", "--quality=high", "--clean", "--quiet",
           "--nohud", *extra.split(), f"--frames={FRAMES}", "--every=1", f"--out={out}/f_%03d.png"]
    # 함께 찍어도 저장 폴더가 겹치지 않게 따로 준다
    env = dict(os.environ, XDG_DATA_HOME=os.path.join(tmp, name + "_user"))
    os.makedirs(env["XDG_DATA_HOME"])
    subprocess.run(cmd, check=True, env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    return out


def label(img, text):
    font = ImageFont.truetype(os.path.join(ROOT, "assets/fonts/Gaegu-Bold.ttf"), 30)
    grain = Image.open(os.path.join(ROOT, "assets/ui/paper_grain.png")).convert("L")
    img = img.convert("RGBA")
    tb = ImageDraw.Draw(Image.new("RGBA", (10, 10))).textbbox((0, 0), text, font=font)
    tw, th = tb[2] - tb[0], tb[3] - tb[1]
    pw, ph = tw + 36, th + 26
    card = Image.new("RGBA", (pw, ph), KRAFT + (255,))
    tint = Image.new("RGBA", (pw, ph), KRAFT_LIGHT + (255,))
    card = Image.composite(tint, card, grain.resize((pw, ph)).point(lambda v: int(v * 0.22)))
    d = ImageDraw.Draw(card)
    d.rectangle([1, 1, pw - 2, ph - 2], outline=INK, width=3)
    d.text((18 - tb[0], (ph - th) // 2 - tb[1] - 2), text, font=font, fill=INK)
    rot = card.rotate(1.0, resample=Image.BICUBIC, expand=True)
    sh = Image.new("RGBA", rot.size, (0, 0, 0, 0))
    sh.putalpha(rot.getchannel("A").point(lambda v: int(v * 0.4)))
    sh = sh.filter(ImageFilter.GaussianBlur(5))
    x, y = 18, H - rot.height - 18
    img.alpha_composite(sh, (x + 4, y + 6))
    img.alpha_composite(rot, (x, y))
    return img.convert("RGB")


def encode(frames_dir, out_gif):
    vf = ("split[a][b];[a]palettegen=stats_mode=diff:max_colors=256[p];"
          "[b][p]paletteuse=dither=bayer:bayer_scale=5:diff_mode=rectangle")
    subprocess.run(["ffmpeg", "-v", "error", "-y", "-framerate", "10", "-i", os.path.join(frames_dir, "%03d.png"),
                    "-vf", vf, out_gif], check=True)


def main(out):
    godot = os.environ.get("GODOT")
    if not godot:
        sys.exit("GODOT 환경 변수에 godot 실행 파일 경로를 넣어 주세요")
    tmp = tempfile.mkdtemp(prefix="cover_gif_")
    try:
        cover = os.path.join(tmp, "cover.png")
        subprocess.run([sys.executable, os.path.join(ROOT, "tools/itch_cover.py"), cover], check=True, stdout=subprocess.DEVNULL)
        title = Image.open(cover).convert("RGB").resize((W, H), Image.LANCZOS)
        title.save(os.path.join(tmp, "title.png"))
        subprocess.run(["ffmpeg", "-v", "error", "-y", "-i", os.path.join(tmp, "title.png"), "-vf",
                        "split[a][b];[a]palettegen[p];[b][p]paletteuse=dither=bayer:bayer_scale=5",
                        os.path.join(tmp, "s0.gif")], check=True)
        parts = [os.path.join(tmp, "s0.gif")]
        with ThreadPoolExecutor(2) as pool:
            shots = list(pool.map(lambda c: capture(godot, tmp, c[0], c[2]), CLIPS))
        for i, ((name, text, _extra), src) in enumerate(zip(CLIPS, shots), 1):
            seq = os.path.join(tmp, f"seq_{name}")
            os.makedirs(seq)
            for f in range(FRAMES):
                im = Image.open(os.path.join(src, f"f_{f:03d}.png")).convert("RGB").resize((W, H), Image.LANCZOS)
                label(im, text).save(os.path.join(seq, f"{f:03d}.png"))
            part = os.path.join(tmp, f"s{i}.gif")
            encode(seq, part)
            parts.append(part)
        subprocess.run(["gifsicle", "--merge", "--loopcount=forever", "-O3", "--delay=200", parts[0], "--delay=10",
                        *parts[1:], "-o", out], check=True, stderr=subprocess.DEVNULL)
        print("saved", out, os.path.getsize(out), "bytes")
    finally:
        shutil.rmtree(tmp, ignore_errors=True)


if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else os.path.join(ROOT, "docs/itch/cover.gif"))
