#!/usr/bin/env python3
"""화면에 보이는 한국어 글을 모아 locale/messages.pot 를 만들고, 영어 번역이 빠진 글을 알려 준다.

    python3 tools/i18n/extract.py            # POT 쓰기 + 빠진 번역 목록(있으면 종료 코드 1)
    python3 tools/i18n/extract.py --check    # POT 는 쓰지 않고 검사만

모으는 곳 (tests/i18n_test.gd 와 같은 규칙):
  src/**/*.gd      한글이 든 문자열. 주석, push_warning/push_error/print/printerr/print_rich/assert 줄,
                   @export_group 줄, 끝에 "# notr" 를 붙인 줄은 뺀다(개발자용 기록).
  scenes/**/*.tscn text / prompt / tooltip_text / placeholder_text 값
  data/**/*.tres   display_name / role / description 값
대사(data/dialogue.csv)는 PO 가 아니라 text_en 열로 옮긴다(tests/i18n_test.gd 가 검사).
"""
from __future__ import annotations

import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parents[2]
HANGUL = re.compile(r"[\uac00-\ud7a3]")
SKIP_LINE = re.compile(r"\b(push_warning|push_error|printerr|print_rich|print|assert)\s*\(|@export_(group|subgroup|category)|#\s*notr\b")
SCENE_KEYS = re.compile(r'^(text|prompt|tooltip_text|placeholder_text) = "((?:[^"\\]|\\.)*)"\s*$')
DATA_KEYS = re.compile(r'^(display_name|role|description) = "((?:[^"\\]|\\.)*)"\s*$')
ESCAPES = {"n": "\n", "t": "\t", '"': '"', "'": "'", "\\": "\\"}


def unescape(s: str) -> str:
    out, i = [], 0
    while i < len(s):
        c = s[i]
        if c == "\\" and i + 1 < len(s):
            n = s[i + 1]
            if n == "u" and i + 5 < len(s):
                out.append(chr(int(s[i + 2:i + 6], 16)))
                i += 6
                continue
            out.append(ESCAPES.get(n, n))
            i += 2
            continue
        out.append(c)
        i += 1
    return "".join(out)


def gd_strings(line: str) -> list[str]:
    """한 줄에서 주석 앞까지의 "..." 문자열(StringName &"" / NodePath ^"" 제외)."""
    found, i, n = [], 0, len(line)
    while i < n:
        c = line[i]
        if c == "#":
            break
        if c in "\"'":
            quote, start, j = c, i + 1, i + 1
            while j < n and line[j] != quote:
                j += 2 if line[j] == "\\" else 1
            prefix = line[i - 1] if i > 0 else ""
            if prefix not in "&^":
                found.append(unescape(line[start:j]))
            i = j + 1
            continue
        i += 1
    return found


def collect() -> dict[str, list[str]]:
    """msgid -> 나온 곳 목록("파일:줄")."""
    found: dict[str, list[str]] = {}

    def add(msgid: str, where: str) -> None:
        if HANGUL.search(msgid):
            found.setdefault(msgid, []).append(where)

    for path in sorted((ROOT / "src").rglob("*.gd")):
        rel = path.relative_to(ROOT).as_posix()
        for no, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
            stripped = line.lstrip()
            if stripped.startswith("#") or SKIP_LINE.search(line):
                continue
            for s in gd_strings(line):
                add(s, f"{rel}:{no}")
    for folder, pattern in (("scenes", SCENE_KEYS), ("data", DATA_KEYS)):
        for path in sorted((ROOT / folder).rglob("*.tscn" if folder == "scenes" else "*.tres")):
            rel = path.relative_to(ROOT).as_posix()
            for no, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
                m = pattern.match(line)
                if m:
                    add(unescape(m.group(2)), f"{rel}:{no}")
    return found


def po_quote(s: str) -> str:
    return '"' + s.replace("\\", "\\\\").replace('"', '\\"').replace("\n", "\\n").replace("\t", "\\t") + '"'


def read_po(path: pathlib.Path) -> dict[str, str]:
    """msgid -> msgstr (여러 줄 이어 쓰기 지원)."""
    entries: dict[str, str] = {}
    msgid = msgstr = None
    target = None

    def flush() -> None:
        if msgid is not None and msgstr is not None and msgid != "":
            entries[msgid] = msgstr

    for raw in path.read_text(encoding="utf-8").splitlines():
        line = raw.strip()
        if line.startswith("msgid "):
            flush()
            msgid, msgstr, target = unescape(line[7:-1]), None, "id"
        elif line.startswith("msgstr "):
            msgstr, target = unescape(line[8:-1]), "str"
        elif line.startswith('"') and target:
            if target == "id":
                msgid += unescape(line[1:-1])
            else:
                msgstr += unescape(line[1:-1])
        elif not line or line.startswith("#"):
            target = None if not line else target
    flush()
    return entries


def main() -> int:
    check_only = "--check" in sys.argv
    found = collect()
    if not check_only:
        lines = ['# Cozy Acres — 화면 글 원문(한국어). tools/i18n/extract.py 가 만든다.', 'msgid ""', 'msgstr ""',
                 '"Content-Type: text/plain; charset=UTF-8\\n"', ""]
        for msgid, where in found.items():
            lines.extend([f"#: {' '.join(where[:4])}", f"msgid {po_quote(msgid)}", 'msgstr ""', ""])
        (ROOT / "locale" / "messages.pot").write_text("\n".join(lines), encoding="utf-8")
    translations: dict[str, str] = {}
    for po in sorted((ROOT / "locale" / "en").glob("*.po")):
        translations.update({k: v for k, v in read_po(po).items() if v})
    missing = [(where[0], msgid) for msgid, where in found.items() if not translations.get(msgid)]
    print(f"글 {len(found)}개, 영어 번역 빠짐 {len(missing)}개")
    for where, msgid in missing:
        print(f"  {where}: {msgid!r}")
    unused = sorted(set(translations) - set(found))
    if unused:
        print(f"쓰이지 않는 번역 {len(unused)}개(지워도 됨): " + ", ".join(repr(u) for u in unused[:20]))
    return 1 if missing else 0


if __name__ == "__main__":
    sys.exit(main())
