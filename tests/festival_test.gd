extends Node
## 축제 놀이(FestivalGame) 검사: 네 축제를 솔에게 말을 걸어 처음부터 끝까지 해 본다.
##   godot --headless --path . res://tests/festival_test.tscn [-- --only=flower,melon] [--later]
## --later: 두 번째·세 번째 해의 축제(바뀐 장단, 늘어난 이웃 기록, 바뀐 심사위원)를 잘하는 봇으로만 해 본다.
## 잘하는 봇과 아무것도 안 하는 봇으로 한 번씩: 끝까지 멈추지 않고, 점수·보상이 맞고, 끝나면 모두 제자리로 돌아간다.

const Bot := preload("res://tests/festival_bot.gd")
const DATES := {&"flower": [0, 24, 12 * 60], &"melon": [1, 20, 12 * 60], &"harvest": [2, 22, 12 * 60], &"stars": [3, 25, 20 * 60]}

var _failures := 0
var _year := 1
var _town: Node
var _player: Player


func _ready() -> void:
	Locale.set_language("ko", false)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SaveGame.SLOT_PATH % 0))
	_test_scores()
	World.set("_needs_day_start", false)  # 첫 장면이 아침 6시로 되돌리지 않게
	# --only=flower,melon → 그 축제만(나눠서 함께 돌릴 때)
	var only := DATES.keys()
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--only="):
			only = Array(a.trim_prefix("--only=").split(",")).map(func(x: String) -> StringName: return StringName(x))
	if OS.get_cmdline_user_args().has("--later"):
		for y in [2, 3]:
			_year = y
			for id: StringName in only:
				await _play(id, 1.0)
		_done()
		return
	for id: StringName in only:
		for skill: float in [1.0, 0.0]:
			await _play(id, skill)
	if &"melon" in only:
		await _first_click()
		await _from_bag(&"melon", "수박", &"watermelon")
		await _from_bag(&"melon", "그냥 놀러 왔어요", &"")
		await _from_bag(&"melon", "", &"")
	if &"harvest" in only:
		await _from_bag(&"harvest", "호박", &"pumpkin")
		await _from_bag(&"harvest", "", &"")
	if &"stars" in only:
		await _leave_midway()
	_done()


func _done() -> void:
	print("FESTIVAL TEST %s" % ("OK" if _failures == 0 else "FAILED (%d)" % _failures))
	get_tree().quit(0 if _failures == 0 else 1)


func _expect(ok: bool, what: String) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		_failures += 1


func _test_scores() -> void:
	var z := Vector2(0.4, 0.6)
	_expect(FestivalGame.judge_points(0.5, z) == 10 and FestivalGame.judge_points(0.44, z) == 9 and FestivalGame.judge_points(0.6, z) == 8, "품평회: 초록 칸 안은 8~10점")
	_expect(FestivalGame.judge_points(0.65, z) == 7 and FestivalGame.judge_points(1.0, z) == 4, "품평회: 밖은 멀수록 낮다")


func _open(id: StringName) -> void:
	if _town:
		_town.queue_free()
		await get_tree().process_frame
	PlayerState.reset()
	Inventory.reset()
	Relationships.reset()
	Festivals.reset()
	for n: StringName in Relationships.npcs:
		Relationships.met[n] = true
		Relationships.talked_today[n] = true
	GameClock.year = _year
	GameClock.season = DATES[id][0] as GameClock.Season
	GameClock.day = DATES[id][1]
	GameClock.minutes = DATES[id][2]
	GameClock.running = true
	Inventory.slots[4] = {"id": &"watermelon" if id == &"melon" else &"potato", "count": 2}
	Inventory.select(4)
	_town = load("res://scenes/town.tscn").instantiate()
	add_child(_town)
	await get_tree().process_frame
	_player = _town.get_node("Player")
	await get_tree().physics_frame


