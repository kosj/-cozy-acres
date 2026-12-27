class_name FishingSession
extends Node3D
## 낚시 한 번(Fishing 설명 참고). 플레이어가 연못을 보고 낚싯대를 쓰면 생기고, 끝나면 사라진다.
## 순서: 던지기(찌가 날아감) → 기다리기(찌가 까딱까딱) → 입질(찌가 쑥, 이때 누르기) → 감기(오가는 표시가 초록 칸에 올 때 누르기).
## 사용·행동 버튼(터치 포함)이 모두 "누르기"다. 움직이면 줄을 감고 끝낸다. 누르기 쉽게: 입질은 1.3초, 초록 칸은 흔한 물고기일수록 넓다.

signal finished(fish: StringName)

enum State { CAST, WAIT, BITE, REEL, DONE }

const CAST_SECONDS := 0.55
## 던지기 동작(ToolRig "cast")에서 대를 앞으로 휘두르는 순간. 그때까지 찌는 대 끝에 매달려 있다.
const CAST_DELAY := 0.3
const WAIT_MIN := 4.0
const WAIT_MAX := 11.0
## 비 오는 날은 더 빨리 문다
const RAIN_WAIT := 0.65
const BITE_SECONDS := 1.3
const REEL_SECONDS := 4.5
## 초록 칸 너비(막대 0~1): 쉬운 물고기 0.42 ~ 어려운 물고기 0.16
const ZONE_EASY := 0.42
const ZONE_HARD := 0.16
## 표시가 막대를 한 번 가로지르는 시간(초): 쉬운 1.5 ~ 어려운 0.7
const SWEEP_EASY := 1.5
const SWEEP_HARD := 0.7

var state := State.CAST
var fish: StringName = &""
var player: Player
var water_cell := Vector2i.ZERO

var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _wait := 3.0
var _start := Vector3.ZERO
var _target := Vector3.ZERO
var _bobber: Node3D
var _line: MeshInstance3D
var _line_mesh := ImmediateMesh.new()
var _layer: CanvasLayer
var _panel: Control
var _label: Label
var _marker := 0.0
var _dir := 1.0
var _zone := Vector2(0.4, 0.7)
var _sweep := 1.2
## 검사용: 다음 입질까지 기다릴 시간을 정한다(음수면 무작위)
static var debug_wait := -1.0


## 연못 칸 water_cell 을 보고 던진다. 장면(현재 장소)에 붙여 돌려준다.
static func begin(p: Player, cell: Vector2i) -> FishingSession:
	var s := FishingSession.new()
	s.player = p
	s.water_cell = cell
	p.get_parent().add_child(s)
	return s


func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_start = player.rod_tip()
	var center := Player.cell_center(water_cell)
	# 찌는 칸 가운데에서 조금 흐트러진 곳에
	_target = center + Vector3(_rng.randf_range(-0.25, 0.25), 0.04, _rng.randf_range(-0.25, 0.25))
	# 물가 흙·잔교에 떨어지지 않게 물 안쪽으로 당기고, 겨울에는 그 자리에 얼음 구멍을 낸다(얼음낚시)
	var pond := get_tree().get_first_node_in_group(&"pond")
	if pond and pond.has_method("cast_spot"):
		_target = pond.call("cast_spot", _target)
	_bobber = _make_bobber()
	add_child(_bobber)
	_bobber.global_position = _start
	_line = MeshInstance3D.new()
	_line.mesh = _line_mesh
	var lm := StandardMaterial3D.new()
	lm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lm.albedo_color = Color(0.95, 0.95, 0.9, 0.85)
	lm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_line.material_override = lm
	_line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_line)
	_build_ui()
	_wait = debug_wait if debug_wait >= 0.0 else _rng.randf_range(WAIT_MIN, WAIT_MAX) * (RAIN_WAIT if World.is_raining() else 1.0)
	Fishing.casts += 1
	AudioDirector.play_sfx("sfx_tool_swing", -4.0, 0.1)


