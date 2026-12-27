class_name FestivalGame
extends Node3D
## 축제 놀거리 한 판. 솔에게 "놀거리"를 고르면 Npc 가 만들고, 끝나면 점수(0~1)를 돌려주고 사라진다. 보상은 Festivals.play_host 가 준다.
##   꽃 축제    dance  분수를 둘러싸고 다 함께 도는 춤. 북소리(줄 위의 점)가 동그라미에 올 때 누른다.
##   수박 잔치  spit   수박씨 멀리 뱉기. 누르고 있으면 숨이 차오르고, 초록 칸에서 떼면 멀리 간다. 세 번 중 가장 먼 것.
##   품평회     show   작물을 들어 보이는 순간을 고른다. 심사위원 셋이 차례로 점수를 든다.
##   별빛 축제  wish   누를 때마다 소원 등이 하나씩 하늘로 떠오른다. 점수는 없다(늘 1).
## 사용·행동 버튼(터치·마우스 포함)이 모두 "누르기"다. 아무것도 누르지 않아도 정해진 시간이 지나면 끝난다.
## 하는 동안 주민은 자리에 불러 모으고(Npc.stand_at·perform), 끝나면 일과로 돌려보낸다.

signal finished(score: float)

## 분수 남쪽 마당(혼례도 여기서 한다)
const STAGE := Vector3(0.0, 0.0, 4.4)

var festival: StringName
var player: Player
## 품평회에 낼 작물, 잔치에 보탤 작물
var item: ItemData

var _npcs: Array[Npc] = []
var _rig: Node3D
var _layer: CanvasLayer
var _panel: Control
var _label: Label
var _t := 0.0
## 지금 도는 놀이의 그리기·처리 함수(없으면 아무것도 안 함)
var _tick := Callable()
var _draw_bar := Callable()
## 아래 띠에서 막대가 차지할 높이(0이면 글만)
var _bar_height := 0.0
var _pressed := false
var _grace := 0.35
var _note := ""
var _note_t := 0.0
var _note_color := Look.INK
var _rng := RandomNumberGenerator.new()


static func begin(p: Player, id: StringName, held: ItemData = null) -> FestivalGame:
	var g := FestivalGame.new()
	g.name = "FestivalGame"
	g.festival = id
	g.player = p
	g.item = held
	p.playing = g
	p.get_parent().add_child(g)
	return g


func _ready() -> void:
	_rng.randomize()
	process_mode = Node.PROCESS_MODE_PAUSABLE
	_rig = player.get_parent().get_node_or_null("CameraRig")
	var folk := player.get_parent().get_node_or_null("Npcs")
	if folk:
		for n in folk.get_children():
			if n is Npc:
				_npcs.append(n)
	_build_ui()
	EventBus.prompt_changed.emit("")
	EventBus.stage_changed.emit(true)
	_run.call_deferred()


func _run() -> void:
	var score := 1.0
	match festival:
		&"flower":
			score = await _dance()
		&"melon":
			score = await _spit()
		&"harvest":
			score = await _show_crop()
		_:
			await _wish()
	_tick = Callable()
	_draw_bar = Callable()
	_layer.visible = false
	for n in _npcs:
		n.resume_day()
	# 솔 앞에 다시 선다(이어서 솔이 결과를 말한다).
	_place_player(STAGE + Vector3(0.4, 0, -0.5), Vector3.FORWARD)
	if _rig:
		_rig.call("release")
	player.stage_speed = 0.0
	player.stage_hop = 0.0
	player.playing = null
	EventBus.stage_changed.emit(false)
	finished.emit(score)
	queue_free()


## 장소를 떠나거나 첫 화면으로 가면 놀이도 함께 사라진다.
func _exit_tree() -> void:
	if is_instance_valid(player) and player.playing == self:
		player.playing = null


func press() -> void:
	# 솔의 설명을 넘긴 누름이 첫 누름으로 세어지지 않게 잠깐은 받지 않는다.
	if _grace <= 0.0:
		_pressed = true