func _play(id: StringName, skill: float) -> void:
	var who := "%d년차 %s %s" % [_year, id, "잘하는 봇" if skill > 0.0 else "가만히 있는 봇"]
	await _open(id)
	var sol: Npc = _town.get_node("Npcs/sol")
	_expect(sol.visible, "%s: 솔이 광장에 있다" % who)
	_player.global_position = sol.global_position + Vector3(0, 0, 1.0)
	var folk: Array = _town.get_node("Npcs").get_children()
	var before := folk.map(func(n: Npc) -> Vector3: return n.global_position)
	var money := PlayerState.money
	var hearts := Relationships.points_of(&"mira")
	var potatoes := Inventory.count_at(4)
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	sol.interact(_player)
	# 창은 모두 넘긴다(고르기는 둘째: 놀거리, 소원은 둘째)
	var game: FestivalGame = null
	var t := 0.0
	while game == null and t < 8.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		_advance(dialogs)
		game = _player.playing
	_expect(game != null and _player.is_busy(), "%s: 놀이가 시작된다" % who)
	if game == null:
		return
	var bot := Bot.new(game, skill)
	add_child(bot)
	var out := {"score": -1.0}
	game.finished.connect(func(s: float) -> void: out["score"] = s)
	var moved := false
	var start := _player.global_position
	t = 0.0
	while is_instance_valid(game) and out["score"] < 0.0 and t < 60.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		moved = moved or (is_instance_valid(_player) and _player.global_position.distance_to(start) > 1.0)
	bot.queue_free()
	_expect(out["score"] >= 0.0, "%s: 놀이가 끝난다 (%.1f초, 점수 %.2f)" % [who, t, out["score"]])
	if id == &"flower":
		_expect(moved, "%s: 분수를 돈다" % who)
	# 결과 대사와 보상
	t = 0.0
	while t < 1.5:
		await get_tree().process_frame
		t += get_process_delta_time()
		if _advance(dialogs):
			t = 0.0
	_expect(Festivals.has_played() and _player.playing == null and not get_tree().paused, "%s: 끝나고 이어서 논다" % who)
	_expect(folk.all(func(n: Npc) -> bool: return n._stage_speed == 0.0 and absf(n._visual.position.y) < 0.01), "%s: 주민이 춤을 멈춘다" % who)
	var far := 0.0
	for i in folk.size():
		if (folk[i] as Npc).visible:
			far = maxf(far, (folk[i] as Npc).global_position.distance_to(before[i]))
	_expect(far < 0.1, "%s: 주민이 제자리로 돌아간다 (%.2fm)" % [who, far])
	var s: float = out["score"]
	match id:
		&"flower":
			_expect(s >= 0.9 if skill > 0.0 else s == 0.0, "%s: 점수" % who)
			_expect(Inventory.count_of(&"deco_lantern") == (1 if skill > 0.0 else 0), "%s: 잘 추면 청사초롱" % who)
			_expect(Relationships.points_of(&"mira") - hearts >= Festivals.ALL_BONUS, "%s: 못 춰도 가까워진다" % who)
		&"melon":
			_expect(s >= 1.0 if skill > 0.0 else s < 1.0, "%s: 점수" % who)
			_expect(Inventory.count_at(4) == potatoes - 1 and PlayerState.money >= money + 500, "%s: 수박을 보태고 상금 %d" % [who, PlayerState.money - money])
			_expect(Inventory.count_of(&"deco_pyeongsang") == (1 if skill > 0.0 else 0), "%s: 장사는 평상" % who)
		&"harvest":
			_expect(s >= Festivals.SHOW_BONUS if skill > 0.0 else s < Festivals.SHOW_BONUS, "%s: 점수" % who)
			var price := ItemDB.item(&"potato").sell_price
			var base := 0
			while price < int(Festivals.PRIZES[base][0]):
				base += 1
			var want: int = Festivals.PRIZES[maxi(base - 1, 0) if skill > 0.0 else base][2]
			_expect(PlayerState.money == money + want and Inventory.count_at(4) == potatoes - 1, "%s: 상금 %d" % [who, PlayerState.money - money])
		&"stars":
			_expect(s == 1.0 and Relationships.points_of(&"mira") - hearts >= roundi(Festivals.ALL_BONUS * 1.75), "%s: 둘째 소원은 모두와 더 가까워진다" % who)


## 떠 있는 창을 하나 넘긴다. 넘길 것이 있었으면 true.
func _advance(dialogs: Node) -> bool:
	if not dialogs.call("is_open"):
		return false
	for b in dialogs.find_children("*", "Button", true, false):
		var btn := b as Button
		if btn.is_visible_in_tree() and btn.text == tr(Festivals.today()["host"]):
			btn.pressed.emit()
			return true
		if btn.is_visible_in_tree() and btn.text == tr(Festivals.WISHES[1][0]):
			btn.pressed.emit()
			return true
	dialogs.call("_advance")
	return true


