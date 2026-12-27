class_name Npc
extends Interactable
## 마을 사람. NpcData 의 일과대로 표식 사이를 걸어 다니고, 말을 걸거나 선물을 주면 반응한다.
## 물리 엔진으로 걷지 않고 직접 옮긴다(길은 마을 씬이 막힘 없게 만들어 둔다). 분수 같은 둥근 장애물만 돌아간다.
## 플레이어가 몸을 뚫고 지나가지 않도록 AnimatableBody3D 를 하나 붙인다.

const TALK_HOLD := 3.5
const SHOP_OPEN := 9 * 60
const SHOP_CLOSE := 17 * 60
const NOODLE_OPEN := 9 * 60 + 30
const NOODLE_CLOSE := 20 * 60
## 국수 한 그릇: 값, 차는 기력(하루 한 번)
const NOODLE_PRICE := 150
const NOODLE_ENERGY := 60
const GIFT_VOICE := {&"loved": "vo_npc_yay", &"liked": "vo_npc_oh", &"neutral": "vo_npc_hmm", &"disliked": "vo_npc_sigh"}
## 모델 없는 임시 모습의 피부색
const SKIN := Color(0.96, 0.8, 0.66)

var data: NpcData
## 농장에 사는 배우자(Romance)면 true: 축제 일과를 쓰지 않고, 말을 걸면 배우자 대사를 한다.
var at_farm := false
## 일과 표식(Marker3D)들이 들어 있는 노드.
var markers: Node3D
## 피해 갈 둥근 장애물 (x, z, 반지름).
var obstacles: Array[Vector3] = []

var _steps: Array[Dictionary] = []
var _next := 0
var _route: Array[Vector3] = []
var _going_inside := false
var _arrive_facing := Vector3.BACK
## 지금 서 있는 표식 이름(걷는 중이면 빈 값).
var _at: StringName = &""
var _hold := 0.0
var _facing := Vector3.BACK
var _visual: Node3D
var _anim: AnimationPlayer
var _body: AnimatableBody3D
var _walk_t := 0.0
## 축제 놀이에서 시키는 걷는 빠르기(m/s). 0이면 서 있다.
var _stage_speed := 0.0


func _ready() -> void:
	super._ready()
	# 가게 주인은 계산대 너머에 서 있으므로 손 닿는 거리를 넓힌다.
	radius = 1.25 if data.shop_marker != &"" else 0.55
	name = String(data.id)
	_build_visual()
	_build_body()
	EventBus.day_started.connect(func(_d: int) -> void: _plan_day())
	World.weather_changed.connect(func(_w: StringName) -> void: _plan_day())
	_plan_day()


# ---------------------------------------------------------------- 일과

func _plan_day() -> void:
	if at_farm:
		_steps = data.steps(World.is_raining())
	elif Festivals.is_today():
		_steps = Festivals.npc_steps(data)
		if Romance.spouse == data.id:
			_steps[-1]["to"] = &"TownGate"
	elif Romance.spouse == data.id:
		_steps = Romance.town_steps(data, World.is_raining())
	else:
		_steps = _with_pavilion(data.steps(World.is_raining()))
	_sync_to_time(GameClock.minutes)


## 정자(마을 가꾸기)가 생기면 맑은 날 오후에 정자에 들러 쉰다: 주민 → [자리, 오는 때, 떠나는 때]
const PAVILION_VISIT := {
	&"bau": [&"Pavilion", 14 * 60, 15 * 60 + 30],
	&"sol": [&"PavilionB", 14 * 60 + 10, 15 * 60 + 30],
	&"hanul": [&"PavilionB", 16 * 60, 17 * 60],
}