func _process(delta: float) -> void:
	_t += delta
	_grace = maxf(_grace - delta, 0.0)
	_note_t = maxf(_note_t - delta, 0.0)
	if _tick.is_valid():
		_tick.call(delta)
	_pressed = false
	_panel.queue_redraw()


# ---------------------------------------------------------------- 꽃 축제: 다 함께 춤추기

const RING := 2.65
## 해마다 장단이 바뀌고 조금씩 빨라진다(셋째 해부터는 둘째·셋째 장단을 번갈아).
const BEATS := [0.62, 0.58, 0.55]
const COUNT_IN := 4
## 눌러야 하는 박(들어가는 네 박 뒤부터 센다). 처음은 두 박에 한 번, 뒤로 갈수록 촘촘하다.
const DANCES := [
	[0, 2, 4, 6, 8, 9, 10, 12, 14, 15, 16, 18, 20, 21, 22, 23, 24],
	[0, 2, 3, 4, 6, 7, 8, 11, 12, 14, 15, 16, 19, 20, 22, 23, 24, 26, 27, 28],
	[0, 1, 2, 4, 5, 6, 9, 10, 12, 13, 15, 16, 17, 20, 21, 23, 24, 25, 27, 28, 29, 30],
]
const PERFECT := 0.11
const GOOD := 0.2
const LATE := 0.3
const LANE_SPEED := 190.0

var _notes: Array = DANCES[0]
var _beat: float = BEATS[0]
var _judged := {}  # 박 → 점수
var _combo := 0
var _hop := 0.0


func _dance() -> float:
	var k := dance_of(GameClock.year)
	_notes = DANCES[k]
	_beat = BEATS[k]
	var total := (COUNT_IN + int(_notes[-1]) + 2) * _beat
	_t = 0.0
	_judged.clear()
	if _rig:
		_rig.call("look_at_point", Vector3(0, 0, 0.9 if Platform.is_portrait() else 0.6), RING * 2.0 + 1.4)
	_label.text = tr("북소리가 동그라미에 올 때 누르세요")
	_bar_height = 58.0
	_draw_bar = _draw_lane
	_tick = _dance_tick
	await _until(func() -> bool: return _t >= total)
	var sum := 0.0
	for v: float in _judged.values():
		sum += v
	return sum / _notes.size()


## 그해의 장단 번호: 1, 2, 3년차가 다르고 그 뒤로는 2·3년차 장단이 번갈아 나온다.
static func dance_of(year: int) -> int:
	return year - 1 if year <= 3 else 1 + (year % 2)


func _dance_tick(delta: float) -> void:
	var beat := _t / _beat
	var before := (_t - delta) / _beat
	if floori(beat) != floori(before):
		# 네 박마다 "덩", 사이는 "딱"
		var b := floori(beat)
		AudioDirector.play_sfx("sfx_drum_deong" if b % 2 == 0 else "sfx_drum_tak", -2.0 if b % 4 == 0 else -7.0, 0.02)
	for n: int in _notes:
		if not _judged.has(n) and _t - _note_time(n) > LATE:
			_judged[n] = 0.0
			_combo = 0
	if _pressed:
		_judge()
	# 노래 가운데에서 도는 쪽을 바꾼다.
	var half := (COUNT_IN + int(_notes[-1]) * 0.5) * _beat
	var turn := 0.46 * (_t if _t < half else 2.0 * half - _t)
	var dir := 1.0 if _t < half else -1.0
	_hop = maxf(_hop - delta * 1.6, 0.0)
	var bounce := absf(sin(PI * beat)) * (0.05 + _hop)
	var n := _npcs.size() + 1
	for i in n:
		var a := PI * 0.5 + TAU * i / n + turn
		var pos := Vector3(cos(a), 0, sin(a)) * RING
		# 도는 쪽을 보면서 몸은 조금 안쪽으로
		var face := (Vector3(-sin(a), 0, cos(a)) * dir - pos.normalized() * 0.45).normalized()
		if i == 0:
			_place_player(pos, face, bounce)
			player.stage_speed = RING * 0.46
		else:
			_npcs[i - 1].perform(pos, face, RING * 0.46, bounce)


