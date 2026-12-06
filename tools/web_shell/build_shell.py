"""웹 첫 화면(web/shell.html)을 만든다. 손글씨 글꼴(Gaegu Bold)에서 카드에 쓰는 글자만 골라 woff 로 넣는다.
  python3 tools/web_shell/build_shell.py
템플릿: tools/web_shell/shell.template.html. 내보내기 설정(export_presets.cfg)의 html/custom_html_shell 이 web/shell.html 을 쓴다.
"""
import base64
import io
import os

from fontTools import subset
from fontTools.ttLib import TTFont

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), "..", ".."))
TEXT = "Cozy Acres 불러오는 중 밭을 고르는 중 게임을 열지 못했어요 Loading Preparing the farm The game couldn't start 0123456789%"

font = TTFont(os.path.join(ROOT, "assets/fonts/Gaegu-Bold.ttf"))
opts = subset.Options()
opts.flavor = "woff"
opts.layout_features = ["*"]
sub = subset.Subsetter(opts)
sub.populate(text=TEXT)
sub.subset(font)
buf = io.BytesIO()
font.flavor = "woff"
font.save(buf)
b64 = base64.b64encode(buf.getvalue()).decode()

tpl = open(os.path.join(ROOT, "tools/web_shell/shell.template.html"), encoding="utf-8").read()
out = tpl.replace("__HAND_FONT__", b64)
os.makedirs(os.path.join(ROOT, "web"), exist_ok=True)
with open(os.path.join(ROOT, "web/shell.html"), "w", encoding="utf-8") as f:
    f.write(out)
print(f"web/shell.html {len(out) / 1024:.1f}KB (글꼴 {len(buf.getvalue()) / 1024:.1f}KB)")
