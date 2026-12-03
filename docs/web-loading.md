# 웹 로딩 분할

웹 빌드는 묶음(.pck) 두 개로 나눈다. 첫 화면에는 농장에 필요한 것만 받고, 마을 에셋은 농장에서 노는 동안 뒤에서 받는다.

| 묶음 | 내용 | 크기 |
| --- | --- | --- |
| `index.pck` (기본) | 첫 화면, 농장, 공용 에셋(플레이어·나무·작물·도구·울타리·표지판 등), 모든 스크립트·데이터, `scenes/town.tscn` | 11.4MB |
| `town.pck` (나중에) | 잡화점·집 두 채, 분수·벤치·가로등·게시판·씨앗 진열대, 주민 4명 모델과 텍스처 | 12.0MB |

나누기 전에는 `index.pck` 하나가 38.7MB였다. 묶음을 나눠 첫 화면까지 받는 양을 절반으로 줄였고(19.0MB),
모델 텍스처를 Basis Universal로 바꿔 한 번 더 줄였다(텍스처가 데스크톱·모바일 두 벌에서 한 벌로, `tools/fix_texture_imports.py`).
엔진 `index.wasm`은 별도이고 브라우저가 캐시한다. 공식 템플릿은 39.5MB인데, 이 게임이 쓰는 모듈만 넣어 직접 만든 엔진(`tools/web_engine/build.sh`, CI `web_engine.yml`)은 25.3MB다(36% 감소). 직접 만든 엔진이 캐시에 없으면 웹 빌드는 공식 템플릿으로 내보낸다(로그의 `engine: slim/official`).

## 흐름

1. 농장이 뜨면 `World.enter()`가 `ContentPacks.ensure_all()`을 부른다.
2. `ContentPacks`(src/core/content_packs.gd)가 `packs.json`을 받는다. 파일 이름, sha256, 크기가 들어 있다.
3. `user://packs/town.pck`가 있고 같은 해시면 그대로 얹는다. 없거나 해시가 다르면 `town.pck?v=<해시 앞 12자>`를 받아 해시를 확인하고 저장한 뒤 얹는다(`ProjectSettings.load_resource_pack`, 기존 파일은 덮어쓰지 않음).
4. 얹은 묶음의 `.import` 파일에서 uid를 읽어 등록한다. 기본 묶음의 uid 목록에는 따로 묶은 파일이 없어서, 등록하지 않으면 모델이 텍스처를 경로로 찾으며 경고를 낸다.
5. 다 받기 전에 마을 출입구에 들어서면 화면이 어두워진 채 "마을을 불러오는 중… 70%"가 나오고, 시간은 멈춘다. 받기에 실패하면(4번까지 1·2·4초 간격으로 다시 시도) 농장에 남고 알림이 뜬다. 하루가 끝나 농장으로 돌아갈 때는 기다리지 않는다.

`user://`는 브라우저 IndexedDB에 남으므로 두 번째 방문부터는 받지 않는다. 새 버전을 배포하면 `packs.json`의 해시가 바뀌어 새로 받는다.
에디터·테스트·윈도우 빌드는 에셋이 기본 묶음에 다 들어 있어 처음부터 준비된 것으로 본다.

## 묶음 정하기

`export_presets.cfg`:
- `Web`은 `exclude_filter`로 마을 에셋을 뺀다.
- `Web Town Pack`(내보내기 전용)은 `export_files`에 그 에셋만 고른다. 스크립트는 `src/*`로 뺀다.

마을 에셋을 새로 만들면 두 목록에 함께 넣는다. 농장에서도 쓰는 에셋은 넣지 않는다(예: 표지판).
주민 모델은 `NpcData.model_path`(경로)로 두고, 마을을 만들 때 불러온다. 시작할 때 `Relationships`가 주민 데이터를 읽어도 모델은 불러오지 않는다.

## 빌드와 검사

```bash
godot --headless --path . --export-release "Web" build/web/index.html
godot --headless --path . --export-pack "Web Town Pack" build/web/town.pck
# packs.json: {"town": {"file": "town.pck", "sha256": "<sha256>", "bytes": <크기>}} (CI가 만든다)

# 나눈 묶음이 완전한지: 기본 묶음으로 띄우고 마을 묶음을 얹어 농장 → 마을 이동, 건물·소품·주민 모델 확인
# 프로젝트 폴더 안에서 돌리면 폴더의 파일까지 보이므로 build/web 에서 돌린다.
(cd build/web && godot --headless --main-pack index.pck --script "$OLDPWD/tests/packs_test.gd" -- --pack-dir="$PWD")
# 기다림 화면 캡처: 화면 있는 실행 + --pack-delay=3 --shot=/tmp/wait.png
```

브라우저 확인(헤드리스 크롬, 마을 묶음을 600KB/s로 늦춰 받음): 첫 방문은 받은 뒤 `[ContentPacks] town 준비됨 (user://packs/town.pck)`가 찍히고, 새로고침하면 `town.pck`를 다시 요청하지 않고 저장해 둔 파일을 얹는다.

## 남은 위험

- iOS Safari는 오래 방문하지 않은 사이트의 저장소(IndexedDB)를 지울 수 있다. 그러면 다시 받는다(저장 파일도 같은 저장소라 함께 지워질 수 있다).
- 사파리 사생활 보호 모드는 IndexedDB를 쓰지 못할 수 있다. 저장이 안 되면 매번 받는다.
- 받는 동안 본문(약 20MB)을 메모리에 들고 있다가 파일로 쓴다. 웹에서 `HTTPRequest.download_file`로 바로 쓰면 파일이 남지 않는 경우가 있어서 이렇게 했다.