func _note_time(n: int) -> float:
	return (COUNT_IN + n) * _beat


func _judge() -> void:
	var best := -1
	var gap := LATE
	for n: int in _notes:
		var d := absf(_t - _note_time(n))
		if not _judged.has(n) and d <= gap:
			gap = d
			best = n
	if best < 0:
		return
	AudioDirector.play_sfx("sfx_drum_tak", 0.0, 0.02)
	if gap <= GOOD:
		_judged[best] = 1.0 if gap <= PERFECT else 0.7
		_combo += 1
		_hop = 0.22 if gap <= PERFECT else 0.12
		Platform.buzz(0.5, 20)
		_say(tr("딱!") if gap <= PERFECT else tr("좋아요"), Look.SPROUT)
		if _combo > 0 and _combo % 5 == 0:
			AudioDirector.play_sfx("vo_npc_yay", -4.0)
	else:
		_judged[best] = 0.3
		_combo = 0
		_say(tr("조금 빨랐어요") if _t < _note_time(best) else tr("조금 늦었어요"), Look.INK_SOFT)


func _draw_lane(box: Rect2) -> void:
	var y := box.position.y + box.size.y * 0.5
	var hit := box.position.x + 56.0
	_panel.draw_line(Vector2(box.position.x + 14, y), Vector2(box.end.x - 14, y), Color(Look.INK, 0.35), 2.0)
	_panel.draw_circle(Vector2(hit, y), 22.0, Look.PAGE)
	_panel.draw_arc(Vector2(hit, y), 22.0, 0.0, TAU, 40, Look.INK, 2.5, true)
	for n: int in _notes:
		var x := hit + (_note_time(n) - _t) * LANE_SPEED
		if _judged.has(n) or x > box.end.x - 18.0 or x < box.position.x + 14.0:
			continue
		_panel.draw_circle(Vector2(x, y), 13.0, Look.SEAL)
		_panel.draw_arc(Vector2(x, y), 13.0, 0.0, TAU, 28, Look.INK, 2.0, true)


# ---------------------------------------------------------------- 수박 잔치: 수박씨 멀리 뱉기

const TRIES := 3
const LANE_FROM := Vector3(-4.2, 0.0, 4.6)
const BREATH_SECONDS := 1.15
const SWEET := Vector2(0.80, 0.93)
## 먼저 뱉은 이웃들의 기록(m)
const RIVALS := {&"hanul": 3.6, &"dodam": 5.1, &"bau": 6.7}
## 이웃들도 해마다 연습해 온다(한 해 +0.35m, 세 해까지)
const RIVAL_GROW := 0.35
const TRY_SECONDS := 9.0

var _fill := 0.0
var _holding := false
var _spat := false


static func rival(id: StringName, year: int) -> float:
	return float(RIVALS[id]) + clampi(year - 1, 0, 3) * RIVAL_GROW


func _spit() -> float:
	_line_up()
	_lane_marks()
	for id: StringName in RIVALS:
		var far := rival(id, GameClock.year)
		_flag(LANE_FROM.x + far, "%s %.1fm" % [tr(Relationships.npc(id).display_name), far], Look.KRAFT_DARK)
	_place_player(LANE_FROM, Vector3.RIGHT)
	var best := 0.0
	for k in TRIES:
		if _rig:
			_rig.call("look_at_point", LANE_FROM + Vector3(4.2 if Platform.is_portrait() else 3.4, 0, -0.6), 10.4)
		_label.text = tr("누르고 있다가 초록 칸에서 떼세요 (%d/%d)") % [k + 1, TRIES]
		_bar_height = 30.0
		_draw_bar = _draw_breath
		_fill = 0.0
		_holding = false
		_t = 0.0
		_tick = _spit_tick
		_spat = false
		await _until(func() -> bool: return _spat or _t >= TRY_SECONDS)
		_tick = Callable()
		var off := 0.0
		if _fill < SWEET.x:
			off = SWEET.x - _fill
		elif _fill > SWEET.y:
			off = (_fill - SWEET.y) * 2.2
		var reach := maxf(1.2, 8.2 - off * 9.0 + _rng.randf_range(-0.25, 0.45))
		await _fly_seed(reach)
		var record := reach > best
		best = maxf(best, reach)
		_say("%.1fm" % reach, Look.SPROUT if record else Look.INK)
		if record:
			AudioDirector.play_sfx("vo_npc_yay" if reach > rival(&"bau", GameClock.year) else "vo_npc_oh", -3.0)
			_cheer()
		_flag(LANE_FROM.x + reach, "%.1fm" % reach, Look.SEAL)
		await _wait(1.1)
	var ahead := RIVALS.keys().filter(func(id: StringName) -> bool: return rival(id, GameClock.year) >= best).size()
	return [1.0, 0.7, 0.4, 0.2][ahead]


