extends Control
## UI 견본: 종이·버튼·글꼴·아이콘을 한 화면에 늘어놓고 PNG로 저장한다(디자인 확인용).
##   xvfb-run godot --path . --rendering-driver opengl3 --resolution 1280x720 res://tests/ui_swatch.tscn -- --out=/tmp/swatch.png

func _ready() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.42, 0.6, 0.3)  # 풀밭 위에 얹힌 모습을 본다
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var root := HBoxContainer.new()
	root.position = Vector2(24, 24)
	root.add_theme_constant_override("separation", 24)
	add_child(root)

	var col1 := VBoxContainer.new()
	col1.add_theme_constant_override("separation", 18)
	root.add_child(col1)
	var kraft := PanelContainer.new()
	var kv := VBoxContainer.new()
	kraft.add_child(kv)
	kv.add_child(Look.hand("잡화점 General Store", Look.SIZE_TITLE))
	kv.add_child(Look.body("어머, 새로 이사 온 농장 주인이죠? 반가워요!", Look.SIZE_L))
	kv.add_child(Look.body("Oh, you must be the new farmer! Welcome.", Look.SIZE_M, Look.INK_SOFT))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	kv.add_child(row)
	var b1 := Button.new()
	b1.text = "1개"
	row.add_child(b1)
	var b2 := Button.new()
	b2.text = "하루 시작"
	b2.theme_type_variation = &"PrimaryButton"
	row.add_child(b2)
	var b3 := Button.new()
	b3.text = "닫기"
	b3.disabled = true
	row.add_child(b3)
	col1.add_child(kraft)

	var choices := PanelContainer.new()
	var cv := VBoxContainer.new()
	choices.add_child(cv)
	for t in ["물건 사기", "이야기하기", "선물하기"]:
		var c := Button.new()
		c.text = t
		c.theme_type_variation = &"ChoiceButton"
		c.alignment = HORIZONTAL_ALIGNMENT_LEFT
		cv.add_child(c)
	col1.add_child(choices)
	(cv.get_child(1) as Button).grab_focus()

	var tag := PanelContainer.new()
	tag.theme_type_variation = &"TagPanel"
	var tv := VBoxContainer.new()
	tag.add_child(tv)
	tv.add_child(Look.hand("할 일  4/11", Look.SIZE_M))
	tv.add_child(Look.hand("씨앗 모두 심기", Look.SIZE_XL))
	tv.add_child(Look.body("남은 순무 씨앗 14개도 갈고, 심고, 물을 줘요.", Look.SIZE_S + 1))
	col1.add_child(tag)

	var col2 := VBoxContainer.new()
	col2.add_theme_constant_override("separation", 18)
	root.add_child(col2)
	var receipt := PanelContainer.new()
	receipt.theme_type_variation = &"ReceiptPanel"
	var rv := VBoxContainer.new()
	receipt.add_child(rv)
	rv.add_child(Look.hand("출하 전표", Look.SIZE_XL))
	rv.add_child(Look.body("순무 × 12 ........ 420 G", Look.SIZE_M))
	rv.add_child(Look.body("마늘 × 3 .......... 180 G", Look.SIZE_M))
	rv.add_child(Look.hand("합계 600 G", Look.SIZE_XL))
	col2.add_child(receipt)
	var note := PanelContainer.new()
	note.theme_type_variation = &"NotebookPanel"
	note.custom_minimum_size = Vector2(360, 200)
	var nv := VBoxContainer.new()
	note.add_child(nv)
	nv.add_child(Look.hand("주민 수첩", Look.SIZE_XL))
	nv.add_child(Look.hand("미라", Look.SIZE_L))
	col2.add_child(note)
	var slip := PanelContainer.new()
	slip.theme_type_variation = &"SlipPanel"
	slip.add_child(Look.body("돈이 모자랍니다", Look.SIZE_M))
	col2.add_child(slip)

	var col3 := VBoxContainer.new()
	col3.add_theme_constant_override("separation", 14)
	root.add_child(col3)
	var cal := PanelContainer.new()
	cal.theme_type_variation = &"CalendarPage"
	cal.custom_minimum_size = Vector2(96, 0)
	var calv := VBoxContainer.new()
	calv.add_theme_constant_override("separation", -8)
	cal.add_child(calv)
	var season := Look.hand("봄", Look.SIZE_S)
	season.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	calv.add_child(season)
	var num := Look.hand("5", 64)
	num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	calv.add_child(num)
	var wd := Look.hand("일요일", Look.SIZE_M, Look.SEAL)
	wd.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	calv.add_child(wd)
	col3.add_child(cal)
	var icons := GridContainer.new()
	icons.columns = 4
	icons.add_theme_constant_override("h_separation", 10)
	icons.add_theme_constant_override("v_separation", 10)
	for k in InkIcon.Kind.values():
		var ic := InkIcon.new(k, 36.0)
		if k == InkIcon.Kind.KEY:
			ic.text = "E"
		icons.add_child(ic)
	col3.add_child(icons)
	var bar := ProgressBar.new()
	bar.custom_minimum_size = Vector2(160, 14)
	bar.value = 64
	bar.show_percentage = false
	col3.add_child(bar)
	var hearts := HeartRow.new()
	hearts.heart_size = 16.0
	hearts.value = 3.5
	col3.add_child(hearts)

	var out := "user://swatch.png"
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="):
			out = a.trim_prefix("--out=")
	await get_tree().create_timer(0.4).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(out)
	print("saved ", out)
	get_tree().quit()
