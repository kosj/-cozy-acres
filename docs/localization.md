# 언어 (한국어 · 영어)

게임은 한국어와 영어를 지원한다. 원문은 한국어이고, 코드에는 한국어 글을 그대로 쓴 채 `tr("…")`로 감싼다.
영어는 Godot의 PO 번역 파일(`locale/en/*.po`)에 있다.

| 파일 | 내용 |
| --- | --- |
| `locale/en/game.po` | 게임 글: 안내, 알림, 표지판, 날짜·요일·날씨, 아이템·작물·주민 이름 |
| `locale/en/ui.po` | 화면 UI 글(`src/ui`, `scenes/hud.tscn`, `scenes/boot.tscn`) |
| `data/dialogue.csv` | 주민 대사. `text`(한국어) 옆 `text_en` 열이 영어 |
| `locale/messages.pot` | 모든 원문 목록(`tools/i18n/extract.py`가 만든다, 번역 도구용) |

## 언어 고르기

`Locale` 자동 로드(`src/core/locale.gd`)가 정한다.
- 저장된 설정(`user://settings.cfg`)이 있으면 그 언어.
- 없으면 영어로 시작한다(기기·브라우저 언어와 상관없이, 2026-12-10). 한국어는 첫 화면이나 설정에서 고른다.
- 웹: 고른 언어를 localStorage `cozyAcresLang` 에도 남겨, 엔진이 뜨기 전 불러오기 카드(web/shell.html)도 같은 언어로 나온다.
- `Locale.set_language("en")`으로 바꾸면 저장되고 `Locale.language_changed`가 나간다.

대신 보여 줄 언어(`internationalization/locale/fallback`)는 비워 둔다(`""`). 번역이 없으면 원문(한국어)이 나온다.
`"ko"`로 두면 Godot이 내보낼 때 한국어용 ICU 줄바꿈 자료(4.6MB)를 웹 빌드에 넣는데,
한글은 그 자료가 있어도 글자 사이에서 줄이 바뀌어 얻는 것이 없다.

## 글 더하기

1. 코드에 한국어로 쓰고 `tr()`로 감싼다. 숫자가 들어가면 `tr("가진 돈 %d G") % money`.
   영어 어순이 다르면 이름 자리를 쓴다: `tr("{year}년차 {season} {day}일").format({...})` → `"{season} {day}, Year {year}"`.
2. 리소스의 이름(`display_name`, `role`)은 한국어 그대로 두고, 화면에 보일 때 `tr(item.display_name)`.
3. 알림·안내·창에 넘기는 글은 부르는 쪽에서 미리 옮겨서 넘긴다(받는 쪽은 그대로 보인다).
4. `python3 tools/i18n/extract.py` → 빠진 번역이 "파일:줄: 원문"으로 나온다. 알맞은 PO 파일에 더한다.
   ```
   msgid "가방이 가득 찼어요"
   msgstr "Your bag is full"
   ```
5. 개발자만 보는 기록(`push_warning`, `print` 등)은 옮기지 않는다. 그 밖에 옮기지 않을 글은 줄 끝에 `# notr`.

영어 문장은 첫 글자만 대문자(sentence case), 아이템 이름은 단어마다 대문자(Title Case: `Turnip Seeds`).

## 대사

`data/dialogue.csv`의 줄마다 `text_en`을 채운다. `\n`(줄바꿈) 수는 한국어와 같게, 한 줄은 240자 이하.
비어 있으면 한국어가 나온다. 같은 날에는 언어와 상관없이 같은 줄을 고른다.

## 검사

```bash
godot --headless --path . res://tests/i18n_test.tscn          # 번역 빠짐, 형식 자리(%s, {name}) 일치, 대사 영어 줄
godot --headless --path . res://tests/smoke_test.tscn -- --lang=en   # 영어로 한 바퀴
python3 tools/i18n/extract.py                                   # 같은 규칙으로 POT 만들기 + 빠진 번역
```
다른 테스트는 원문 글과 비교하므로 시작할 때 `Locale.set_language("ko", false)`로 한국어에 고정한다.

## 언어 더하기 (예: 일본어)

1. `locale/ja/game.po`, `locale/ja/ui.po`를 만들고 `project.godot`의 `internationalization/locale/translations`에 넣는다.
2. `Locale.LANGUAGES`에 `"ja": "日本語"`를 더한다(언어 이름은 그 언어로).
3. `data/dialogue.csv`에 `text_ja` 열, `Dialogue.COLUMNS`에 `"ja": "text_ja"`.
4. 글꼴이 그 글자를 다 갖고 있는지 본다(Gaegu·Gowun Dodum은 한글·라틴만 있다).
5. `tests/i18n_test.gd`가 영어만 보므로 새 언어도 보게 늘린다.