func _spit_tick(delta: float) -> void:
	if _pressed and not _holding:
		_holding = true
		_t = 0.0
	if not _holding:
		return
	# 숨이 찼다가 다시 빠진다(늦게 떼도 다음 번에 맞출 수 있게).
	var u := fmod(_t / BREATH_SECONDS, 2.0)
	_fill = u if u <= 1.0 else 2.0 - u
	# 누르자마자 뗀 것(톡 치기)은 치지 않고, 누르고 있는 것으로 이어 본다.
	if _t > 0.12 and not _is_held():
		_spat = true


func _fly_seed(reach: float) -> void:
	AudioDirector.play_sfx("sfx_spit", 0.0, 0.08)
	Platform.buzz(0.4, 18)
	var seed := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 0.06
	m.height = 0.16
	m.radial_segments = 8
	m.rings = 4
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color("#2B2320")
	m.material = mat
	seed.mesh = m
	seed.rotation_degrees.z = 90.0
	add_child(seed)
	var from := LANE_FROM + Vector3(0.35, 1.35, 0)
	var seconds := 0.45 + reach * 0.09
	var start := _t
	while _t - start < seconds:
		var u := (_t - start) / seconds
		seed.global_position = Vector3(from.x + (reach - 0.35) * u, lerpf(from.y, 0.05, u * u) + sin(u * PI) * reach * 0.11, from.z)
		if _rig and reach > 4.0 and not Platform.is_portrait():
			_rig.call("look_at_point", Vector3(minf(seed.global_position.x, 2.4), 0, from.z - 0.6))
		await get_tree().process_frame
		if not is_inside_tree():
			return
	seed.global_position = Vector3(LANE_FROM.x + reach, 0.04, from.z)
	AudioDirector.play_sfx("sfx_drum_tak", -6.0)


func _draw_breath(box: Rect2) -> void:
	var bar := box.grow_individual(-18, -2, -18, -2)
	_panel.draw_rect(bar, Look.PAGE)
	_panel.draw_rect(Rect2(bar.position.x + bar.size.x * SWEET.x, bar.position.y, bar.size.x * (SWEET.y - SWEET.x), bar.size.y), Color(Look.SPROUT, 0.55))
	_panel.draw_rect(Rect2(bar.position, Vector2(bar.size.x * _fill, bar.size.y)), Color(Look.SEAL, 0.85))
	_panel.draw_rect(bar, Look.INK, false, 2.0)


## 뱉는 자리 앞 땅에 2m 마다 흰 금과 글
func _lane_marks() -> void:
	for k in range(0, 5):
		var line := MeshInstance3D.new()
		var q := PlaneMesh.new()
		q.size = Vector2(0.06, 1.3)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color(1, 1, 0.94, 0.85)
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		q.material = mat
		line.mesh = q
		line.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		line.position = LANE_FROM + Vector3(k * 2.0, 0.04, 0)
		add_child(line)
		if k > 0:
			_text3d("%dm" % (k * 2), LANE_FROM + Vector3(k * 2.0, 0.05, 1.0), 0.32, Color(1, 1, 0.94))