func _process(delta: float) -> void:
	if state == State.DONE:
		return
	_t += delta
	match state:
		State.CAST:
			if _t < CAST_DELAY:
				# 대를 젖혔다 휘두르는 동안 찌는 대 끝에 매달려 따라온다
				_start = player.rod_tip() if is_instance_valid(player) else _start
				_bobber.global_position = _start + Vector3(0, -0.12, 0)
				_draw_line()
				return
			var u := clampf((_t - CAST_DELAY) / CAST_SECONDS, 0.0, 1.0)
			var p := _start.lerp(_target, u)
			p.y += sin(u * PI) * 0.9
			_bobber.global_position = p
			if u >= 1.0:
				EventBus.fx_requested.emit(&"water", water_cell)
				AudioDirector.play_sfx("sfx_splash_small", -8.0, 0.1)
				_set_state(State.WAIT)
		State.WAIT:
			_bobber.global_position = _target + Vector3(0, sin(_t * 3.0) * 0.015, 0)
			if _t >= _wait:
				fish = Fishing.pick(_rng)
				if fish == &"":
					_end(tr("오늘은 물고기가 없나 봐요"))
					return
				_set_state(State.BITE)
				EventBus.fx_requested.emit(&"water", water_cell)
				AudioDirector.play_sfx("sfx_splash_small", -2.0, 0.15)
				Platform.buzz(0.8, 60)  # 입질은 화면을 안 보고 있어도 손으로 안다
		State.BITE:
			# 쑥 잠겼다가 떨린다
			_bobber.global_position = _target + Vector3(0, -0.07 + sin(_t * 40.0) * 0.012, 0)
			if _t >= BITE_SECONDS:
				_end(tr("찌가 들어갈 때 바로 눌러요. 물고기가 달아났어요"))
		State.REEL:
			_marker += _dir * delta / _sweep
			if _marker >= 1.0:
				_marker = 1.0
				_dir = -1.0
			elif _marker <= 0.0:
				_marker = 0.0
				_dir = 1.0
			_bobber.global_position = _target + Vector3(sin(_t * 9.0) * 0.05, -0.04, cos(_t * 7.0) * 0.05)
			if _t >= REEL_SECONDS:
				_end(tr("물고기가 줄을 끊고 달아났어요"))
	if is_instance_valid(player):
		match state:
			State.WAIT:
				player.rod_bend(sin(_t * 3.0) * 0.04)
			State.BITE:
				player.rod_bend(0.75 + sin(_t * 40.0) * 0.15)
			State.REEL:
				player.rod_bend(0.4 + sin(_t * 9.0) * 0.2)
	_draw_line()
	if _panel:
		_panel.queue_redraw()


## 사용·행동 버튼
func press() -> void:
	match state:
		State.CAST:
			pass
		State.WAIT:
			_end(tr("아직 입질이 없었어요. 줄을 감았어요"))
		State.BITE:
			var h := Fishing.hardness(fish)
			var w := lerpf(ZONE_EASY, ZONE_HARD, h)
			var c := _rng.randf_range(w * 0.5 + 0.05, 1.0 - w * 0.5 - 0.05)
			_zone = Vector2(c - w * 0.5, c + w * 0.5)
			_sweep = lerpf(SWEEP_EASY, SWEEP_HARD, h)
			_marker = 0.0
			_dir = 1.0
			_set_state(State.REEL)
			AudioDirector.play_ui("ui_click")
		State.REEL:
			if _marker >= _zone.x and _marker <= _zone.y:
				_catch()
			else:
				_end(tr("아깝게 놓쳤어요"))


## 움직이거나 다른 일을 하면 줄을 감고 끝낸다.
func cancel(text: String = "") -> void:
	if state != State.DONE:
		_end(text)


func is_reeling() -> bool:
	return state == State.REEL


func zone() -> Vector2:
	return _zone


func marker() -> float:
	return _marker


