# Cozy Acres

농사, 채집, 마을 주민과의 관계를 다루는 3D 코지 농장 게임. Godot 4.7로 만들고 웹(데스크톱·모바일 브라우저)에 먼저 내고, 같은 프로젝트로 윈도우 버전을 낸다.

- 플레이: main에 푸시하면 GitHub Pages로 자동 배포된다.
- 현재 단계: **M0 준비** — 프로젝트 뼈대, 빌드 자동화, 아트·사운드 공정, 시범 에셋 3종.

## 실행

1. [Godot 4.7](https://godotengine.org/download) (표준판, .NET 아님)을 설치한다.
2. 이 폴더의 `project.godot`을 연다. 처음 열 때 에셋을 가져오느라 1~2분 걸린다.
3. F5로 실행한다.

| 동작 | 키보드·마우스 | 게임패드 | 터치 |
| --- | --- | --- | --- |
| 이동 | WASD / 방향키 | 왼쪽 스틱 | 화면 왼쪽 절반을 누르고 끌기 |
| 도구 사용 | 왼쪽 클릭 / C | X | 사용 버튼 |
| 상호작용 | 오른쪽 클릭 / E / Space | A | 행동 버튼 |
| 도구 바꾸기 | 1~4 / Tab | RB | 도구 버튼 |
| 확대·축소 | 마우스 휠 | | |

## 구조

```
src/core/      오토로드: EventBus, Platform(입력·기기), Quality(품질 프리셋), GameClock, SaveGame, AudioDirector
src/world/     농장 씬, 플레이어, 카메라
src/ui/        첫 화면, HUD, 터치 조작
scenes/        .tscn
data/          게임 데이터 (audio_manifest.csv 등)
assets/        게임에 들어가는 최종 에셋만 (models, audio, fonts, ui)
art_source/    VARCO 원본, .blend (Git LFS, 게임 빌드에서 제외)
tools/         Blender·오디오 자동화 스크립트 (게임 빌드에서 제외)
tests/         헤드리스 스모크 테스트, 화면 캡처 도구
docs/          아트 바이블, 공정 문서, 미리보기
```

시스템끼리는 `EventBus` 시그널로만 이야기한다. 예: `GameClock`이 `day_ended`를 보내면 농장 씬이 저장한다.

## 기술 원칙

- 렌더러는 **Compatibility(WebGL 2)** 하나. 웹에서는 Forward+/Mobile이 동작하지 않는다.
- 언어는 **GDScript**. Godot 4의 C# 프로젝트는 웹으로 내보낼 수 없다.
- 웹 내보내기는 **스레드 없는 빌드**(기본값). itch.io·GitHub Pages·iOS Safari에서 별도 헤더 없이 돈다.
- 저장은 `user://save_0.json`. 웹에서는 브라우저 저장소에 남는다.
- 품질 프리셋: 웹 모바일 LOW, 웹 데스크톱 MEDIUM, 윈도우 HIGH. 게임 시작 후 3초간 FPS를 재서 모자라면 한 단계 내린다.

## 테스트

```bash
godot --headless --path . res://tests/smoke_test.tscn   # 이동·시간·저장·불러오기·품질 프리셋
```

CI(`.github/workflows/web.yml`)가 푸시마다 스모크 테스트 → 웹 내보내기 → Pages 배포를 한다.
윈도우 빌드는 `Windows build` 워크플로를 수동 실행하거나 `v*` 태그를 푸시하면 아티팩트로 나온다.

## 공정 문서

- [아트 바이블](docs/art-bible.md): 방향, 팔레트, 비율, 예산, 이름 규칙, VARCO 프롬프트, 시범 에셋 결과
- [3D 에셋 공정](docs/asset-pipeline.md): VARCO → Blender 자동 변환 → 검수 → 폴리싱 → Godot
- [사운드 공정](docs/audio-pipeline.md): ElevenLabs 목록, 생성 순서, 음량 맞추기

## 라이선스

- 글꼴: Pretendard (SIL Open Font License 1.1, `assets/fonts/Pretendard-LICENSE.txt`)