## 떨어진 자리에 꽂는 작은 깃발과 이름
func _flag(x: float, text: String, color: Color) -> void:
	var pole := MeshInstance3D.new()
	var c := CylinderMesh.new()
	c.top_radius = 0.02
	c.bottom_radius = 0.02
	c.height = 0.7
	var mat := StandardMaterial3D.new()
	mat.albedo_color = color
	c.material = mat
	pole.mesh = c
	pole.position = Vector3(x, 0.35, LANE_FROM.z - 0.55)
	add_child(pole)
	_text3d(text, Vector3(x, 0.95, LANE_FROM.z - 0.55), 0.3, Color.WHITE)


# ---------------------------------------------------------------- 수확 품평회: 작물 선보이기

## 심사위원은 해마다 바뀐다(솔은 진행을 맡아 늘 한자리)
const JUDGES := [[&"yunseul", &"sol", &"bau"], [&"hanul", &"sol", &"mira"], [&"dodam", &"sol", &"yunseul"]]
const SHOW_ZONES := [0.34, 0.25, 0.17]
const SHOW_SWEEPS := [1.5, 1.2, 0.95]
## 두 번째 해부터는 초록 칸이 조금 좁고 바늘이 조금 빠르다.
const SHOW_LATER := 0.9
const SHOW_SECONDS := 7.0
const HELD_HEIGHT := 2.25

var _marker := 0.0
var _dir := 1.0
var _zone := Vector2(0.4, 0.6)
var _sweep := 1.4
var _chosen := false


