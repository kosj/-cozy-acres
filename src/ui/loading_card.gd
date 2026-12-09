class_name LoadingCard
extends Control
## 화면이 어두운 사이(장소를 읽고 셰이더를 미리 그리는 동안) 가운데에 뜨는 종이 카드.
## "불러오는 중" 글자 아래 밭 여덟 칸에서 새싹이 차례로 돋았다 들어간다(웹 첫 화면 web/shell.html 과 같은 모양).
## World 의 어둠 막(CanvasLayer 50) 위에 붙는다. 무거운 읽기 직전에 appear(true) 로 바로 띄워야
## 멈춘 프레임에도 카드가 보인다.

const PLOTS := 8
const STEP := 0.16  # 새싹 하나가 돋는 간격(초)

var _card: PanelContainer
var _row: _Plots
var _label: Label
var _tw: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	process_mode = Node.PROCESS_MODE_ALWAYS
	_card = PanelContainer.new()
	_card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var st := PaperStyle.new()
	st.fill = Look.PAGE
	st.corner = 3.0
	st.wobble = 0.6
	st.seed = 17
	st.content_margin_left = 30
	st.content_margin_right = 30
	st.content_margin_top = 18
	st.content_margin_bottom = 16
	_card.add_theme_stylebox_override("panel", st)
	add_child(_card)
	# 그림 아이콘을 모두 한 번씩 카드 뒤에 아주 작고 흐리게 그려 둔다. 처음 그리는 모양(예: 밤이 되어
	# 일력에 처음 뜨는 달)은 그 순간 브라우저가 그리기 셰이더를 새로 만들어 휴대폰에서 0.2초 멈췄다(2026-12-09 19:57).
	var warm := HBoxContainer.new()
	warm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	warm.modulate.a = 0.02
	for k in InkIcon.Kind.values():
		warm.add_child(InkIcon.new(k, 3.0))
	_card.add_child(warm)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 8)
	_card.add_child(box)
	_row = _Plots.new()
	_row.custom_minimum_size = Vector2(PLOTS * 36.0 - 10.0, 34.0)
	_row.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	box.add_child(_row)
	_label = Look.hand(tr("불러오는 중"), Look.SIZE_L, Look.INK_SOFT)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(_label)
	_card.rotation_degrees = -1.2
	item_rect_changed.connect(_place)
	visible = false
	modulate.a = 0.0


func _notification(what: int) -> void:
	if what == NOTIFICATION_TRANSLATION_CHANGED and _label:
		_label.text = tr("불러오는 중")


## 띄운다. instant 면 바로(무거운 읽기 직전), 아니면 살짝 나타난다.
func appear(instant: bool = false) -> void:
	if _tw:
		_tw.kill()
	visible = true
	_row.started = Time.get_ticks_msec()
	_place()
	if instant:
		modulate.a = 1.0
	else:
		_tw = create_tween()
		_tw.tween_property(self, "modulate:a", 1.0, 0.15)


func vanish() -> void:
	if not visible:
		return
	if _tw:
		_tw.kill()
	_tw = create_tween()
	_tw.tween_property(self, "modulate:a", 0.0, 0.15)
	_tw.tween_callback(hide)


func is_showing() -> bool:
	return visible and modulate.a > 0.0


func _place() -> void:
	if _card == null:
		return
	_card.reset_size()
	_card.pivot_offset = _card.size * 0.5
	_card.position = (size - _card.size) * 0.5


func _process(_delta: float) -> void:
	if visible:
		_row.queue_redraw()


## 밭 여덟 칸: 흙 두둑 위로 새싹이 왼쪽부터 차례로 돋고, 다 돋으면 다시 처음부터.
class _Plots:
	extends Control

	var started := 0

	func _draw() -> void:
		var t := float(Time.get_ticks_msec() - started) / 1000.0
		var cycle := (LoadingCard.PLOTS + 3) * LoadingCard.STEP
		var phase := fmod(t, cycle)
		for i in LoadingCard.PLOTS:
			var x := i * 36.0 + 13.0
			var base := size.y - 5.0
			# 두둑
			var soil := PackedVector2Array()
			for k in 9:
				var a := PI * float(k) / 8.0
				soil.append(Vector2(x - cos(a) * 13.0, base - sin(a) * 6.0))
			soil.append(Vector2(x + 13.0, base + 4.0))
			soil.append(Vector2(x - 13.0, base + 4.0))
			draw_colored_polygon(soil, Look.KRAFT_DARK)
			draw_polyline(soil + PackedVector2Array([soil[0]]), Look.INK, 1.5, true)
			# 새싹: 자기 차례가 지나면 자란다(0~1)
			var g := clampf((phase - i * LoadingCard.STEP) / LoadingCard.STEP, 0.0, 1.0)
			if g <= 0.0:
				continue
			var h := 16.0 * g
			var top := Vector2(x, base - 5.0 - h)
			draw_line(Vector2(x, base - 5.0), top, Look.SPROUT, 3.0, true)
			if g >= 0.7:
				var leaf := (g - 0.7) / 0.3
				for side in [-1.0, 1.0]:
					# 잎: 줄기 끝에서 비스듬히 위로 뻗은 렌즈 모양
					var tip := top + Vector2(side * 10.0, -4.0) * leaf
					var mid := (top + tip) * 0.5
					var n := (tip - top).orthogonal().normalized() * 3.2 * leaf
					var pts := PackedVector2Array()
					for k in 7:
						var u := float(k) / 6.0
						pts.append(top.lerp(tip, u) + n * sin(u * PI))
					for k in range(5, 0, -1):
						var u := float(k) / 6.0
						pts.append(top.lerp(tip, u) - n * sin(u * PI))
					draw_colored_polygon(pts, Look.SPROUT)
					draw_polyline(pts + PackedVector2Array([pts[0]]), Look.INK, 1.2, true)
					draw_line(top, mid, Look.INK.lerp(Look.SPROUT, 0.5), 1.0, true)
