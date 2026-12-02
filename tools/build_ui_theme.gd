extends SceneTree
## UI 테마(assets/ui/theme.tres)와 글꼴 묶음(assets/ui/fonts/*.tres)을 만든다.
## 테마를 바꿀 때는 이 파일을 고치고 다시 돌린다(docs/ui-design.md).
##   godot --headless --path . --script res://tools/build_ui_theme.gd

const KRAFT := Color("#D4B587")
const KRAFT_LIGHT := Color("#E6D0A8")
const KRAFT_DARK := Color("#9C7B52")
const INK := Color("#26352B")
const PAGE := Color("#F3F3EC")
const SEAL := Color("#B83A2B")
const SPROUT := Color("#4F7F32")
const RAIN := Color("#3F6A99")
const MARKER := Color(0.96, 0.85, 0.3, 0.62)
const SHADOW := Color(0.149, 0.208, 0.169, 0.36)
const GRAIN_PATH := "res://assets/ui/paper_grain.png"

var _seed := 1


func _init() -> void:
	var body_base: FontFile = load("res://assets/fonts/GowunDodum-Regular.ttf")
	var hand_base: FontFile = load("res://assets/fonts/Gaegu-Bold.ttf")
	# Gowun Dodum 은 획이 가늘어 작은 글자에서 흐려 보이므로 조금 굵힌다.
	var body := FontVariation.new()
	body.base_font = body_base
	body.variation_embolden = 0.45
	body.fallbacks = [hand_base]
	_save(body, "res://assets/ui/fonts/body.tres")
	# 글자 사이를 살짝 좁힌다(크기별 값은 Look.hand_font).
	var hand := FontVariation.new()
	hand.base_font = hand_base
	hand.spacing_glyph = -1
	hand.fallbacks = [body_base]
	_save(hand, "res://assets/ui/fonts/hand.tres")

	var t := Theme.new()
	t.default_font = body
	t.default_font_size = 20
	t.set_color("font_color", "Label", INK)

	# ---------------------------------------------------------- 버튼: 밝은 크라프트 꼬리표, 누르면 그림자가 사라지며 내려간다
	_button_styles(t, "Button", KRAFT_LIGHT, KRAFT_LIGHT.lightened(0.25), INK)
	t.set_font("font", "Button", hand)
	t.set_font_size("font_size", "Button", 26)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, "Button", INK)
	t.set_color("font_disabled_color", "Button", Color(INK, 0.45))

	# 확인 버튼: 새싹 초록 + 흰 글자
	t.set_type_variation("PrimaryButton", "Button")
	_button_styles(t, "PrimaryButton", SPROUT, SPROUT.lightened(0.12), PAGE)
	for c in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		t.set_color(c, "PrimaryButton", PAGE)

	# 고르기 줄: 평소엔 글자만, 가리키거나 고르면 형광펜
	t.set_type_variation("ChoiceButton", "Button")
	var plain := StyleBoxEmpty.new()
	_margins(plain, 14, 6, 14, 6)
	var mark := _paper(MARKER)
	mark.marker = true
	_margins(mark, 14, 6, 14, 6)
	t.set_stylebox("normal", "ChoiceButton", plain)
	t.set_stylebox("hover", "ChoiceButton", mark)
	t.set_stylebox("pressed", "ChoiceButton", mark)
	t.set_stylebox("hover_pressed", "ChoiceButton", mark)
	t.set_stylebox("focus", "ChoiceButton", mark)
	t.set_stylebox("disabled", "ChoiceButton", plain)
	t.set_font("font", "ChoiceButton", body)
	t.set_font_size("font_size", "ChoiceButton", 22)

	# 글자만 있는 작은 버튼(안내 끄기 등): 밑줄 대신 옅은 먹
	t.set_type_variation("LinkButtonFlat", "Button")
	var link := StyleBoxEmpty.new()
	_margins(link, 6, 2, 6, 2)
	for s in ["normal", "hover", "pressed", "hover_pressed", "disabled"]:
		t.set_stylebox(s, "LinkButtonFlat", link)
	var link_focus := _paper(MARKER)
	link_focus.marker = true
	t.set_stylebox("focus", "LinkButtonFlat", link_focus)
	t.set_font("font", "LinkButtonFlat", body)
	t.set_font_size("font_size", "LinkButtonFlat", 15)
	t.set_color("font_color", "LinkButtonFlat", Color(INK, 0.7))
	t.set_color("font_hover_color", "LinkButtonFlat", INK)

	# ---------------------------------------------------------- 종이들
	var kraft := _kraft()
	_margins(kraft, 26, 20, 26, 22)
	t.set_stylebox("panel", "PanelContainer", kraft)

	t.set_type_variation("PagePanel", "PanelContainer")
	var page := _paper(PAGE)
	page.corner = 0.0
	_margins(page, 24, 18, 24, 20)
	t.set_stylebox("panel", "PagePanel", page)

	t.set_type_variation("ReceiptPanel", "PanelContainer")
	var receipt := _paper(PAGE)
	receipt.corner = 0.0
	receipt.bottom_edge = PaperStyle.Edge.ZIGZAG
	receipt.tooth = 14.0
	_margins(receipt, 26, 22, 26, 30)
	t.set_stylebox("panel", "ReceiptPanel", receipt)

	t.set_type_variation("NotebookPanel", "PanelContainer")
	var note := _paper(PAGE)
	note.corner = 2.0
	note.rule_spacing = 34.0
	note.rule_top = 84.0
	note.margin_x = 56.0
	note.rule_color = Color(0.3, 0.5, 0.82, 0.9)
	_margins(note, 76, 22, 28, 22)
	t.set_stylebox("panel", "NotebookPanel", note)

	t.set_type_variation("TagPanel", "PanelContainer")
	var tag := _kraft()
	tag.corner = 10.0
	tag.hole = Vector2(22, 22)
	_margins(tag, 44, 12, 16, 14)
	t.set_stylebox("panel", "TagPanel", tag)

	t.set_type_variation("SlipPanel", "PanelContainer")
	var slip := _paper(PAGE)
	slip.corner = 1.0
	slip.shadow_offset = Vector2(0, 3)
	_margins(slip, 18, 8, 18, 10)
	t.set_stylebox("panel", "SlipPanel", slip)

	t.set_type_variation("CalendarPage", "PanelContainer")
	var cal := _paper(PAGE)
	cal.corner = 0.0
	cal.binding = SEAL
	cal.binding_height = 12.0
	_margins(cal, 10, 16, 10, 8)
	t.set_stylebox("panel", "CalendarPage", cal)

	# 핫바 띠
	t.set_type_variation("StripPanel", "PanelContainer")
	var strip := _kraft()
	strip.corner = 4.0
	_margins(strip, 8, 8, 8, 8)
	t.set_stylebox("panel", "StripPanel", strip)

	# ---------------------------------------------------------- 막대(기력)
	var bar_bg := StyleBoxFlat.new()
	bar_bg.bg_color = Color(KRAFT_DARK, 0.35)
	bar_bg.set_border_width_all(2)
	bar_bg.border_color = INK
	bar_bg.set_corner_radius_all(3)
	var bar_fill := StyleBoxFlat.new()
	bar_fill.bg_color = SPROUT
	bar_fill.set_corner_radius_all(2)
	bar_fill.set_expand_margin_all(-2.0)
	t.set_stylebox("background", "ProgressBar", bar_bg)
	t.set_stylebox("fill", "ProgressBar", bar_fill)
	# 음량 막대도 키보드·패드로 고르면 빨간 연필 테두리
	var slider_focus := _focus_ring()
	slider_focus.grow = 3.0
	t.set_stylebox("focus", "HSlider", slider_focus)

	# ---------------------------------------------------------- 스크롤 막대: 가는 먹 막대
	var track := StyleBoxFlat.new()
	track.bg_color = Color(KRAFT_DARK, 0.25)
	track.set_corner_radius_all(4)
	track.content_margin_left = 5
	track.content_margin_right = 5
	var grab := StyleBoxFlat.new()
	grab.bg_color = Color(INK, 0.75)
	grab.set_corner_radius_all(4)
	var grab_hi := grab.duplicate()
	grab_hi.bg_color = INK
	for sb_type in ["VScrollBar", "HScrollBar"]:
		t.set_stylebox("scroll", sb_type, track)
		t.set_stylebox("grabber", sb_type, grab)
		t.set_stylebox("grabber_highlight", sb_type, grab_hi)
		t.set_stylebox("grabber_pressed", sb_type, grab_hi)

	_save(t, "res://assets/ui/theme.tres")
	print("UI 테마를 만들었습니다.")
	quit()