func _show_crop() -> float:
	var judges: Array = JUDGES[(GameClock.year - 1) % JUDGES.size()]
	var later := SHOW_LATER if GameClock.year >= 2 else 1.0
	# 심사위원 셋은 북쪽에 나란히, 나머지는 옆에서 본다.
	var side := 0
	for n in _npcs:
		var j := judges.find(n.data.id)
		if j >= 0:
			n.stand_at(STAGE + Vector3((j - 1) * 1.5, 0, -1.5), Vector3.BACK)
		else:
			var s := -1.0 if side % 2 == 0 else 1.0
			n.stand_at(STAGE + Vector3(s * 3.4, 0, -0.3 + side * 0.35), Vector3(-s, 0, 0.1))
			side += 1
	_place_player(STAGE + Vector3(0, 0, 0.9), Vector3.FORWARD)
	if _rig:
		_rig.call("look_at_point", STAGE + Vector3(0, 0, -0.4), 7.8)
	var crop := _crop_in_hands()
	var sum := 0.0
	for k in judges.size():
		var judge := _npc(judges[k])
		_label.text = tr("초록 칸에 올 때 %s에게 작물을 들어 보이세요 (%d/%d)") % [tr(Relationships.npc(judges[k]).display_name), k + 1, judges.size()]
		var w: float = SHOW_ZONES[k] * later
		var c := _rng.randf_range(w * 0.5 + 0.12, 0.88 - w * 0.5)
		_zone = Vector2(c - w * 0.5, c + w * 0.5)
		_sweep = SHOW_SWEEPS[k] * later
		_marker = 0.0
		_dir = 1.0
		_bar_height = 30.0
		_draw_bar = _draw_sweep
		_t = 0.0
		_chosen = false
		_tick = _show_tick
		await _until(func() -> bool: return _chosen or _t >= SHOW_SECONDS)
		_tick = Callable()
		var points := judge_points(_marker, _zone) if _chosen else 4
		sum += points
		if crop:
			var tw := crop.create_tween()
			tw.tween_property(crop, "position:y", HELD_HEIGHT + 0.5, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
			tw.tween_property(crop, "position:y", HELD_HEIGHT, 0.3)
		AudioDirector.play_sfx("sfx_drum_deong" if points >= 8 else "sfx_drum_tak", -2.0)
		Platform.buzz(0.5, 24)
		await _wait(0.45)
		if judge:
			_card(judge.global_position, points)
			judge.hop(0.25 if points >= 9 else 0.12)
		AudioDirector.play_voice("vo_npc_yay" if points >= 9 else ("vo_npc_oh" if points >= 7 else "vo_npc_hmm"), judge.data if judge else null)
		_say(tr("%d점") % points, Look.SPROUT if points >= 8 else Look.INK)
		await _wait(0.95)
	return sum / (10.0 * judges.size())


## 표시가 멈춘 자리로 심사 점수(4~10). 초록 칸 가운데 10, 안쪽 9, 가장자리 8, 밖은 멀수록 낮다.
static func judge_points(marker: float, zone: Vector2) -> int:
	var half := (zone.y - zone.x) * 0.5
	var off := absf(marker - (zone.x + half))
	if off <= half * 0.35:
		return 10
	if off <= half * 0.7:
		return 9
	if off <= half:
		return 8
	return clampi(7 - floori((off - half) / 0.12), 4, 7)


func _show_tick(delta: float) -> void:
	_marker += _dir * delta / _sweep
	if _marker >= 1.0:
		_marker = 1.0
		_dir = -1.0
	elif _marker <= 0.0:
		_marker = 0.0
		_dir = 1.0
	if _pressed and _t > 0.25:
		_chosen = true


func _draw_sweep(box: Rect2) -> void:
	var bar := box.grow_individual(-18, -2, -18, -2)
	_panel.draw_rect(bar, Look.PAGE)
	_panel.draw_rect(Rect2(bar.position.x + bar.size.x * _zone.x, bar.position.y, bar.size.x * (_zone.y - _zone.x), bar.size.y), Color(Look.SPROUT, 0.6))
	_panel.draw_rect(bar, Look.INK, false, 2.0)
	_panel.draw_rect(Rect2(bar.position.x + bar.size.x * _marker - 3, bar.position.y - 5, 6, bar.size.y + 10), Look.SEAL)


## 낼 작물을 머리 위에 띄운다(가방 그림).
func _crop_in_hands() -> Node3D:
	if item == null:
		return null
	var root := Node3D.new()
	if item.icon:
		var s := Sprite3D.new()
		s.texture = item.icon
		s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		s.pixel_size = 0.75 / maxf(item.icon.get_width(), 1.0)
		root.add_child(s)
	player.add_child(root)
	root.position = Vector3(0, HELD_HEIGHT, 0)
	tree_exiting.connect(root.queue_free)
	return root


## 심사위원 머리 위 점수판
func _card(at: Vector3, points: int) -> void:
	var l := _text3d(str(points), at + Vector3(0, 2.2, 0), 0.75, Color("#FFF6DC"))
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.scale = Vector3.ONE * 0.2
	var tw := l.create_tween()
	tw.tween_property(l, "scale", Vector3.ONE, 0.25).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# ---------------------------------------------------------------- 별빛 축제: 소원 등 띄우기

const LANTERNS := 46
const PLAYER_LANTERNS := 14
const WISH_SECONDS := 17.0
const LANTERN_SOUNDS := ["sfx_lantern_a", "sfx_lantern_b", "sfx_lantern_c"]

## 등마다 [태어난 시각, 떠난 자리, 옆으로 흐르는 정도, 빠르기]
var _lanterns: Array[Array] = []
var _mine := 0
var _paper: MultiMesh
var _halo: MultiMesh


func _wish() -> void:
	_line_up()
	_place_player(STAGE, Vector3.FORWARD)
	for n in _npcs:
		n.stand_at(n.global_position, Vector3.FORWARD)
	_lantern_meshes()
	_sky_stars()
	if _rig:
		_rig.call("look_up_from", STAGE + Vector3(0, 0, -1.5))
	_label.text = tr("누를 때마다 소원 등이 하나씩 떠올라요")
	_bar_height = 0.0
	_t = 0.0
	_tick = _wish_tick
	await _until(func() -> bool: return _t >= WISH_SECONDS)


func _wish_tick(_delta: float) -> void:
	# 이웃들의 등은 저절로 떠오른다. 처음엔 드문드문, 갈수록 많이.
	var wanted := int(pow(clampf(_t / (WISH_SECONDS - 5.0), 0.0, 1.0), 1.4) * (LANTERNS - PLAYER_LANTERNS))
	if _lanterns.size() - _mine < wanted and not _npcs.is_empty():
		var who: Npc = _npcs[_rng.randi() % _npcs.size()]
		_release(who.global_position + Vector3(_rng.randf_range(-0.3, 0.3), 1.6, -0.3))
	if _pressed and _mine < PLAYER_LANTERNS:
		_mine += 1
		_release(player.global_position + Vector3(_rng.randf_range(-0.25, 0.25), 1.7, -0.4))
		AudioDirector.play_sfx(LANTERN_SOUNDS[(_mine * 2) % LANTERN_SOUNDS.size()], -2.0, 0.0)
		Platform.buzz(0.25, 30)
		if _mine == PLAYER_LANTERNS:
			_label.text = tr("모두의 소원이 하늘로 올라가요")
	for i in _lanterns.size():
		var l: Array = _lanterns[i]
		var age: float = _t - float(l[0])
		var pos: Vector3 = l[1]
		pos.y += age * float(l[3]) + age * age * 0.02
		pos.x += sin(age * 0.7 + float(l[2]) * 9.0) * 0.18 + age * float(l[2]) * 0.22
		pos.z -= age * 0.42
		var tilt := Basis.from_euler(Vector3(sin(age * 1.1) * 0.08, age * 0.2, cos(age * 0.9 + i) * 0.08))
		var grow := minf(age / 0.4, 1.0)
		_paper.set_instance_transform(i, Transform3D(tilt.scaled(Vector3.ONE * grow), pos))
		_halo.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * grow * (0.92 + 0.08 * sin(age * 7.0 + i))), pos))
	_paper.visible_instance_count = _lanterns.size()
	_halo.visible_instance_count = _lanterns.size()


