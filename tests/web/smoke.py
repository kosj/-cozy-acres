"""브라우저에서 웹 빌드를 실제로 띄워 보는 검사(헤드리스 크롬, WebGL 은 SwiftShader).

엔진(index.wasm)을 줄이거나 바꾼 뒤 빠진 기능이 있으면 편집기 테스트로는 알 수 없으므로,
내보낸 빌드를 그대로 띄워 농장에 들어가고 마을 묶음까지 받는지, 스크립트 오류가 없는지 본다.

  python3 tests/web/smoke.py build/web [--out /tmp/web] [--chrome /usr/bin/google-chrome] [--itch]

--itch: itch.io 처럼 띄운다. 게임은 다른 주소(127.0.0.1)의 하위 폴더(/html/<번호>/)에서, 바깥 페이지(localhost)의
iframe 안에 뜬다. 상대 주소로 받는 마을 묶음, 제3자 iframe 안의 브라우저 저장소(IndexedDB)가 그대로 되는지 본다.
필요: pip install playwright (CI 는 playwright install chromium)
"""
import argparse
import asyncio
import functools
import http.server
import os
import shutil
import sys
import tempfile
import threading
import time

from playwright.async_api import async_playwright

# 브라우저 쪽 경고 가운데 게임 문제가 아닌 것
BENIGN = (
    "AudioContext was not allowed to start",
    "The AudioContext was not allowed",
    "GPU stall due to ReadPixels",
    "WebGL: INVALID_ENUM",
    "Automatic fallback to software WebGL",
    "favicon.ico",
)
BAD = ("SCRIPT ERROR", "ERROR:", "USER ERROR", "Parse Error", "Cannot get class", "Invalid call", "[pageerror]")


# Godot 웹의 user:// 는 IndexedDB "/userfs" 의 FILE_DATA 에 경로별로 들어간다(/userfs/<custom_user_dir_name>/…).
USER_DIR = "/userfs/CozyAcres/"
IDB_KEYS = """() => new Promise((resolve) => {
  const req = indexedDB.open('/userfs');
  req.onerror = () => resolve([]);
  req.onsuccess = () => {
    try {
      const r = req.result.transaction('FILE_DATA', 'readonly').objectStore('FILE_DATA').getAllKeys();
      r.onsuccess = () => resolve(r.result.map(String));
      r.onerror = () => resolve([]);
    } catch (e) { resolve([]); }
  };
})"""


class _Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


def serve(folder, port, host="127.0.0.1"):
    handler = functools.partial(_Quiet, directory=folder)
    httpd = http.server.ThreadingHTTPServer((host, port), handler)
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    return httpd


# itch.io 의 게임 틀과 비슷하게: 고정 크기 iframe, 전체 화면·자동 재생 허용.
ITCH_HOST = """<!doctype html><meta charset="utf-8"><title>itch-like host</title>
<body style="margin:0;background:#222">
<iframe id="game_drop" src="{src}" width="1280" height="720" frameborder="0"
  allow="autoplay; fullscreen *; geolocation; microphone; camera; midi; monetization; xr-spatial-tracking; gamepad; gyroscope; accelerometer; xr; cross-origin-isolated; web-share"
  allowfullscreen scrolling="no"></iframe></body>"""
ITCH_PATH = "html/16384001"