func _paper(fill: Color) -> PaperStyle:
	var s := PaperStyle.new()
	s.fill = fill
	s.outline = INK
	s.shadow = SHADOW
	s.seed = _seed
	_seed += 1
	return s


func _kraft() -> PaperStyle:
	var s := _paper(KRAFT)
	s.grain = load(GRAIN_PATH)
	s.grain_color = Color(0.36, 0.22, 0.08, 0.15)
	return s


func _button_styles(t: Theme, type: String, fill: Color, hover: Color, _text: Color) -> void:
	var normal := _paper(fill)
	normal.corner = 6.0
	normal.shadow = INK
	normal.shadow_offset = Vector2(0, 3)
	normal.wobble = 0.4
	_margins(normal, 18, 6, 18, 9)
	var hov: PaperStyle = normal.duplicate()
	hov.fill = hover
	var pressed: PaperStyle = normal.duplicate()
	pressed.shadow_offset = Vector2.ZERO
	pressed.fill = fill.darkened(0.06)
	# 눌린 만큼(3px) 글자도 내려간다.
	_margins(pressed, 18, 9, 18, 6)
	var disabled: PaperStyle = normal.duplicate()
	disabled.fill = Color(fill, 0.55)
	disabled.outline = Color(INK, 0.4)
	disabled.shadow_offset = Vector2.ZERO
	# 키보드·패드로 고른 단추: 빨간 연필로 둘러 그린 테두리(도구 칸의 빨간 동그라미와 같은 표시)
	var focus := _focus_ring()
	t.set_stylebox("normal", type, normal)
	t.set_stylebox("hover", type, hov)
	t.set_stylebox("pressed", type, pressed)
	t.set_stylebox("hover_pressed", type, pressed)
	t.set_stylebox("disabled", type, disabled)
	t.set_stylebox("focus", type, focus)


func _focus_ring() -> PaperStyle:
	var f := _paper(Color(0, 0, 0, 0))
	f.outline = SEAL
	f.outline_width = 3.0
	f.shadow = Color(0, 0, 0, 0)
	f.wobble = 1.4
	f.corner = 8.0
	f.grow = 5.0
	return f


func _margins(s: StyleBox, l: float, top: float, r: float, b: float) -> void:
	s.content_margin_left = l
	s.content_margin_top = top
	s.content_margin_right = r
	s.content_margin_bottom = b


func _save(res: Resource, path: String) -> void:
	var err := ResourceSaver.save(res, path)
	if err != OK:
		push_error("저장 실패 %s: %s" % [path, error_string(err)])