func _release(from: Vector3) -> void:
	if _lanterns.size() < LANTERNS:
		_lanterns.append([_t, from, _rng.randf_range(-1.0, 1.0), _rng.randf_range(0.55, 0.8)])


## 한지 등: 위가 넓은 네모 통. 등 전체를 두 번에(종이 + 빛무리) 그린다.
func _lantern_meshes() -> void:
	var body := CylinderMesh.new()
	body.top_radius = 0.2
	body.bottom_radius = 0.14
	body.height = 0.42
	body.radial_segments = 6
	body.rings = 1
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.72, 0.36)
	body.material = mat
	_paper = _multi(body)
	var quad := QuadMesh.new()
	quad.size = Vector2(1.7, 1.7)
	var glow := LampGlow.pool_material().duplicate() as StandardMaterial3D
	glow.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	glow.albedo_color = Color(1.0, 0.6, 0.26, 0.55)
	quad.material = glow
	_halo = _multi(quad)


func _multi(mesh: Mesh) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = LANTERNS
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-20, -1, -30), Vector3(40, 40, 50))
	add_child(mi)
	return mm


## 올려다보는 하늘에 별을 뿌린다(평소 시점에서는 하늘이 보이지 않아 놀이 동안만 만든다).
func _sky_stars() -> void:
	var quad := QuadMesh.new()
	quad.size = Vector2(0.34, 0.34)
	var mat := LampGlow.pool_material().duplicate() as StandardMaterial3D
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mat.billboard_keep_scale = true
	mat.albedo_color = Color(0.86, 0.92, 1.0, 1.0)
	mat.disable_fog = true
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = quad
	mm.instance_count = 220
	for i in mm.instance_count:
		var a := _rng.randf_range(-1.1, 1.1)
		var e := _rng.randf_range(0.12, 1.1)
		var dir := Vector3(sin(a) * cos(e), sin(e), -cos(a) * cos(e))
		var s := _rng.randf_range(0.5, 1.0) if i % 9 else _rng.randf_range(1.3, 1.9)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3.ONE * s), dir * 46.0))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 70, 120))
	mi.position = STAGE
	add_child(mi)


# ---------------------------------------------------------------- 도우미