## 작물을 손에 들지 않고(괭이) 솔에게 간다. pick: 가방에서 고를 작물 이름의 앞부분, "" 이면 가방에 작물이 하나도 없다.
## given: 없어져야 하는 작물. 놀이는 시작만 보고 점수 0.7 로 끝난 셈 친다.
func _from_bag(id: StringName, pick: String, given: StringName) -> void:
	var who := "%s 빈손(%s)" % [id, pick if pick != "" else "가방에도 작물 없음"]
	await _open(id)
	Inventory.slots[4] = {}
	Inventory.slots[11] = {"id": &"mandarin_fish", "count": 1}  # 비싸지만 작물이 아니다
	if pick != "":
		Inventory.slots[12] = {"id": &"potato", "count": 1}
		Inventory.slots[13] = {"id": &"watermelon" if id == &"melon" else &"pumpkin", "count": 2}
	Inventory.select(0)
	var sol: Npc = _town.get_node("Npcs/sol")
	_player.global_position = sol.global_position + Vector3(0, 0, 1.0)
	var money := PlayerState.money
	var dialogs := get_tree().get_first_node_in_group(&"dialogs")
	sol.interact(_player)
	var first := ""
	var t := 0.0
	while _player.playing == null and t < 3.0:
		await get_tree().process_frame
		t += get_process_delta_time()
		var chosen := false
		var buttons := dialogs.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree())
		if pick != "" and buttons.size() >= 3:
			_expect(not buttons.any(func(b: Button) -> bool: return b.text.begins_with("쏘가리")), "%s: 물고기는 작물로 내놓지 않는다" % who)
			for b: Button in buttons:
				if b.text.begins_with(pick):
					first = (buttons[0] as Button).text
					b.pressed.emit()
					chosen = true
					break
		if not chosen:
			_advance(dialogs)
	if id == &"harvest" and pick == "":
		_expect(_player.playing == null and not Festivals.has_played() and not get_tree().paused, "%s: 낼 작물이 없으면 시작하지 않고, 나중에 다시 올 수 있다" % who)
		return
	_expect(_player.playing != null, "%s: 놀이가 시작된다" % who)
	if _player.playing == null:
		return
	if pick != "":
		_expect(first.begins_with("수박" if id == &"melon" else "호박"), "%s: 가장 좋은 작물이 맨 앞 (%s)" % [who, first])
	var game := _player.playing
	_player.playing = null
	EventBus.stage_changed.emit(false)
	game.finished.emit(0.7)
	game.queue_free()
	t = 0.0
	while t < 0.8:
		await get_tree().process_frame
		t += get_process_delta_time()
		if _advance(dialogs):
			t = 0.0
	_expect(Festivals.has_played(), "%s: 놀이를 한 것으로 남는다" % who)
	if given != &"":
		_expect(Inventory.count_of(given) == 1 and Inventory.count_of(&"potato") == 1, "%s: 고른 작물만 하나 준다" % who)
		_expect(PlayerState.money == money + (700 if id == &"melon" else 1500), "%s: 상금 %d" % [who, PlayerState.money - money])
	else:
		_expect(PlayerState.money == money + 200 and Inventory.item_at(0) != null, "%s: 뱉은 만큼만 상금 %d, 손에 든 도구는 그대로" % [who, PlayerState.money - money])


## 설명 창을 넘긴 클릭이 첫 번째 뱉기로 세어지지 않는다.
func _first_click() -> void:
	await _open(&"melon")
	var g := FestivalGame.begin(_player, &"melon", ItemDB.item(&"watermelon"))
	g.press()
	for i in 5:
		await get_tree().process_frame
	_expect(g._tick.is_valid() and not g._holding, "창을 넘긴 클릭은 뱉기로 치지 않는다")
	await get_tree().create_timer(0.5).timeout
	g.press()
	await get_tree().process_frame
	await get_tree().process_frame
	_expect(g._holding, "조금 뒤에 누르면 숨을 모은다")


## 놀이 도중에 마을 장면이 사라져도(첫 화면으로) 탈이 없다.
func _leave_midway() -> void:
	await _open(&"stars")
	var g := FestivalGame.begin(_player, &"stars")
	await get_tree().create_timer(1.0).timeout
	_expect(_player.playing == g, "놀이 중")
	_town.queue_free()
	_town = null
	await get_tree().create_timer(0.3).timeout
	_expect(not is_instance_valid(g), "마을을 떠나면 놀이도 사라진다")
