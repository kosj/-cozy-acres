class_name Look
extends Object
## 화면 UI의 색과 글꼴. 어디에 무엇을 쓰는지는 docs/ui-design.md.
## 크라프트지 위 글자는 언제나 먹색(INK)이다. 빨강·초록·파랑은 표시와 채움에만 쓰고,
## 글자로 쓸 때는 흰 종이(PAGE) 위에서만 쓴다.

const KRAFT := Color("#D4B587")
const KRAFT_LIGHT := Color("#E6D0A8")
const KRAFT_DARK := Color("#9C7B52")
const INK := Color("#26352B")
const INK_SOFT := Color("#4B4A3B")
const PAGE := Color("#F3F3EC")
const SEAL := Color("#B83A2B")
const SPROUT := Color("#4F7F32")
const RAIN := Color("#3F6A99")
## 동전·해에만 쓰는 놋쇠색
const BRASS := Color("#C99A3B")
## 형광펜
const MARKER := Color(0.96, 0.85, 0.3, 0.62)
## 먹 그림자(흐리지 않음)
const SHADOW := Color(0.149, 0.208, 0.169, 0.36)

const HAND := preload("res://assets/ui/fonts/hand.tres")
const BODY := preload("res://assets/ui/fonts/body.tres")

## 글자 크기 단계
const SIZE_S := 15
const SIZE_M := 18
const SIZE_L := 22
const SIZE_XL := 28
const SIZE_TITLE := 40
const SIZE_HUGE := 64


static var _hand_by_size := {}


## 크기에 맞춰 글자 사이를 살짝 좁힌 손글씨 글꼴(크기의 약 4%).
## 한글이 작고 듬성한 문제는 글꼴 파일에서 고쳤다(tools/fonts/subset.py HANGUL_FIX).
static func hand_font(size: int) -> Font:
	var key := clampi(int(round(size * 0.04)), 0, 4)
	if not _hand_by_size.has(key):
		var f: FontVariation = HAND.duplicate()
		f.spacing_glyph = -key
		_hand_by_size[key] = f
	return _hand_by_size[key]


## 1240 → "1,240"
static func number(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


## 돈 표기: "1,240 G"
static func money(n: int) -> String:
	return "%s G" % number(n)


## 손글씨 라벨(이름표, 제목, 버튼, 숫자).
static func hand(text: String, size: int = SIZE_L, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	style_hand(l, size, color)
	return l


## 읽는 글 라벨(대사, 설명).
static func body(text: String, size: int = SIZE_M, color: Color = INK) -> Label:
	var l := Label.new()
	l.text = text
	style_body(l, size, color)
	return l


static func style_hand(c: Control, size: int, color: Color = INK) -> void:
	c.add_theme_font_override("font", hand_font(size))
	c.add_theme_font_size_override("font_size", size)
	c.add_theme_color_override("font_color", color)


static func style_body(c: Control, size: int, color: Color = INK) -> void:
	c.add_theme_font_override("font", BODY)
	c.add_theme_font_size_override("font_size", size)
	c.add_theme_color_override("font_color", color)


## 요일 색: 토요일 파랑, 일요일 빨강(한국 달력). index 0=월 … 6=일
static func weekday_color(index: int) -> Color:
	match index:
		5:
			return RAIN
		6:
			return SEAL
	return INK


## 바탕색 위에서 읽히는 글자색(먹 또는 흰 종이).
static func text_on(bg: Color) -> Color:
	return INK if bg.get_luminance() > 0.45 else PAGE


## 왼쪽에 먹선 그림이 붙은 버튼(예: 공책 그림 + "주민").
static func icon_button(text: String, kind: InkIcon.Kind, icon_px: float = 26.0) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		var sb: StyleBox = b.get_theme_stylebox(s).duplicate()
		sb.content_margin_left += icon_px + 6.0
		b.add_theme_stylebox_override(s, sb)
	var icon := InkIcon.new(kind, icon_px)
	icon.name = "Icon"
	b.add_child(icon)
	# 버튼 높이가 정해진 뒤 세로 가운데에 둔다.
	b.resized.connect(func() -> void:
		var x := (b.size.x - icon_px) * 0.5 if b.text.is_empty() else 14.0
		icon.position = Vector2(x, (b.size.y - icon_px) * 0.5 - 1.0))
	if text.is_empty():
		for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
			var sb: StyleBox = b.get_theme_stylebox(s)
			sb.content_margin_left = 10.0
			sb.content_margin_right = 10.0
	return b


## 띄어쓰기 단위로 줄을 나눈다. 한글은 글자 사이에서도 줄이 바뀌므로 직접 나눈다.
## 낱말 하나가 칸보다 길 때만 그 안에서 넘친다. 원래 있던 줄바꿈은 지킨다.
static func wrap(text: String, font: Font, size: int, width: float) -> String:
	var out := PackedStringArray()
	for para in text.split("\n"):
		var line := ""
		for word in para.split(" ", false):
			var trial := word if line.is_empty() else line + " " + word
			if line.is_empty() or font.get_string_size(trial, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x <= width:
				line = trial
			else:
				out.append(line)
				line = word
		out.append(line)
	return "\n".join(out)