func _with_pavilion(steps: Array[Dictionary]) -> Array[Dictionary]:
	if World.is_raining() or not TownProjects.is_built(&"pavilion") or not PAVILION_VISIT.has(data.id):
		return steps
	var v: Array = PAVILION_VISIT[data.id]
	var start: int = v[1]
	var end: int = v[2]
	var out: Array[Dictionary] = []
	var resume: Dictionary = {}
	for st: Dictionary in steps:
		if int(st["t"]) < start:
			out.append(st)
			resume = st
		elif int(st["t"]) <= end:
			resume = st
	out.append({"t": start, "to": v[0], "inside": false})
	if not resume.is_empty():
		out.append({"t": end, "to": resume["to"], "inside": resume["inside"]})
	for st: Dictionary in steps:
		if int(st["t"]) > end:
			out.append(st)
	return out


## 밤에 들어가 있는 곳. 결혼한 사람은 마을에서는 북쪽 길(농장 쪽)로 오간다.
func _home() -> StringName:
	if not at_farm and Romance.spouse == data.id:
		return &"TownGate"
	return data.home


## 지금 시각에 있어야 할 곳에 바로 세운다(장소에 들어왔을 때, 새 하루, 날씨가 바뀔 때).
func _sync_to_time(now: int) -> void:
	_route.clear()
	_hold = 0.0
	var last := -1
	for i in _steps.size():
		if _steps[i]["t"] <= now:
			last = i
	_next = last + 1
	if last < 0:
		_set_inside(true, _marker(_home()))
		return
	var s: Dictionary = _steps[last]
	var m := _marker(s["to"])
	if s["inside"]:
		_set_inside(true, m)
	else:
		_set_inside(false, m)
		_at = s["to"]
		if m:
			_face_now(m.global_basis.z)


func _process(delta: float) -> void:
	while _next < _steps.size() and GameClock.minutes >= _steps[_next]["t"]:
		_start_step(_steps[_next])
		_next += 1
	if _hold > 0.0:
		_hold -= delta
		_animate(_stage_speed > 0.0, delta, _stage_speed)
		_turn(delta)
		return
	var walking := not _route.is_empty()
	if walking:
		_walk(delta)
	_animate(walking, delta)
	_turn(delta)


func _start_step(s: Dictionary) -> void:
	var m := _marker(s["to"])
	if m == null:
		return
	if not visible:
		# 집(가게) 문에서 나온다.
		_set_inside(false, _marker(_home()))
	_at = &""
	_going_inside = s["inside"]
	_arrive_facing = m.global_basis.z
	_route = _plan_route(global_position, m.global_position)
	set_meta("target", s["to"])


func _walk(delta: float) -> void:
	var target := _route[0]
	var to := target - global_position
	to.y = 0.0
	var step := data.walk_speed * delta
	if to.length() <= step:
		global_position = Vector3(target.x, global_position.y, target.z)
		_route.pop_front()
		if _route.is_empty():
			_arrive()
	else:
		global_position += to.normalized() * step
		_facing = to.normalized()


func _arrive() -> void:
	_at = get_meta("target", &"")
	if _going_inside:
		_set_inside(true, null)
		AudioDirector.play_sfx("sfx_door_close")
	else:
		_facing = _arrive_facing


