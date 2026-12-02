class_name Credits
extends Control
## 만든 것과 라이선스 화면. itch.io 등에 올릴 때 지켜야 하는 저작권 표시를 모두 담는다.
## - 글꼴(SIL OFL 1.1): 저작권 줄과 라이선스 전문
## - Godot 엔진(MIT)과 엔진 안 제3자 라이브러리: Engine.get_copyright_info / get_license_info
## - 3D 모델·소리를 만든 도구
## 목록의 원본은 docs/licenses.md 와 assets/credits.csv. 새 에셋을 넣으면 거기에 먼저 적는다.

signal closed

const FONT_LICENSES := [
	["Gaegu", "Copyright 2018 The Gaegu Project Authors", "res://assets/fonts/Gaegu-OFL.txt"],
	["Gowun Dodum", "Copyright 2021 The Gowun Dodum Project Authors (https://github.com/yangheeryu/Gowun-Dodum)", "res://assets/fonts/GowunDodum-OFL.txt"],
]


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(Look.INK, 0.55)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(dim)

	var panel := PanelContainer.new()
	panel.theme_type_variation = &"PagePanel"
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var m := 40.0 if not Platform.is_portrait() else 20.0
	panel.offset_left = m
	panel.offset_top = m
	panel.offset_right = -m
	panel.offset_bottom = -m
	add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	v.add_child(Look.hand(tr("만든 것과 라이선스"), Look.SIZE_XL))

	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(scroll)
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.fit_content = true
	text.selection_enabled = true
	text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text.add_theme_font_override("normal_font", Look.BODY)
	text.add_theme_font_override("bold_font", Look.hand_font(Look.SIZE_L))
	text.add_theme_font_size_override("normal_font_size", Look.SIZE_S)
	text.add_theme_font_size_override("bold_font_size", Look.SIZE_L)
	text.add_theme_color_override("default_color", Look.INK)
	text.text = build_text()
	scroll.add_child(text)

	var close := Button.new()
	close.text = tr("닫기")
	close.size_flags_horizontal = Control.SIZE_SHRINK_END
	close.pressed.connect(_close)
	v.add_child(close)
	close.grab_focus.call_deferred()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed(&"menu") or event.is_action_pressed(&"ui_cancel"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	AudioDirector.play_ui("ui_click")
	closed.emit()
	queue_free()


## 화면에 보일 글 전체(BBCode). 테스트가 필요한 표시가 다 들어 있는지 확인한다.
static func build_text() -> String:
	var t := TranslationServer
	var out := PackedStringArray()
	out.append("[b]%s[/b]" % t.translate("만든 도구"))
	out.append(t.translate("3D 모델: VARCO 3D(NC AI)로 만들고 Blender에서 다듬었습니다."))
	out.append(t.translate("화면 그림(종이, 아이콘, 일력)과 셰이더는 이 게임을 위해 직접 만들었습니다."))
	out.append(t.translate("소리: 대부분 직접 합성했고, 새소리·동전·발소리 일부는 Kenney(kenney.nl)의 CC0 소리를 다듬어 썼습니다."))
	out.append("")
	out.append("[b]%s[/b]" % t.translate("글꼴"))
	for f in FONT_LICENSES:
		out.append("%s — %s" % [f[0], f[1]])
	out.append(t.translate("SIL Open Font License 1.1로 배포됩니다. 게임에 맞게 글자 수를 줄여 넣었습니다."))
	out.append("")
	out.append("[b]Godot Engine[/b]")
	out.append(Engine.get_license_text().strip_edges())
	out.append("")
	out.append("[b]%s[/b]" % t.translate("Godot 엔진에 포함된 라이브러리"))
	for info: Dictionary in Engine.get_copyright_info():
		var lines := PackedStringArray()
		for part: Dictionary in info["parts"]:
			for c: String in part["copyright"]:
				lines.append("© " + c)
			lines.append("(" + str(part["license"]) + ")")
		out.append("%s: %s" % [info["name"], " ".join(lines)])
	out.append("")
	out.append("[b]%s[/b]" % t.translate("라이선스 전문"))
	for f in FONT_LICENSES:
		var file := FileAccess.open(f[2], FileAccess.READ)
		if file:
			out.append("— %s —" % f[0])
			out.append(file.get_as_text().strip_edges())
			out.append("")
	var licenses := Engine.get_license_info()
	for name: String in licenses:
		out.append("— %s —" % name)
		out.append(str(licenses[name]).strip_edges())
		out.append("")
	return "\n".join(out)
