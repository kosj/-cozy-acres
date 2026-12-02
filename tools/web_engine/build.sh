#!/usr/bin/env bash
# 이 게임에 필요한 것만 넣은 웹 엔진(내보내기 템플릿)을 만든다.
# 공식 웹 템플릿에는 2D 물리·내비게이션·XR·네트워킹·동영상·고급 글자 처리(ICU/HarfBuzz) 등
# 이 게임이 쓰지 않는 것이 다 들어 있어 index.wasm 이 39.5MB 다. 쓰는 모듈만 켜고 크기 우선으로 최적화한다.
#
#   tools/web_engine/build.sh <godot 소스 폴더> <결과 zip 경로>
# 필요한 것: Emscripten 4.0.20(Godot 4.7 공식 웹 템플릿과 같은 판), Python, SCons 4.10.
# CI(.github/workflows/web_engine.yml)가 이 파일이 바뀔 때만 다시 만들고 캐시에 둔다(약 1시간).
#
# 켜는 모듈과 이유
#   gdscript          게임 스크립트
#   freetype          TTF 글꼴(개구·고운돋움)
#   text_server_fb    글자 배치. 한글은 조합이 필요 없어 간단한 쪽으로 충분하다(ICU·HarfBuzz 를 뺀다)
#   basis_universal   모델 텍스처(Basis)를 브라우저에서 GPU 형식으로 바꾼다
#   godot_physics_3d  플레이어·주민 충돌(Jolt 는 쓰지 않음)
#   ogg vorbis mp3    소리
#   webp              무손실 UI 텍스처(.ctex 안 WebP)
#   svg               기본 테마 아이콘(슬라이더 손잡이 등)
#   regex             묶음(town.pck)의 uid 읽기(src/core/content_packs.gd)
#   bcdec             BC 압축 텍스처를 지원하지 않는 GPU 에서 풀기
# 끄는 기능: 2D 물리, 2D·3D 내비게이션, XR, minizip(.zip 묶음), brotli(WOFF2),
#   고급 GUI(RichTextLabel·TextEdit·Tree·PopupMenu·OptionButton 등. 라이선스 화면은 Label 로 그린다)
set -euo pipefail
SRC="$1"
OUT="$2"
cd "$SRC"
rm -rf editor  # 템플릿에 에디터 코드가 섞이지 않게(Godot CI 와 같은 처리)
FLAGS=(
  platform=web target=template_release arch=wasm32 threads=no
  production=yes optimize=size lto=full debug_symbols=no use_closure_compiler=yes
  modules_enabled_by_default=no
  module_gdscript_enabled=yes module_freetype_enabled=yes module_text_server_fb_enabled=yes
  module_basis_universal_enabled=yes module_godot_physics_3d_enabled=yes
  module_ogg_enabled=yes module_vorbis_enabled=yes module_mp3_enabled=yes
  module_webp_enabled=yes module_svg_enabled=yes module_regex_enabled=yes module_bcdec_enabled=yes
  disable_physics_2d=yes disable_navigation_2d=yes disable_navigation_3d=yes disable_xr=yes disable_advanced_gui=yes
  minizip=no brotli=no
)
echo "scons ${FLAGS[*]}"
scons "${FLAGS[@]}" -j"$(nproc)"
ls -l bin/
mkdir -p "$(dirname "$OUT")"
cp bin/godot.web.template_release.wasm32.nothreads.zip "$OUT"
unzip -l "$OUT"