## a → b 직선이 둥근 장애물을 지나면 옆으로 비켜 가는 점을 하나 넣는다.
func _plan_route(a: Vector3, b: Vector3) -> Array[Vector3]:
	var route: Array[Vector3] = [b]
	var a2 := Vector2(a.x, a.z)
	var b2 := Vector2(b.x, b.z)
	var ab := b2 - a2
	for o in obstacles:
		var c := Vector2(o.x, o.y)
		var r := o.z + 0.45
		var t := clampf((c - a2).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
		var closest := a2 + ab * t
		if closest.distance_to(c) >= r or a2.distance_to(c) < r or b2.distance_to(c) < r:
			continue
		var side := closest - c
		if side.length() < 0.01:
			side = Vector2(-ab.y, ab.x)
		var p := c + side.normalized() * (r + 0.35)
		route.push_front(Vector3(p.x, 0.0, p.y))
	return route


func _set_inside(inside: bool, at: Node3D) -> void:
	visible = not inside
	_body.process_mode = Node.PROCESS_MODE_DISABLED if inside else Node.PROCESS_MODE_INHERIT
	(_body.get_child(0) as CollisionShape3D).disabled = inside
	if at:
		global_position = Vector3(at.global_position.x, 0.0, at.global_position.z)
	if inside:
		_route.clear()
		_at = &""


## 행사(혼례) 때 그 자리에 바로 세우고 일과를 멈춘다(resume_day 로 되돌린다).
func stand_at(pos: Vector3, face: Vector3) -> void:
	_route.clear()
	_set_inside(false, null)
	global_position = Vector3(pos.x, 0.0, pos.z)
	face.y = 0.0
	if face.length() > 0.01:
		_face_now(face.normalized())
	_at = &""
	_hold = 9999.0


## 축제 춤: 놀이가 프레임마다 자리·보는 쪽·뛰는 높이를 정한다(resume_day 로 되돌린다).
func perform(pos: Vector3, face: Vector3, speed: float, height: float) -> void:
	if not visible or not _route.is_empty():
		stand_at(pos, face)
	_hold = 9999.0
	_stage_speed = speed
	global_position = Vector3(pos.x, 0.0, pos.z)
	face.y = 0.0
	if face.length() > 0.01:
		_facing = face.normalized()
	_visual.position.y = height


## 기뻐서 폴짝 뛴다.
func hop(height: float) -> void:
	var tw := create_tween()
	for k in 2:
		tw.tween_property(_visual, "position:y", height, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		tw.tween_property(_visual, "position:y", 0.0, 0.14).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)


func resume_day() -> void:
	_hold = 0.0
	_stage_speed = 0.0
	_visual.position.y = 0.0
	_plan_day()


func _marker(id: StringName) -> Node3D:
	if markers == null or id == &"":
		return null
	var m := markers.get_node_or_null(NodePath(String(id))) as Node3D
	if m == null:
		push_warning("%s: 표식 %s 이 없습니다" % [data.id, id])
	return m


# ---------------------------------------------------------------- 상호작용

func is_at_counter() -> bool:
	# 축제 날에는 가게 대신 차양 아래 노점에서 판다.
	var stall: bool = data.shop_marker != &"" and Festivals.is_on() and _at == Festivals.SPOTS.get(data.id, &"")
	var open_t := NOODLE_OPEN if data.service == &"noodles" else SHOP_OPEN
	var close_t := NOODLE_CLOSE if data.service == &"noodles" else SHOP_CLOSE
	return (
		visible and _route.is_empty() and data.shop_marker != &"" and (_at == data.shop_marker or stall)
		and GameClock.minutes >= open_t and GameClock.minutes < close_t
	)


func get_prompt(_player: Node3D) -> String:
	var held := Inventory.selected_item()
	if held and held.id == Romance.BOUQUET:
		return tr("꽃다발 건네기")
	if held and held.id == Romance.GEESE:
		return tr("나무 기러기 건네기")
	if is_at_counter():
		return tr("가게")
	if _giftable(Inventory.selected_item()) and Relationships.can_gift(data.id):
		return tr("선물하기")
	return tr("대화")


func interact(player: Node3D) -> void:
	_hold = TALK_HOLD
	var to := player.global_position - global_position
	to.y = 0.0
	if to.length() > 0.05:
		_facing = to.normalized()
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	if dialogs == null:
		return
	# 동지 날 솔이 맡긴 팥죽을 건넨다(무엇보다 먼저, 그 자리에서).
	if Relationships.has_met(data.id) and WinterDays.porridge_for(data.id):
		# 인사(talk)는 따로 남겨 둔다: 그날 하트 이야기가 기다리면 다시 말을 걸 때 나온다.
		var before := Relationships.hearts_f(data.id)
		var note := WinterDays.give_porridge(data.id)
		AudioDirector.play_voice("vo_npc_hey", data)
		await dialogs.show_dialogue(data, Dialogue.pick(data.id, "dongji_got"), before)
		AudioDirector.play_ui("ui_quest_done")
		EventBus.toast.emit(note)
		_hold = TALK_HOLD * 0.5
		return
	var item := Inventory.selected_item()
	# 꽃다발·나무 기러기(사귀기·청혼, Romance)
	if item and (item.id == Romance.BOUQUET or item.id == Romance.GEESE) and Relationships.has_met(data.id):
		await _romance(dialogs, item)
		_hold = TALK_HOLD * 0.5
		return
	var can_give := _giftable(item) and Relationships.can_gift(data.id)
	if is_at_counter() and data.service == &"noodles":
		var options := PackedStringArray([tr("국수 한 그릇 (%dG, 기력 +%d)") % [noodle_price(), NOODLE_ENERGY], tr("이야기하기")])
		if can_give:
			options.append(tr("%s 선물하기") % tr(item.display_name))
		var pick: int = await dialogs.choose(data, tr("어서 와요! 잔치국수 말아 드릴까요?"), options)
		match pick:
			0:
				await _noodles(dialogs)
			1:
				await _talk(dialogs)
			2:
				if can_give:
					await _gift(dialogs, item)
		_hold = TALK_HOLD * 0.5
		return
	if is_at_counter():
		var options := PackedStringArray([tr("물건 사기"), tr("이야기하기")])
		if can_give:
			options.append(tr("%s 선물하기") % tr(item.display_name))
		var pick: int = await dialogs.choose(data, tr("어서 와요! 뭐가 필요해요?"), options)
		match pick:
			0:
				EventBus.open_shop.emit()
			1:
				await _talk(dialogs)
			2:
				if can_give:
					await _gift(dialogs, item)
		return
	var story_waiting := Relationships.pending_event(data.id) > 0 and not Relationships.talked_today.has(data.id)
	# 축제 날 솔(진행)에게는 놀거리를 고를 수 있다.
	if data.id == Festivals.HOST and Festivals.is_on() and Relationships.has_met(data.id) and not story_waiting:
		var fest := Festivals.today()
		var options := PackedStringArray([tr("이야기하기"), tr(fest["host"])])
		if can_give:
			options.append(tr("선물하기"))
		var line := tr("%s에 와 줘서 고마워요! 무얼 할래요?") % Festivals.name_of(fest)
		var pick: int = await dialogs.choose(data, line, options)
		match pick:
			0:
				await _talk(dialogs)
			1:
				await _festival_game(dialogs, player as Player)
			2:
				if can_give:
					await _gift(dialogs, item)
		_hold = TALK_HOLD * 0.5
		return
	# 동지(겨울 18일) 솔에게는 팥죽을 얻고 나를 수 있다(WinterDays).
	if data.id == WinterDays.DONGJI_HOST and WinterDays.can_start_dongji() and Relationships.has_met(data.id) and not story_waiting:
		var options := PackedStringArray([tr("이야기하기"), tr("팥죽 얻어먹기")])
		var pick: int = await dialogs.choose(data, tr("동지 팥죽 쑤었어요. 한 그릇 드시고 가요."), options)
		match pick:
			0:
				await _talk(dialogs)
			1:
				if not Relationships.talked_today.has(data.id):
					Relationships.talk(data.id)
				var res := WinterDays.start_dongji()
				for l: String in res["lines"]:
					await dialogs.show_dialogue(data, l)
				if res["toast"] != "":
					AudioDirector.play_ui("ui_quest_done")
					EventBus.toast.emit(res["toast"])
		_hold = TALK_HOLD * 0.5
		return
	# 김장 날(겨울 9일) 솔에게는 김장을 거들 수 있다(WinterDays).
	if data.id == WinterDays.KIMJANG_HOST and WinterDays.can_join_kimjang() and Relationships.has_met(data.id) and not story_waiting:
		var options := PackedStringArray([tr("이야기하기"), tr("김장 거들기")])
		var veg := WinterDays.veg_count()
		var line := tr("오늘 마을 김장해요. 채소 %d개를 보태 주거나, 손만 거들어도 돼요.") % WinterDays.KIMJANG_VEG
		if veg >= WinterDays.KIMJANG_VEG:
			line += "\n" + tr("(가방의 채소 %d개를 보태요)") % WinterDays.KIMJANG_VEG
		var pick: int = await dialogs.choose(data, line, options)
		match pick:
			0:
				await _talk(dialogs)
			1:
				var first_today := not Relationships.talked_today.has(data.id)
				if first_today:
					Relationships.talk(data.id)
				var res := WinterDays.join_kimjang()
				for l: String in res["lines"]:
					await dialogs.show_dialogue(data, l)
				if res["toast"] != "":
					AudioDirector.play_ui("ui_quest_done")
					EventBus.toast.emit(res["toast"])
		_hold = TALK_HOLD * 0.5
		return
	# 이장 솔에게는 넷째 주부터 마을 가꾸기를 맡길 수 있다(TownProjects).
	if data.id == &"sol" and TownProjects.unlocked() and TownProjects.current() != &"" and Relationships.has_met(data.id) and not story_waiting:
		var options := PackedStringArray([tr("이야기하기"), tr("마을 가꾸기")])
		if can_give:
			options.append(tr("%s 선물하기") % tr(item.display_name))
		var pick: int = await dialogs.choose(data, tr("마을 일 도와줄래요? 조금씩만 보태도 큰 힘이 돼요."), options)
		match pick:
			0:
				await _talk(dialogs)
			1:
				if not Relationships.talked_today.has(data.id):
					Relationships.talk(data.id)
				await dialogs.open_projects(data)
			2:
				if can_give:
					await _gift(dialogs, item)
		_hold = TALK_HOLD * 0.5
		return
	if data.service == &"tools" and Relationships.has_met(data.id) and not can_give and not story_waiting:
		var options := PackedStringArray([tr("이야기하기"), tr("도구 손보기"), tr("물건 만들기"), tr("건물 짓기")])
		var pick: int = await dialogs.choose(data, tr("손볼 도구 있으면 가져와. 나무랑 돌만 있으면 돼."), options)
		match pick:
			0:
				await _talk(dialogs)
			1:
				await dialogs.open_upgrades(data)
			2:
				await dialogs.open_crafts(data)
			3:
				await dialogs.open_buildings(data)
		_hold = TALK_HOLD * 0.5
		return
	if can_give:
		await _gift(dialogs, item)
	elif _giftable(item) and Relationships.talked_today.has(data.id):
		await dialogs.show_dialogue(data, Dialogue.pick(data.id, "gift_done"))
	else:
		await _talk(dialogs)
	_hold = TALK_HOLD * 0.5


func _talk(dialogs: Node) -> void:
	var id := data.id
	var text: String
	if not Relationships.has_met(id):
		text = Dialogue.pick(id, "intro")
	elif Relationships.talked_today.has(id):
		text = Dialogue.pick(id, "again", GameClock.minutes / 60)
	elif Festivals.is_on() and not Dialogue.lines(id, "fest_%s" % Festivals.today()["id"]).is_empty():
		text = Dialogue.pick(id, "fest_%s" % Festivals.today()["id"])
	elif WinterDays.is_kimjang_day() and not Dialogue.lines(id, "kimjang").is_empty():
		text = Dialogue.pick(id, "kimjang")
	elif WinterDays.is_dongji_day() and not Dialogue.lines(id, "dongji").is_empty():
		text = Dialogue.pick(id, "dongji")
	elif _birthday() and not Dialogue.lines(id, "birthday").is_empty():
		text = Dialogue.pick(id, "birthday")
	elif Romance.spouse == id:
		text = Dialogue.pick(id, _spouse_key(), GameClock.minutes / 120)
	elif Romance.partner == id and not Dialogue.lines(id, "dating").is_empty() and GameClock.day % 2 == 0:
		text = Dialogue.pick(id, "engaged" if Romance.engaged else "dating")
	else:
		text = Dialogue.greeting(id, Relationships.hearts(id), World.is_raining())
	var before := Relationships.hearts_f(id)
	var first_today := Relationships.has_met(id) and not Relationships.talked_today.has(id)
	Relationships.talk(id)
	var fest_note := Festivals.on_first_talk(id) if first_today else ""
	AudioDirector.play_voice("vo_npc_hey", data)
	# 3·6하트가 되고 그날 처음 말을 걸면 평소 인사 대신 그 사람 이야기와 선물
	var ev := Relationships.pending_event(id) if first_today else 0
	var story := Dialogue.lines(id, "ev_h%d" % ev) if ev > 0 else PackedStringArray()
	if not story.is_empty():
		for k in story.size():
			await dialogs.show_dialogue(data, story[k], before if k == 0 else -1.0)
		var got := Relationships.finish_event(id, ev)
		AudioDirector.play_ui("ui_quest_done")
		EventBus.toast.emit(got)
		return
	await dialogs.show_dialogue(data, text, before)
	if fest_note != "":
		AudioDirector.play_ui("ui_quest_done")
		EventBus.toast.emit(fest_note)


func _gift(dialogs: Node, item: ItemData) -> void:
	var before := Relationships.hearts_f(data.id)
	var reaction := Relationships.gift(data.id, item.id)
	if reaction == &"":
		return
	Inventory.remove_at(Inventory.selected, 1)
	AudioDirector.play_voice(GIFT_VOICE.get(reaction, "vo_npc_hmm"), data)
	var line := Dialogue.pick(data.id, "gift_%s" % reaction)
	var bday := _birthday() and reaction != &"disliked"
	if bday and not Dialogue.lines(data.id, "birthday_gift").is_empty():
		line = Dialogue.pick(data.id, "birthday_gift")
	await dialogs.show_dialogue(data, line, before)
	if bday:
		EventBus.toast.emit(tr("생일 선물이라 마음이 세 배로 전해졌어요"))


## 국수 값. 윤슬 6하트 혜택이면 반값.
static func noodle_price() -> int:
	return NOODLE_PRICE / 2 if Relationships.has_perk(&"noodle_half") else NOODLE_PRICE


## 윤슬의 잔치국수: 하루 한 그릇, 돈을 내고 기력을 채운다.
func _noodles(dialogs: Node) -> void:
	if PlayerState.noodle_day == GameClock.total_days():
		await dialogs.show_dialogue(data, tr("오늘은 벌써 한 그릇 드셨잖아요. 내일 또 오세요!"))
		return
	if PlayerState.energy >= PlayerState.max_energy:
		await dialogs.show_dialogue(data, tr("배가 든든해 보이는데요? 출출할 때 오세요."))
		return
	if not PlayerState.spend(noodle_price()):
		await dialogs.show_dialogue(data, tr("어머, 돈이 조금 모자라네요. 다음에 꼭 와요."))
		return
	PlayerState.noodle_day = GameClock.total_days()
	PlayerState.energy = mini(PlayerState.max_energy, PlayerState.energy + NOODLE_ENERGY)
	PlayerState.energy_changed.emit(PlayerState.energy, PlayerState.max_energy)
	AudioDirector.play_sfx("sfx_eat")
	if not Relationships.talked_today.has(data.id):
		Relationships.talk(data.id)
	await dialogs.show_dialogue(data, Dialogue.pick(data.id, "noodles"))
	EventBus.toast.emit(tr("따끈한 잔치국수를 먹었어요. 기력 +%d") % NOODLE_ENERGY)


## 오늘이 이 사람 생일인지
func _birthday() -> bool:
	return data.birthday_season == int(GameClock.season) and data.birthday_day == GameClock.day


## 배우자 대사 키: 아침·저녁·비
func _spouse_key() -> String:
	if World.is_raining() and not Dialogue.lines(data.id, "spouse_rain").is_empty():
		return "spouse_rain"
	if GameClock.minutes < 12 * 60:
		return "spouse_morning"
	return "spouse_evening"


## 꽃다발·나무 기러기를 건넨다(Romance). 받으면 가방에서 빼고, 아니면 그대로 둔다.
func _romance(dialogs: Node, item: ItemData) -> void:
	var before := Relationships.hearts_f(data.id)
	var key := Romance.give_bouquet(data.id) if item.id == Romance.BOUQUET else Romance.give_geese(data.id)
	var accepted := key == "bouquet_yes" or key == "propose_yes"
	if accepted:
		Inventory.remove_item(item.id, 1)
		AudioDirector.play_voice("vo_npc_yay", data)
	var lines := Dialogue.lines(data.id, key)
	if lines.is_empty():
		lines = Dialogue.lines(&"_any", key)
	for k in lines.size():
		await dialogs.show_dialogue(data, lines[k], before if k == 0 else -1.0)
	if key == "bouquet_yes":
		AudioDirector.play_ui("ui_quest_done")
		EventBus.toast.emit(tr("%s와(과) 사귀기 시작했어요!") % tr(data.display_name))
	elif key == "propose_yes":
		AudioDirector.play_ui("ui_quest_done")
		EventBus.toast.emit(tr("%s이(가) 청혼을 받아들였어요! %d일 뒤 마을 광장에서 혼례를 올려요") % [tr(data.display_name), Romance.days_to_wedding()])


## 축제 놀거리: 할 수 있으면 놀이(FestivalGame) 한 판을 하고, 그 점수로 보상을 받는다.
func _festival_game(dialogs: Node, player: Player) -> void:
	var why := Festivals.why_not()
	if why != "":
		await dialogs.show_dialogue(data, why)
		return
	var id: StringName = Festivals.today()["id"]
	var wish := -1
	var slot := -1
	if id in Festivals.WITH_CROP:
		slot = await _festival_crop(dialogs, id)
		if slot == NO_GAME:
			return
	if id == &"stars":
		var wishes := PackedStringArray()
		for w: Array in Festivals.WISHES:
			wishes.append(tr(w[0]))
		wish = await dialogs.choose(data, tr("등에 무슨 소원을 적을까요?"), wishes)
		if wish < 0:
			return  # 창을 닫았으면 다음에 다시 고른다
	elif id == &"melon" and slot < 0:
		await dialogs.show_dialogue(data, tr("수박은 넉넉하니 걱정 말고, 씨나 뱉어 볼까요? 숨을 가득 모았다가 뱉으면 멀리 가요. 세 번 중 가장 먼 걸로 쳐요!"))
	else:
		await dialogs.show_dialogue(data, tr(Festivals.RULES[id]))
	if GameClock.year >= 2:
		await dialogs.show_dialogue(data, tr(Festivals.LATER[id]))
	var item := Inventory.item_at(slot) if slot >= 0 else null
	var score: float = await FestivalGame.begin(player, id, item).finished
	# 놀이 동안 가방에서 자리를 바꿨을 수 있다: 보태기로 한 작물을 다시 찾는다
	if item and Inventory.item_at(slot) != item:
		slot = range(Inventory.SIZE).find_custom(func(i: int) -> bool: return Inventory.item_at(i) == item)
	var res := Festivals.play_host(slot, score, wish)
	for l: String in res["lines"]:
		await dialogs.show_dialogue(data, l)
	if res["toast"] != "":
		AudioDirector.play_ui("ui_quest_done")
		EventBus.toast.emit(res["toast"])


const NO_GAME := -2


## 축제에 낼 작물이 든 가방 칸. 작물을 들고 왔으면 그것, 아니면 가방에서 고르게 한다.
## 낼 것 없이 놀면(수박 잔치) -1, 그만두면 NO_GAME.
func _festival_crop(dialogs: Node, id: StringName) -> int:
	if Festivals.is_crop(Inventory.selected_item()):
		return Inventory.selected
	var slots := Festivals.entries()
	if slots.is_empty():
		return -1
	var options := PackedStringArray()
	for i in slots:
		var item := Inventory.item_at(i)
		options.append("%s · %sG" % [tr(item.display_name), Look.number(item.sell_price)])
	var ask := tr("품평회에 어떤 작물을 낼까요?")
	if id == &"melon":
		ask = tr("잔치에 보탤 작물이 있나요? 없어도 괜찮아요!")
		options.append(tr("그냥 놀러 왔어요"))
	else:
		options.append(tr("다음에 할게요"))
	var pick: int = await dialogs.choose(data, ask, options)
	if pick < 0 or (id != &"melon" and pick >= slots.size()):
		return NO_GAME
	return slots[pick] if pick < slots.size() else -1


func _giftable(item: ItemData) -> bool:
	return item != null and item.is_giftable()


# ---------------------------------------------------------------- 모습

func _build_visual() -> void:
	_visual = Node3D.new()
	add_child(_visual)
	var model := data.load_model()
	if model:
		_visual.add_child(model.instantiate())
		_anim = _visual.find_child("AnimationPlayer", true, false) as AnimationPlayer
		if _anim:
			for a in [&"idle", &"walk"]:
				if _anim.has_animation(a):
					_anim.get_animation(a).loop_mode = Animation.LOOP_LINEAR
			# 여러 사람이 같은 동작을 똑같이 하지 않게 시작 지점을 흩는다.
			if _anim.has_animation(&"idle"):
				_anim.play(&"idle")
				_anim.seek(randf() * _anim.current_animation_length, true)
		return
	# 모델이 없을 때: 몸통(캡슐) + 머리(구)
	var body := MeshInstance3D.new()
	var cap := CapsuleMesh.new()
	cap.radius = 0.28
	cap.height = 1.2
	body.mesh = cap
	body.position.y = 0.6
	body.material_override = _flat(data.color)
	_visual.add_child(body)
	var head := MeshInstance3D.new()
	var sph := SphereMesh.new()
	sph.radius = 0.24
	sph.height = 0.48
	head.mesh = sph
	head.position.y = 1.4
	head.material_override = _flat(SKIN)
	_visual.add_child(head)


func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.85
	return m


func _build_body() -> void:
	_body = AnimatableBody3D.new()
	_body.sync_to_physics = false
	var shape := CollisionShape3D.new()
	var cap := CapsuleShape3D.new()
	cap.radius = 0.28
	cap.height = 1.6
	shape.shape = cap
	shape.position.y = 0.8
	_body.add_child(shape)
	add_child(_body)


func _face_now(dir: Vector3) -> void:
	dir.y = 0.0
	if dir.length() > 0.01:
		_facing = dir.normalized()
		_visual.rotation.y = atan2(_facing.x, _facing.z)


func _turn(delta: float) -> void:
	_visual.rotation.y = lerp_angle(_visual.rotation.y, atan2(_facing.x, _facing.z), 1.0 - exp(-10.0 * delta))


func _animate(walking: bool, delta: float, speed: float = 0.0) -> void:
	if _anim:
		var want := &"walk" if walking else &"idle"
		if _anim.has_animation(want) and _anim.current_animation != want:
			_anim.play(want, 0.25)
		_anim.speed_scale = (speed if speed > 0.0 else data.walk_speed) / data.walk_anim_speed if walking else 1.0
		return
	# 임시 모습: 걸을 때 통통 튄다.
	_walk_t = _walk_t + delta * 9.0 if walking else 0.0
	_visual.position.y = absf(sin(_walk_t)) * 0.06
