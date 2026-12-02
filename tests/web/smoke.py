"""브라우저에서 웹 빌드를 실제로 띄워 보는 검사(헤드리스 크롬, WebGL 은 SwiftShader).

엔진(index.wasm)을 줄이거나 바꾼 뒤 빠진 기능이 있으면 편집기 테스트로는 알 수 없으므로,
내보낸 빌드를 그대로 띄워 농장에 들어가고 마을 묶음까지 받는지, 스크립트 오류가 없는지 본다.

  python3 tests/web/smoke.py build/web [--out /tmp/web] [--chrome /usr/bin/google-chrome]
필요: pip install playwright (CI 는 playwright install chromium)
"""
import argparse
import asyncio
import functools
import http.server
import os
import sys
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


class _Quiet(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


def serve(folder, port):
    handler = functools.partial(_Quiet, directory=folder)
    httpd = http.server.ThreadingHTTPServer(("127.0.0.1", port), handler)
    threading.Thread(target=httpd.serve_forever, daemon=True).start()
    return httpd


async def run(args):
    httpd = serve(os.path.abspath(args.folder), args.port)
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
        await page.goto(f"http://127.0.0.1:{args.port}/index.html?autostart")

        async def wait_for(text, timeout):
            end = time.time() + timeout
            while time.time() < end:
                if any(text in line for line in logs):
                    return True
                await page.wait_for_timeout(500)
            return False

        ok_farm = await wait_for("[World] farm", args.timeout)
        print(f"농장 들어옴: {ok_farm} ({time.time() - t0:.1f}초)")
        ok_town = await wait_for("[ContentPacks] town", 120) if ok_farm else False
        print(f"마을 묶음 받음: {ok_town} ({time.time() - t0:.1f}초)")
        if ok_farm:
            await page.wait_for_timeout(3000)
            await page.keyboard.down("d")
            await page.wait_for_timeout(1200)
            await page.keyboard.up("d")
            await page.wait_for_timeout(1500)
        await page.screenshot(path=os.path.join(args.out, "web_smoke.png"))
        await browser.close()
    httpd.shutdown()

    bad = [l for l in logs if any(b in l for b in BAD) and not any(x in l for x in BENIGN)]
    with open(os.path.join(args.out, "web_console.txt"), "w") as f:
        f.write("\n".join(logs))
    wasm = os.path.join(args.folder, "index.wasm")
    if os.path.exists(wasm):
        print(f"index.wasm {os.path.getsize(wasm) / 1e6:.1f}MB")
    print(f"콘솔 {len(logs)}줄, 오류 {len(bad)}줄")
    for line in bad[:20]:
        print("  ", line[:240])
    return ok_farm and ok_town and not bad


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("folder")
    ap.add_argument("--out", default="/tmp/web_smoke")
    ap.add_argument("--chrome", default="")
    ap.add_argument("--port", type=int, default=8765)
    ap.add_argument("--timeout", type=int, default=240)
    args = ap.parse_args()
    ok = asyncio.run(run(args))
    print("웹 검사 통과" if ok else "웹 검사 실패")
    sys.exit(0 if ok else 1)


if __name__ == "__main__":
    main()