## 이웃들이 무대 뒤쪽에 반원으로 선다(카메라는 남쪽에서 본다).
func _line_up() -> void:
	for i in _npcs.size():
		var u := (i + 0.5) / _npcs.size()
		var x := lerpf(-4.0, 4.0, u)
		var pos := STAGE + Vector3(x, 0, -1.25 - 0.45 * (1.0 - absf(x) / 4.0))
		_npcs[i].stand_at(pos, Vector3(-x * 0.1, 0, 1.0))


func _cheer() -> void:
	for n in _npcs:
		n.hop(_rng.randf_range(0.15, 0.3))


func _npc(id: StringName) -> Npc:
	for n in _npcs:
		if n.data.id == id:
			return n
	return null


func _place_player(pos: Vector3, face: Vector3, hop: float = 0.0) -> void:
	player.global_position = Vector3(pos.x, player.global_position.y, pos.z)
	player.velocity = Vector3.ZERO
	player.stage_hop = hop
	player.turn_to(face)


func _is_held() -> bool:
	return Input.is_action_pressed(&"use_tool") or Input.is_action_pressed(&"interact") \
		or (not Platform.is_touch and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT))


func _wait(seconds: float) -> void:
	await get_tree().create_timer(seconds, false).timeout


func _until(done: Callable) -> void:
	while not done.call():
		await get_tree().process_frame


## 막대 위에 잠깐 뜨는 한마디
func _say(text: String, color: Color) -> void:
	_note = text
	_note_t = 0.7
	_note_color = color


func _text3d(text: String, pos: Vector3, size: float, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font = Look.hand_font(64)
	l.font_size = 64
	l.pixel_size = size / 64.0
	l.modulate = color
	l.outline_modulate = Color(0.2, 0.14, 0.1)
	l.outline_size = 16
	l.rotation_degrees.x = -50.0
	l.position = pos
	add_child(l)
	return l


## 화면 아래쪽(핫바 위) 종이 띠: 안내 글 + 막대
func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 40
	add_child(_layer)
	_panel = Control.new()
	_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel.set_anchors_preset(Control.PRESET_FULL_RECT)
	_layer.add_child(_panel)
	_label = Look.hand("", Look.SIZE_L)
	_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_panel.add_child(_label)
	_panel.draw.connect(_draw_ui)


func _draw_ui() -> void:
	var view := _panel.get_viewport_rect().size
	var w := minf(520.0, view.x - 40.0)
	_label.size = Vector2(w - 24.0, 0)
	var text_h := _label.get_minimum_size().y
	var h := text_h + 20.0 + (_bar_height + 12.0 if _bar_height > 0.0 else 0.0)
	# 가로 화면은 핫바가 비켜난 아래 가장자리, 세로 화면은 터치 버튼 위
	# (별빛 축제는 사람들 뒷모습을 가리지 않게 일력 아래)
	var y := view.y - h - 26.0
	if Platform.is_portrait():
		y = view.y * (0.17 if festival == &"stars" else 0.72) - h * 0.5
	var box := Rect2((view.x - w) * 0.5, y, w, h)
	_panel.draw_rect(Rect2(box.position + Vector2(0, 4), box.size), Color(Look.INK, 0.35))
	_panel.draw_rect(box, Look.KRAFT_LIGHT)
	_panel.draw_rect(box, Look.INK, false, 2.0)
	_label.position = box.position + Vector2(12, 8)
	if _draw_bar.is_valid():
		_draw_bar.call(Rect2(box.position.x, y + text_h + 14.0, w, _bar_height))
	if _note_t > 0.0:
		var font := Look.hand_font(40)
		var size := font.get_string_size(_note, HORIZONTAL_ALIGNMENT_LEFT, -1, 40)
		var rise := (0.7 - _note_t) * 26.0
		var at := Vector2((view.x - size.x) * 0.5, y - 16.0 - rise)
		_panel.draw_string_outline(font, at, _note, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, 10, Color(Look.PAGE, minf(1.0, _note_t * 4.0)))
		_panel.draw_string(font, at, _note, HORIZONTAL_ALIGNMENT_LEFT, -1, 40, Color(_note_color, minf(1.0, _note_t * 4.0)))