async def run(args):
    root = os.path.abspath(args.folder)
    servers = []
    tmp = None
    if args.itch:
        # 게임 주소: http://127.0.0.1:<port>/html/16384001/index.html, 바깥 페이지: http://localhost:<port+1>/
        tmp = tempfile.mkdtemp(prefix="itch_like_")
        os.makedirs(os.path.join(tmp, "game", "html"))
        os.symlink(root, os.path.join(tmp, "game", ITCH_PATH))
        os.makedirs(os.path.join(tmp, "host"))
        src = f"http://127.0.0.1:{args.port}/{ITCH_PATH}/index.html?autostart&walk_town"
        with open(os.path.join(tmp, "host", "index.html"), "w") as f:
            f.write(ITCH_HOST.format(src=src))
        servers.append(serve(os.path.join(tmp, "game"), args.port))
        servers.append(serve(os.path.join(tmp, "host"), args.port + 1, "localhost"))
        url = f"http://localhost:{args.port + 1}/index.html"
    else:
        servers.append(serve(root, args.port))
        url = f"http://127.0.0.1:{args.port}/index.html?autostart&walk_town"
    os.makedirs(args.out, exist_ok=True)
    logs = []
    launch = dict(args=["--no-sandbox", "--use-angle=swiftshader", "--enable-unsafe-swiftshader", "--ignore-gpu-blocklist"])
    if args.chrome:
        launch["executable_path"] = args.chrome
    async with async_playwright() as p:
        browser = await p.chromium.launch(**launch)
        page = await browser.new_page(viewport={"width": 1280, "height": 720})
        page.on("console", lambda m: logs.append(f"[{m.type}] {m.text}"))
        page.on("pageerror", lambda e: logs.append(f"[pageerror] {e}"))
        t0 = time.time()
        await page.goto(url)
        game = page.main_frame
        if args.itch:
            for _ in range(40):
                frames = [fr for fr in page.frames if ITCH_PATH in fr.url]
                if frames:
                    game = frames[0]
                    break
                await page.wait_for_timeout(250)
            print(f"iframe 안에서 띄움: {game.url}")

        async def wait_for(text, timeout):
            end = time.time() + timeout
            while time.time() < end:
                if any(text in line for line in logs):
                    return True
                await page.wait_for_timeout(500)
            return False

        ok_farm = await wait_for("[World] farm", args.timeout)
        print(f"농장 들어옴: {ok_farm} ({time.time() - t0:.1f}초)")
        # 고도 기본 로딩(로고·막대) 대신 우리 로딩 카드(web/shell.html)를 쓰고, 게임이 뜨면 걷혀야 한다.
        ok_shell = False
        if ok_farm:
            for _ in range(20):
                state = await game.evaluate("() => ({card: !!document.getElementById('cozy-loading'), godot: !!document.getElementById('status-splash')})")
                if not state["card"] and not state["godot"]:
                    ok_shell = True
                    break
                await page.wait_for_timeout(500)
            print(f"로딩 카드 걷힘(고도 기본 화면 없음): {ok_shell}")
        ok_town = await wait_for("[ContentPacks] town 준비됨", 120) if ok_farm else False
        print(f"마을 묶음 받음: {ok_town} ({time.time() - t0:.1f}초)")
        # 묶음을 받으면 게임이 스스로 농장 길목으로 걸어 들어간다(?walk_town). 마을 씬까지 실제로 떠야 한다.
        ok_enter = await wait_for("[World] town", 60) if ok_town else False
        print(f"마을 들어감: {ok_enter} ({time.time() - t0:.1f}초)")
        if ok_enter:
            await page.wait_for_timeout(3000)
            await page.keyboard.down("d")
            await page.wait_for_timeout(1200)
            await page.keyboard.up("d")
            await page.wait_for_timeout(1500)
        # 배경음: 웹은 브라우저 <audio>(window.cozyMusic)가 빌드 옆 music/*.mp3 를 받아 튼다. 키를 눌렀으니(사용자 동작) 나와야 한다.
        ok_music = True
        if ok_enter:
            import json as _json
            st = {}
            for _ in range(20):
                st = _json.loads(await game.evaluate("() => window.cozyMusic ? window.cozyMusic.state() : '{}'"))
                if st.get("url", "").startswith("music/mus_") and not st.get("paused", True) and st.get("t", 0) > 0:
                    break
                await page.wait_for_timeout(500)
            ok_music = st.get("url", "").startswith("music/mus_") and not st.get("paused", True) and st.get("t", 0) > 0
            print(f"배경음(브라우저 audio): {ok_music} {st}")
        # 탭을 가리는 순간 하던 자리가 localStorage 에 남아야 한다. 가려진 탭은 화면을 그리지 않아 파일(IndexedDB)로는
        # 옮겨지지 않은 채 닫힐 수 있고, 엔진은 웹에서 앱이 뒤로 갔다는 알림을 주지 않는다(src/core/world.gd, save_game.gd).
        ok_hidden = True
        if ok_enter:
            import json as _json
            text = await game.evaluate("""() => {
              Object.defineProperty(document, 'visibilityState', { get: () => 'hidden', configurable: true });
              document.dispatchEvent(new Event('visibilitychange'));
              return localStorage.getItem('cozyacres.today') || '{}';
            }""")
            here = _json.loads(text).get("session", {})
            ok_hidden = here.get("location") == "town"
            print(f"탭을 가리면 하던 자리가 남음: {ok_hidden} {here}")
        # 기기에 남기는 파일은 게임 이름 폴더(/userfs/CozyAcres/, 프로젝트 설정 custom_user_dir_name) 안에 있어야 한다.
        # itch.io 는 모든 HTML 게임이 같은 주소라 맨 위(/userfs/settings.cfg 등)에 두면 다른 Godot 게임과 겹친다.
        ok_storage = True
        if ok_town:
            keys = []
            for _ in range(20):
                keys = await game.evaluate(IDB_KEYS)
                if any(k.startswith(USER_DIR) for k in keys):
                    break
                await page.wait_for_timeout(500)
            ours = [k for k in keys if k.startswith(USER_DIR)]
            stray = [k for k in keys if k.startswith("/userfs/") and not k.startswith(USER_DIR) and "." in k.rsplit("/", 1)[-1]]
            ok_storage = bool(ours) and not stray
            print(f"브라우저 저장소: 게임 폴더 {len(ours)}개, 맨 위 파일 {stray[:5]}")
        await page.screenshot(path=os.path.join(args.out, "web_smoke_itch.png" if args.itch else "web_smoke.png"))
        await browser.close()
    for httpd in servers:
        httpd.shutdown()
    if tmp:
        shutil.rmtree(tmp, ignore_errors=True)

    bad = [l for l in logs if any(b in l for b in BAD) and not any(x in l for x in BENIGN)]
    with open(os.path.join(args.out, "web_console_itch.txt" if args.itch else "web_console.txt"), "w") as f:
        f.write("\n".join(logs))
    wasm = os.path.join(args.folder, "index.wasm")
    if os.path.exists(wasm):
        print(f"index.wasm {os.path.getsize(wasm) / 1e6:.1f}MB")
    print(f"콘솔 {len(logs)}줄, 오류 {len(bad)}줄")
    for line in bad[:20]:
        print("  ", line[:240])
    return ok_farm and ok_shell and ok_town and ok_enter and ok_storage and ok_music and ok_hidden and not bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--out", default="/tmp/web_smoke")
    ap.add_argument("--chrome", default="")
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--timeout", type=int, default=240)
    ap.add_argument("--itch", action="store_true", help="itch.io 처럼 다른 주소의 iframe 하위 폴더에서 띄운다")
    args = ap.parse_args()
    ok = asyncio.run(run(args))
    print("웹 검사 통과" if ok else "웹 검사 실패")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