func _catch() -> void:
	var cm := Fishing.size_of(fish, _rng)
	var it := ItemDB.item(fish)
	var name := tr(it.display_name) if it else String(fish)
	if Inventory.add_item(fish, 1) > 0:
		_end(tr("가방이 가득해서 %s을(를) 놓아 줬어요") % name)
		return
	var first := Fishing.count_of(fish) == 0
	var best := Fishing.record(fish, cm)
	var text := tr("%s을(를) 낚았어요! %dcm") % [name, cm]
	if first:
		text += " · " + tr("처음 낚은 물고기!")
	elif best:
		text += " · " + tr("가장 큰 기록!")
	if Fishing.left_today() == 0:
		text += " · " + tr("오늘 연못은 이제 조용해요")
	if it and is_instance_valid(player):
		player.pop_item(it.icon)
	AudioDirector.play_sfx("sfx_harvest_pop")
	Platform.buzz(0.5, 40)
	AudioDirector.play_ui("ui_quest_done" if (first or fish == &"golden_carp") else "ui_coins")
	_end(text, fish)


func _end(text: String, got: StringName = &"") -> void:
	state = State.DONE
	if text != "":
		EventBus.toast.emit(text)
	if _layer:
		_layer.queue_free()
	finished.emit(got)
	queue_free()


func _set_state(s: State) -> void:
	state = s
	_t = 0.0
	if _label:
		_label.text = {
			State.WAIT: tr("찌를 지켜보세요…"),
			State.BITE: tr("입질! 지금 누르세요"),
			State.REEL: tr("초록 칸에 올 때 누르세요"),
		}.get(s, "")
	if _panel:
		_panel.visible = s != State.CAST


func _draw_line() -> void:
	_line_mesh.clear_surfaces()
	var a := player.rod_tip() if is_instance_valid(player) else _start
	var b := _bobber.global_position + Vector3(0, 0.05, 0)
	_line_mesh.surface_begin(Mesh.PRIMITIVE_LINES)
	# 처진 줄: 몇 마디로 나눠 가운데를 조금 늘어뜨린다
	var prev := a
	for i in range(1, 9):
		var u := i / 8.0
		var p := a.lerp(b, u)
		p.y -= sin(u * PI) * (0.25 if state == State.WAIT else 0.06)
		_line_mesh.surface_add_vertex(to_local(prev))
		_line_mesh.surface_add_vertex(to_local(p))
		prev = p
	_line_mesh.surface_end()


func _make_bobber() -> Node3D:
	var root := Node3D.new()
	var red := StandardMaterial3D.new()
	red.albedo_color = Color(0.85, 0.22, 0.17)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.96, 0.95, 0.9)
	var top := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	top.mesh = sm
	top.material_override = red
	top.position.y = 0.04
	root.add_child(top)
	var bottom := MeshInstance3D.new()
	var sm2 := SphereMesh.new()
	sm2.radius = 0.07
	sm2.height = 0.1
	bottom.mesh = sm2
	bottom.material_override = white
	bottom.position.y = -0.01
	root.add_child(bottom)
	return root


## 화면 아래쪽(핫바 위) 작은 종이 띠: 안내 글 + 감기 막대
func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 40
	add_child(_layer)
	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.visible = false
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_panel)
	_label = Look.hand("", Look.SIZE_L)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_panel.add_child(_label)
	_panel.draw.connect(_draw_ui)


func _draw_ui() -> void:
	var view := _panel.get_viewport_rect().size
	var w := minf(360.0, view.x - 60.0)
	var h := 26.0
	var y := view.y * (0.56 if Platform.is_portrait() else 0.64)
	var x := (view.x - w) * 0.5
	var box := Rect2(x - 18, y - 46, w + 36, h + 64 if state == State.REEL else 44)
	_panel.draw_rect(box, Look.KRAFT_LIGHT)
	_panel.draw_rect(box, Look.INK, false, 2.0)
	_label.position = Vector2(box.position.x, box.position.y + 6)
	_label.size = Vector2(box.size.x, 30)
	if state != State.REEL:
		return
	var bar := Rect2(x, y, w, h)
	_panel.draw_rect(bar, Look.PAGE)
	_panel.draw_rect(Rect2(x + w * _zone.x, y, w * (_zone.y - _zone.x), h), Color(Look.SPROUT, 0.85))
	_panel.draw_rect(bar, Look.INK, false, 2.0)
	var mx := x + w * _marker
	_panel.draw_rect(Rect2(mx - 3, y - 6, 6, h + 12), Look.SEAL)
