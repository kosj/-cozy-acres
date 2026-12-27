extends Node
## 한 해 통째 플레이 검사(사람처럼 하는 봇). 실제 농장·마을 씬에서 플레이어 동작(도구 쓰기·행동 버튼·대화 고르기·상점)으로
## 봄 1일부터 다음 해 봄까지 논다. 걷기는 길찾기로 거리를 재서 그만큼 시계를 돌리고 그 자리로 옮긴다(걷는 시간은 맞추고 테스트는 빠르게).
##   godot --headless --path . res://tests/playthrough.tscn -- [--days=113] [--seed=1] [--report=play_report.md]
## 남기는 것: 날마다 돈·기력·한 일, 처음 겪은 일, 알림 글 빈도, 실패한 동작, 스크립트 오류·경고(Logger), 상태 깨짐.
## 이 봇은 "보통 플레이어"다: 아침에 거두고·물 주고·심고, 낮에 마을에서 인사·선물·부탁·장보기, 해 지기 전에 집에 와서 잔다.

class ErrLog extends Logger:
	var lines: PackedStringArray = []
	var mutex := Mutex.new()

	func _log_error(function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtraces: Array[ScriptBacktrace]) -> void:
		mutex.lock()
		var kinds := ["ERROR", "WARNING", "SCRIPT ERROR", "SHADER ERROR"]
		var kind: String = kinds[clampi(error_type, 0, 3)]
		lines.append("%s %s (%s:%d %s)" % [kind, rationale if rationale != "" else code, file.get_file(), line, function])
		mutex.unlock()

	func _log_message(_message: String, _error: bool) -> void:
		pass


const STAND_OFFSETS: Array[Vector2i] = [Vector2i(-1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(0, -1)]
const KEEP_ENERGY := 0.15

var _log := ErrLog.new()
var _days := 113
var _report_path := ""
var _player: Player
var _grid: FarmGrid
var _dialogs: Node
var _policy: Callable = Callable()
var _toasts := {}
var _firsts: Array[String] = []
var _seen := {}
var _fails := {}
var _day_rows: Array[String] = []
var _findings: Array[String] = []
var _walk_m := 0.0
var _unreachable := {}
var _choices_seen := {}
var _shopping_days := 0
var _wasted_crops := 0
var _bag_full_days := 0
var _talks := 0
var _gifts := 0
var _requests_done := 0
var _bought := {}
var _shipped_kinds := {}
var _idle_minutes := 0
var _early_sleep_days := 0
var _placed_sprinklers := 0
var _free_cap := 0
var _fishing := not OS.get_cmdline_user_args().has("--no-fishing")
var _rng := RandomNumberGenerator.new()
var _casts := 0
var _fish_caught := 0
var _fish_missed := 0
var _fish_value := 0
var _fish_minutes := 0
var _fish_days := 0
var _fish_first := {}


func _ready() -> void:
	_rng.seed = 7
	OS.add_logger(_log)
	Locale.set_language("ko", false)
	process_mode = Node.PROCESS_MODE_ALWAYS
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_days = int(args.get("days", "113"))
	_report_path = str(args.get("report", ""))
	seed(int(args.get("seed", "1")))
	var path := SaveGame.SLOT_PATH % 0
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	World.auto_continue = true
	EventBus.toast.connect(func(t: String) -> void:
		if t != "":
			# 화면에 보이는 글(조사 처리 뒤)로 센다
			var shown := Locale.josa(t)
			_toasts[shown] = int(_toasts.get(shown, 0)) + 1
			_first("알림: " + shown))
	_run.call_deferred()


func _run() -> void:
	print("[봇] 시작")
	# 장소를 바꾸면 지금 씬(이 봇)이 지워지므로, 봇을 씬 밖(root 바로 아래)으로 옮기고 빈 씬을 대신 둔다.
	var tree := get_tree()
	var placeholder := Node.new()
	tree.root.add_child(placeholder)
	get_parent().remove_child(self)
	tree.root.add_child(self)
	tree.current_scene = placeholder
	World.begin_game()
	await _frames(20)
	print("[봇] 게임 시작함 %s" % World.location)
	_dialogs = get_tree().get_first_node_in_group(&"dialogs")
	_autopilot()
	# 시계는 봇이 직접 돌린다(걷기·일한 만큼).
	for d in _days:
		await _play_day()
		_check_invariants()
		if d % 7 == 6:
			print("[봇] %s 돈 %d, 하트 %s" % [GameClock.format_date(), PlayerState.money, _hearts()])
	_finish()


# ---------------------------------------------------------------- 하루

func _play_day() -> void:
	await _wait_location(&"farm")
	_refs()
	GameClock.game_minutes_per_second = 0.0
	var date := GameClock.format_date()
	var money0 := PlayerState.money
	var did: PackedStringArray = []
	var season := GameClock.season

	# 아침 농장일
	_dbg("거두기")
	var n := await _harvest_all()
	if n > 0:
		did.append("거둠 %d" % n)
	_dbg("출하")
	var shipped := await _ship_all()
	if shipped > 0:
		did.append("출하 %d" % shipped)
	await _life_morning(did)
	if season == GameClock.Season.WINTER:
		await _winter_farm(did)
	await _place_sprinklers(did)
	_dbg("물")
	var w := await _water_all()
	if w > 0:
		did.append("물 %d" % w)
	_dbg("심기")
	var p := await _plant_all()
	if p > 0:
		did.append("심음 %d" % p)
	_dbg("채집")
	var f := await _forage(&"farm")
	if f > 0:
		did.append("채집 %d" % f)
	await _clear_some_debris(did)

	_dbg("마을")
	# 마을(가기 전에 오늘 더 심을 수 있는 칸을 세어 둔다)
	_free_cap = _free_field()
	if GameClock.minutes < 17 * 60 or Festivals.is_today():
		await _go(&"town")
		await _town_day(did)
		await _go(&"farm")
		# 장 본 씨앗을 오늘 심는다
		_refs()
		var p2 := await _plant_all()
		if p2 > 0:
			did.append("심음 %d" % p2)
		var w2 := await _water_all()
		if w2 > 0:
			did.append("물 %d" % w2)
	# 남는 오후는 연못에서 낚시(낚싯대가 있고 기력이 남으면)
	_eat_if_tired(did)
	if _fishing and GameClock.minutes < 18 * 60 and _slot_of(Fishing.ROD) >= 0:
		var t0 := GameClock.minutes
		var got := await _fish_until(18 * 60)
		_fish_minutes += GameClock.minutes - t0
		if got > 0:
			did.append("낚시 %d" % got)
	if GameClock.minutes < 18 * 60:
		_early_sleep_days += 1
		_idle_minutes += 18 * 60 - GameClock.minutes
	# 자기(집 문)
	_day_rows.append("| %s | %d | %+d | %d | %s |" % [date, PlayerState.money, PlayerState.money - money0, PlayerState.energy, ", ".join(did)])
	await _sleep()


func _town_day(did: PackedStringArray) -> void:
	_refs()
	var town := World.current_scene()
	# 축제
	if Festivals.is_today():
		await _wait_until(int(Festivals.today().get("start", 10 * 60)) + 10)
		if Festivals.is_on():
			did.append("축제")
	# 혼례 날: 마을에 들어오면 의식이 저절로 열린다. 끝날 때까지 기다린다(대화는 autopilot 이 넘긴다).
	if Romance.wedding_today():
		for i in 900:
			await get_tree().process_frame
			if Romance.is_married():
				break
		if Romance.is_married():
			did.append("혼례(%s)" % Romance.spouse)
			_first("혼례 %s" % Romance.spouse)
			_wedding_date = GameClock.format_date()
		else:
			_fail("혼례가 열리지 않음")
		_refs()
	# 주민이 모두 나와 있는 시간(하늘 9:30)에 맞춰 둘러본다
	if GameClock.minutes < 9 * 60 + 40:
		_idle_minutes += 9 * 60 + 40 - GameClock.minutes
		await _wait_until(9 * 60 + 40)
	# 주민 모두에게 인사(가게 주인은 가게에서)
	for npc: Npc in town.get_node("Npcs").get_children():
		if not npc.visible or npc.process_mode == PROCESS_MODE_DISABLED:
			_fails["주민이 안 보여 인사 못 함(%s)" % npc.data.id] = int(_fails.get("주민이 안 보여 인사 못 함(%s)" % npc.data.id, 0)) + 1
			continue
		var h0 := Relationships.hearts_f(npc.data.id)
		await _greet(npc, did)
		if OS.get_cmdline_user_args().has("--trace-npc=%s" % npc.data.id):
			print("[봇:%s] %s %s 하트 %.2f→%.2f" % [npc.data.id, GameClock.format_date(), GameClock.format_time() if GameClock.has_method("format_time") else str(GameClock.minutes), h0, Relationships.hearts_f(npc.data.id)])
	# 게시판
	var done := 0
	for i in range(Requests.active.size() - 1, -1, -1):
		if Requests.can_deliver(Requests.active[i]):
			await _walk_to_node(town.get_node_or_null("Props/NoticeBoard"))
			if Requests.deliver(i):
				done += 1
	if Requests.big_ready() > 0:
		await _walk_to_node(town.get_node_or_null("Props/NoticeBoard"))
		var given := Requests.give_big()
		if given > 0:
			did.append("큰 주문 %d" % given)
			_first("큰 주문 거들기")
	if done > 0:
		_requests_done += done
		did.append("부탁 %d" % done)
		_first("게시판 부탁 들어줌")
	# 바우: 손보기·만들기·온실
	await _bau(did)
	# 꽃다발·청혼, 마을 가꾸기, 꾸미기 물건
	await _life_town(did)
	# 장보기
	await _shop(did)
	var f := await _forage(&"town")
	if f > 0:
		did.append("마을 채집 %d" % f)
	if WinterDays.is_dongji_day() or WinterDays.is_kimjang_day():
		did.append("겨울 행사")


# ---------------------------------------------------------------- 농사

func _field_cells() -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	var a: Rect2i = _grid.area
	for y in range(a.position.y, a.end.y):
		for x in range(a.position.x, a.end.x):
			out.append(Vector2i(x, y))
	var gh: Rect2i = _grid.greenhouse
	if gh.size != Vector2i.ZERO:
		for y in range(gh.position.y, gh.end.y):
			for x in range(gh.position.x, gh.end.x):
				out.append(Vector2i(x, y))
	return out


func _harvest_all() -> int:
	var n := 0
	for c in _field_cells():
		if _grid.harvestable(c):
			if Inventory.slots.all(func(s: Dictionary) -> bool: return not s.is_empty()) and _free_slot_for(_grid.state(c).get("crop", &"")) < 0:
				_bag_full_days += 1
				_fail("가방이 가득 차서 못 거둠")
				break
			await _stand_facing(c)
			Inventory.select(_tool_slot(ItemData.Tool.NONE))
			_player.interact()
			await _idle()
			n += 1
		elif _grid.is_dead(c):
			_wasted_crops += 1
			await _stand_facing(c)
			_player.interact()
			await _idle()
	if n > 0:
		_first("첫 수확")
	return n


func _ship_all() -> int:
	var keep := _keep_items()
	var bin: Node = World.current_scene().get_node("Props/ShippingBin")
	await _walk_to_node(bin)
	var n := 0
	for i in Inventory.SIZE:
		var it := Inventory.item_at(i)
		if it == null or it.kind != ItemData.Kind.PRODUCE:
			continue
		var cnt := Inventory.count_at(i)
		var hold := int(keep.get(it.id, 0))
		# 한 칸 통째로 넣는 게임 규칙이라, 남길 게 있으면 남길 몫의 세 배가 넘게 쌓였을 때만 그 칸을 판다
		if hold > 0 and cnt <= hold * 3 + 2:
			continue
		if i < Inventory.HOTBAR_SIZE:
			Inventory.select(i)
			bin.interact(_player)
		else:
			# 가방 칸은 출하 상자의 가방 창에서 고르는 것과 같다
			bin.ship_slot(i)
		await _frames(2)
		n += cnt
		_shipped_kinds[it.id] = true
	if n > 0:
		_first("첫 출하")
	return n


## 선물·부탁·축제용으로 남길 것
func _keep_items() -> Dictionary:
	var keep := {}
	for r in Requests.active:
		keep[r["item"]] = int(keep.get(r["item"], 0)) + int(r["count"])
	for id in Relationships.npcs.keys():
		var d := Relationships.npc(id)
		for l in d.loved:
			keep[StringName(l)] = maxi(int(keep.get(StringName(l), 0)), 1)
	# 아는 요리의 재료는 한 번 만들 만큼 남긴다(가마솥에서 요리)
	for r: StringName in Cooking.known:
		var need: Dictionary = Cooking.RECIPES[r]
		for id: StringName in need:
			keep[id] = maxi(int(keep.get(id, 0)), int(need[id]))
	var fest := Festivals.of_season(GameClock.season)
	if not fest.is_empty() and int(fest["day"]) - GameClock.day in [0, 1, 2]:
		keep[&"watermelon"] = 1
		keep[&"pumpkin"] = 1
	return keep


func _water_all() -> int:
	var n := 0
	var can := _tool_slot(ItemData.Tool.WATERING_CAN)
	for c in _field_cells():
		if not _grid.can_water(c):
			continue
		if not _has_energy(2):
			_fail("기력이 모자라 물을 다 못 줌")
			break
		if PlayerState.water <= 0:
			await _refill()
		await _stand_facing(c)
		Inventory.select(can)
		_player.use_tool()
		await _idle()
		n += 1
	return n


func _plant_all() -> int:
	var n := 0
	var seeds: Array[ItemData] = []
	for i in Inventory.SIZE:
		var it := Inventory.item_at(i)
		if it and it.kind == ItemData.Kind.SEED and not seeds.has(it):
			seeds.append(it)
	for it in seeds:
		for c in _field_cells():
			# 괭이질·채집으로 가방이 바뀌어도 그 씨앗이 든 칸을 다시 찾는다
			var i := _slot_of(it.id)
			if i < 0:
				break
			if _grid.has_crop(c) or _grid.debris_at(c) != &"" or _grid.is_water(c) or _grid.has_sprinkler(c):
				continue
			if not _grid.can_plant(c, it.crop_id) and _grid.is_tilled(c):
				continue
			if not _has_energy(4):
				_fail("기력이 모자라 다 못 심음")
				return n
			if not _grid.is_tilled(c):
				await _stand_facing(c)
				Inventory.select(_tool_slot(ItemData.Tool.HOE))
				_player.use_tool()
				await _idle()
				if not _grid.is_tilled(c):
					continue
			if not _grid.can_plant(c, it.crop_id):
				continue
			await _stand_facing(c)
			_hold(_slot_of(it.id))
			_player.use_tool()
			await _idle()
			if _grid.has_crop(c):
				n += 1
			else:
				_fail("씨앗을 못 심음(%s)" % it.id)
				if _fails["씨앗을 못 심음(%s)" % it.id] <= 2:
					print("[봇] 못 심음 %s 칸 %s 상태 %s 바라봄 %s 목표 %s 고른 칸 %d=%s 온실 %s" % [it.id, c, _grid.state(c), _player.facing_cell, _player.target_cell, Inventory.selected, Inventory.item_at(Inventory.selected).id if Inventory.item_at(Inventory.selected) else &"", _grid.in_greenhouse(c)])
	return n


func _clear_some_debris(did: PackedStringArray) -> void:
	var n := 0
	for c in _field_cells():
		var k := _grid.debris_at(c)
		if k == &"" or not _has_energy(20):
			continue
		var tool := ItemData.Tool.NONE
		var act := _grid.tool_action(ItemData.Tool.AXE, c)
		if act != &"":
			tool = ItemData.Tool.AXE
		elif _grid.tool_action(ItemData.Tool.PICKAXE, c) != &"":
			tool = ItemData.Tool.PICKAXE
		await _stand_facing(c)
		Inventory.select(_tool_slot(tool))
		for t in 4:
			if _grid.debris_at(c) == &"":
				break
			if tool == ItemData.Tool.NONE:
				_player.interact()
			else:
				_player.use_tool()
			await _idle()
		if _grid.debris_at(c) == &"":
			n += 1
		if n >= 10:
			break
	if n > 0:
		did.append("치움 %d" % n)


func _place_sprinklers(did: PackedStringArray) -> void:
	var slot := Inventory.slots.find_custom(func(s: Dictionary) -> bool: return not s.is_empty() and s["id"] == &"sprinkler")
	if slot < 0:
		return
	var placed := 0
	for c in _field_cells():
		if Inventory.count_of(&"sprinkler") <= 0:
			break
		# 이미 심은 칸 사이 빈 칸에(둘레 넷이 밭)
		if _grid.has_crop(c) or _grid.has_sprinkler(c) or not _grid.can_place_sprinkler(c):
			continue
		if (c.x + c.y * 3) % 5 != 2:
			continue
		await _stand_facing(c)
		_hold(Inventory.slots.find_custom(func(s: Dictionary) -> bool: return not s.is_empty() and s["id"] == &"sprinkler"))
		_player.use_tool()
		await _idle()
		if _grid.has_sprinkler(c):
			placed += 1
	_placed_sprinklers += placed
	if placed > 0:
		did.append("스프링클러 %d" % placed)
		_first("스프링클러 놓음")


func _refill() -> void:
	var spot: Variant = null
	# 연못 가 칸을 찾는다
	for y in range(-20, 30):
		for x in range(-20, 30):
			var c := Vector2i(x, y)
			if _grid.is_water(c):
				for o in STAND_OFFSETS:
					if not _grid.is_water(c + o) and _grid.debris_at(c + o) == &"":
						spot = [c, c + o]
						break
			if spot != null:
				break
		if spot != null:
			break
	if spot == null:
		_fail("물 뜰 곳을 못 찾음")
		PlayerState.refill_water()
		return
	await _walk_to(Player.cell_center(spot[1]))
	_face(spot[0], spot[1])
	Inventory.select(_tool_slot(ItemData.Tool.WATERING_CAN))
	_player.use_tool()
	await _idle()
	if PlayerState.water <= 0:
		_player.interact()
		await _idle()
	if PlayerState.water <= 0:
		_fail("연못에서 물을 못 채움")
		PlayerState.refill_water()


func _winter_farm(did: PackedStringArray) -> void:
	if WinterDays.snow_out() and WinterDays.build_step() != "":
		var pile := World.current_scene().find_children("*", "", true, false).filter(func(n: Node) -> bool: return n.has_method("interact") and String(n.name).to_lower().contains("snow"))
		if not pile.is_empty():
			for i in 4:
				if WinterDays.build_step() == "":
					break
				if WinterDays.build_step().contains("나무") and Inventory.count_of(&"wood") < 2:
					break
				await _walk_to_node(pile[0])
				_player.interact()
				await _idle()
			if WinterDays.build_step() == "":
				did.append("눈사람")
				_first("눈사람 완성")


# ---------------------------------------------------------------- 마을

func _greet(npc: Npc, did: PackedStringArray) -> void:
	if Relationships.talked_today.has(npc.data.id) and not WinterDays.porridge_for(npc.data.id):
		return
	await _walk_to_node(npc)
	var gift := _gift_for(npc.data)
	if gift >= 0:
		gift = _hold(gift)
	else:
		# 선물할 게 없으면 괭이를 들고 말을 건다(빈손 칸이 가방 쪽이면 핫바 끝 물건을 들게 된다)
		Inventory.select(_tool_slot(ItemData.Tool.HOE))
	var gifted_before := Relationships.gifts_this_week(npc.data.id)
	var hungry := PlayerState.energy < PlayerState.max_energy * 0.5 and PlayerState.money > 2000
	_policy = func(opts: PackedStringArray) -> int:
		for i in opts.size():
			if Festivals.is_on() and npc.data.id == Festivals.HOST and i == 1:
				return 1
			if hungry and opts[i].begins_with("국수"):
				_noodles += 1
				return i
			if gift >= 0 and opts[i].contains("선물"):
				return i
		for i in opts.size():
			if opts[i] == "이야기하기":
				if OS.get_cmdline_user_args().has("--trace-npc=%s" % npc.data.id):
					print("[봇:%s] 고르기 %s → %d (선물 칸 %d)" % [npc.data.id, opts, i, gift])
				return i
		if OS.get_cmdline_user_args().has("--trace-npc=%s" % npc.data.id):
			print("[봇:%s] 고르기 %s → 0 (선물 칸 %d)" % [npc.data.id, opts, gift])
		return 0
	var was_met := Relationships.has_met(npc.data.id)
	var tr_on := OS.get_cmdline_user_args().has("--trace-npc=%s" % npc.data.id)
	if tr_on:
		print("[봇:%s] 말 걸기 전: 오늘 이야기 %s, 선물 칸 %d, 든 것 %s, 가게 %s, 점수 %.1f" % [npc.data.id, Relationships.talked_today.has(npc.data.id), gift, Inventory.selected_item().id if Inventory.selected_item() else &"", npc.is_at_counter(), Relationships.hearts_f(npc.data.id) * 250.0])
	npc.interact(_player)
	await _dialog_done()
	if tr_on:
		print("[봇:%s] 말 건 뒤: 오늘 이야기 %s, 점수 %.1f" % [npc.data.id, Relationships.talked_today.has(npc.data.id), Relationships.hearts_f(npc.data.id) * 250.0])
	# 이야기 뒤에 선물(가게 주인이 아니면 대화와 선물이 따로)
	if gift >= 0 and Relationships.gifts_this_week(npc.data.id) == gifted_before and Relationships.can_gift(npc.data.id):
		gift = _hold(gift)
		npc.interact(_player)
		await _dialog_done()
	if Relationships.gifts_this_week(npc.data.id) > gifted_before:
		_gifts += 1
		_first("첫 선물")
	# 선물만 하고 이야기는 아직이면 도구로 바꿔 들고 한 번 더 말을 건다
	if not Relationships.talked_today.has(npc.data.id):
		Inventory.select(_tool_slot(ItemData.Tool.HOE))
		npc.interact(_player)
		await _dialog_done()
	_talks += 1
	if not was_met:
		_first("%s 처음 만남" % npc.data.id)
	if WinterDays.can_start_dongji() and npc.data.id == &"sol":
		pass
	if Festivals.is_on() and npc.data.id == Festivals.HOST and Festivals.has_played():
		_first("축제 놀거리 %s" % Festivals.today().get("id", ""))


func _gift_for(d: NpcData) -> int:
	if not Relationships.can_gift(d.id):
		return -1
	for want in [d.loved, d.liked]:
		for i in Inventory.SIZE:
			var it := Inventory.item_at(i)
			if it and String(it.id) in want:
				# 부탁에 쓸 것은 남긴다
				var needed := 0
				for r in Requests.active:
					if r["item"] == it.id:
						needed += int(r["count"])
				if Inventory.count_of(it.id) > needed:
					return i
	return -1


func _bau(did: PackedStringArray) -> void:
	var order: Array[StringName] = [&"watering_can", &"hoe", &"axe", &"pickaxe"]
	for id in order:
		var spec := PlayerState.next_upgrade(id)
		if spec.is_empty():
			continue
		var cost := PlayerState.upgrade_cost(id)
		var reserve := 400 if GameClock.season != GameClock.Season.WINTER else 0
		if PlayerState.money < cost + reserve:
			continue
		await _buy_mats(spec["mat"], PlayerState.materials_needed(id))
		if PlayerState.can_upgrade(id) and PlayerState.upgrade_tool(id):
			did.append("손보기 %s %d단계" % [id, PlayerState.tool_level(id)])
			_first("도구 손보기 %s %d단계" % [id, PlayerState.tool_level(id)])
			return
	# 스프링클러: 밭이 커지면 여덟 개까지
	var have := Inventory.count_of(&"sprinkler") + _grid_sprinklers()
	while have < 8 and PlayerState.money > 1200:
		await _buy_mats(&"wood", 5)
		await _buy_mats(&"stone", 5)
		if not PlayerState.craft(&"sprinkler"):
			break
		have += 1
		did.append("스프링클러 만듦")
		_first("스프링클러 만듦")
	# 온실
	if not Buildings.is_built(Buildings.GREENHOUSE) and not Buildings.is_pending(Buildings.GREENHOUSE):
		var b: Dictionary = Buildings.LIST[Buildings.GREENHOUSE]
		if PlayerState.money >= int(b["cost"]) + 1500:
			for mat: StringName in b["items"]:
				await _buy_mats(mat, int(b["items"][mat]))
			if Buildings.order(Buildings.GREENHOUSE):
				did.append("온실 맡김")
				_first("온실 맡김")


# ---------------------------------------------------------------- 마을 살이(편지·강아지·요리·꾸미기·마을 가꾸기·사귀기)

var _letters_read := 0
var _cooked := {}
var _ate_food := 0
var _decor_placed := 0
var _donated := 0
var _pet_days := 0
var _noodles := 0
var _bouquet_date := ""
var _propose_date := ""
var _wedding_date := ""
const DECOR_ORDER: Array[StringName] = [&"deco_cairn", &"deco_scarecrow", &"deco_lantern", &"deco_sotdae", &"deco_jangdok", &"deco_pyeongsang"]
const DECOR_SPOTS: Array[Vector2i] = [Vector2i(-11, -2), Vector2i(-9, -2), Vector2i(-13, 0), Vector2i(-11, 1), Vector2i(-2, -6), Vector2i(-13, 3), Vector2i(-9, 1), Vector2i(-12, -5)]


## 아침: 우체통 편지, 강아지, 가마솥
func _life_morning(did: PackedStringArray) -> void:
	var farm := World.current_scene()
	var unread := Mail.unread()
	if unread > 0:
		var box := farm.get_node_or_null("Props/Mailbox")
		if box:
			await _walk_to_node(box)
		for i in Mail.inbox.size():
			if not Mail.inbox[i]["read"] or Mail.has_attachment(i):
				Mail.open_letter(i)
		_letters_read += unread
		did.append("편지 %d" % unread)
		_first("편지 읽음")
	if Pet.adopted and not Pet.petted_today:
		if not Pet.named():
			Pet.set_name_index(0)
		var dogs := farm.find_children("*", "PetDog", true, false)
		if not dogs.is_empty():
			await _walk_to_node(dogs[0])
			dogs[0].interact(_player)
			await _dialog_done()
			if Pet.petted_today:
				_pet_days += 1
				_first("강아지 쓰다듬음")
	# 요리: 안 만들어 본 것 먼저, 하루 두 번까지(재료가 있을 때)
	var made := 0
	var order: Array = Cooking.known.keys()
	order.sort_custom(func(a: StringName, b: StringName) -> bool: return int(Cooking.cooked.get(a, 0)) < int(Cooking.cooked.get(b, 0)))
	for r: StringName in order:
		if made >= 2:
			break
		# 부탁에 쓸 재료는 남긴다
		var needed_for_request := false
		for q in Requests.active:
			if (Cooking.RECIPES[r] as Dictionary).has(q["item"]):
				needed_for_request = true
		if needed_for_request or not Cooking.can_cook(r):
			continue
		var pot := farm.get_node_or_null("Props/Cauldron")
		if pot and made == 0:
			await _walk_to_node(pot)
		if Cooking.cook(r):
			made += 1
			_cooked[r] = int(_cooked.get(r, 0)) + 1
			_first("요리 %s" % r)
	if made > 0:
		did.append("요리 %d" % made)
	# 꾸미기 물건을 마당에 놓는다
	for id: StringName in DECOR_ORDER:
		if Inventory.count_of(id) <= 0:
			continue
		for spot: Vector2i in DECOR_SPOTS:
			if Decorations.can_place(spot, id, 0, _grid):
				Decorations.place(spot, id, 0, _grid)
				Inventory.remove_item(id, 1)
				_decor_placed += 1
				did.append("꾸미기 %s" % id)
				_first("마당 꾸미기 %s" % id)
				break


## 기력이 적으면 가방의 요리를 먹는다(작물보다 요리 먼저)
func _eat_if_tired(did: PackedStringArray) -> void:
	if PlayerState.energy > PlayerState.max_energy * 0.35:
		return
	for i in Inventory.SIZE:
		var it := Inventory.item_at(i)
		if it and it.kind == ItemData.Kind.FOOD and PlayerState.eat(i):
			_ate_food += 1
			did.append("먹음 %s" % it.id)
			_first("요리 먹음")
			return


## 마을: 꽃다발·나무 기러기, 마을 가꾸기, 꾸미기 물건 만들기
func _life_town(did: PackedStringArray) -> void:
	var town := World.current_scene()
	# 가장 친한 결혼 후보
	var best: NpcData = null
	for npc: NpcData in Relationships.npcs.values():
		if npc.marriageable and (best == null or Relationships.points_of(npc.id) > Relationships.points_of(best.id)):
			best = npc
	var who: Npc = null
	for n: Npc in town.get_node("Npcs").get_children():
		if best and n.data.id == best.id and n.visible:
			who = n
	if who and not Romance.is_married():
		var key := ""
		if Romance.partner == &"" and Relationships.hearts(best.id) >= Romance.DATE_HEARTS:
			if Inventory.count_of(Romance.BOUQUET) == 0 and ItemDB.shop_items().has(ItemDB.item(Romance.BOUQUET)):
				await _buy_mats(Romance.BOUQUET, 1)
			key = "bouquet"
		elif Romance.partner == best.id and not Romance.engaged and Relationships.hearts(best.id) >= Romance.PROPOSE_HEARTS:
			if Inventory.count_of(Romance.GEESE) == 0 and PlayerState.money > 4000:
				await _buy_mats(&"wood", 30)
				PlayerState.craft(Romance.GEESE)
			key = "geese"
		var item_id := Romance.BOUQUET if key == "bouquet" else Romance.GEESE
		var slot := _slot_of(item_id)
		if key != "" and slot >= 0:
			await _walk_to_node(who)
			_hold(slot)
			who.interact(_player)
			await _dialog_done()
			if key == "bouquet" and Romance.partner == best.id:
				_bouquet_date = GameClock.format_date()
				did.append("꽃다발 → %s" % best.id)
				_first("사귀기 %s" % best.id)
			elif key == "geese" and Romance.engaged:
				_propose_date = GameClock.format_date()
				did.append("청혼 → %s" % best.id)
				_first("청혼 %s" % best.id)
			Inventory.select(_tool_slot(ItemData.Tool.HOE))
	# 마을 가꾸기: 쓰고 남는 돈을 맡긴다
	var pid := TownProjects.current()
	if TownProjects.unlocked() and pid != &"":
		var reserve := 6000 if GameClock.season != GameClock.Season.WINTER else 3000
		var spare := PlayerState.money - reserve
		if spare > 1000:
			_donated += TownProjects.give_money(pid, spare)
		if TownProjects.money_left(pid) == 0:
			for mat: StringName in TownProjects.LIST[pid]["items"]:
				await _buy_mats(mat, TownProjects.items_left(pid, mat))
			TownProjects.give_items(pid)
		if TownProjects.finished.has(pid):
			did.append("마을 가꾸기 %s" % pid)
			_first("마을 가꾸기 %s" % pid)
	# 꾸미기 물건: 돈이 넉넉하면 하나씩
	if PlayerState.money > 9000 and Decorations.count() + _decor_in_bag() < DECOR_ORDER.size():
		for id: StringName in DECOR_ORDER:
			if Decorations.placed.values().any(func(e: Dictionary) -> bool: return e["id"] == id) or Inventory.count_of(id) > 0:
				continue
			var c: Dictionary = PlayerState.CRAFTS[id]
			for mat: StringName in c["items"]:
				await _buy_mats(mat, int(c["items"][mat]))
			if PlayerState.craft(id):
				did.append("만듦 %s" % id)
				break
			# 재료(섬유 등)를 살 수 없어 못 만들면 다음 것으로


func _decor_in_bag() -> int:
	var n := 0
	for id: StringName in DECOR_ORDER:
		n += Inventory.count_of(id)
	return n


## 밭에 놓인 스프링클러 수(마을에 있으면 농장 밭 저장에서 센다)
func _grid_sprinklers() -> int:
	return _placed_sprinklers


func _buy_mats(id: StringName, need: int) -> void:
	var short := need - Inventory.count_of(id)
	if short <= 0:
		return
	var it := ItemDB.item(id)
	if it == null or it.buy_price <= 0:
		return
	_dialogs.call("_buy", it, short, func() -> void: pass)
	await _frames(1)


func _shop(did: PackedStringArray) -> void:
	if GameClock.minutes >= 17 * 60 or GameClock.minutes < 9 * 60:
		return
	var stock := ItemDB.shop_stock(GameClock.season, GameClock.day)
	var left := 28 - GameClock.day
	var best: ItemData = null
	var best_score := 0.0
	for it in stock:
		if it.kind != ItemData.Kind.SEED:
			continue
		var crop := ItemDB.crop(it.crop_id)
		if crop == null:
			continue
		var grow := 0
		for s in crop.stage_days:
			grow += s
		var greenhouse_only := GameClock.season == GameClock.Season.WINTER
		if not greenhouse_only and grow > left - 1:
			continue
		var product := ItemDB.item(crop.product_id)
		var price := ItemDB.shop_price(it)
		var harvests := 1 + (maxi(0, (left - grow) / crop.regrow_days) if crop.regrow_days > 0 else 0)
		var score := float(product.sell_price * harvests * crop.harvest_count - price) / float(mini(left, grow if crop.regrow_days == 0 else left))
		if score > best_score:
			best_score = score
			best = it
	if best == null:
		return
	var free := _free_cap
	var price := ItemDB.shop_price(best)
	var budget := int(PlayerState.money * 0.6)
	var count := mini(free, budget / maxi(price, 1))
	if count <= 0:
		return
	_dialogs.call("_buy", best, count, func() -> void: pass)
	await _frames(1)
	_bought[best.id] = int(_bought.get(best.id, 0)) + count
	_free_cap -= count
	_shopping_days += 1
	did.append("삼 %s×%d" % [best.id, count])
	_first("씨앗 삼 %s" % best.id)


## 오늘 물을 줄 수 있는 만큼 남은 밭 칸
func _free_field() -> int:
	var planted := 0
	var free := 0
	for c in _field_cells():
		if _grid.has_crop(c):
			planted += 1
		elif _grid.debris_at(c) == &"" and not _grid.is_water(c) and not _grid.has_sprinkler(c):
			if GameClock.season != GameClock.Season.WINTER or _grid.in_greenhouse(c):
				free += 1
	# 물 줄 기력: 칸당 2(손본 물뿌리개는 여러 칸) — 기력의 70%까지
	var reach := PlayerState.reach(&"watering_can")
	var cap := int(PlayerState.max_energy * 0.7 / 2.0 * maxf(1.0, reach * 0.8)) + _grid_sprinkler_cells()
	for s in Inventory.slots:
		if not s.is_empty() and ItemDB.item(s["id"]).kind == ItemData.Kind.SEED:
			planted += int(s["count"])
	return maxi(0, mini(free, cap - planted))


func _grid_sprinkler_cells() -> int:
	var n := 0
	for c in _field_cells():
		if _grid.has_sprinkler(c):
			n += 4
	return n


## 보통 플레이어처럼 낚시한다: 입질에 0.35초 만에 누르고, 감을 때는 네 번 중 세 번 초록 칸에서 누른다.
func _fish_until(end_minutes: int) -> int:
	var rod := _slot_of(Fishing.ROD)
	if rod < 0 or World.location != &"farm":
		return 0
	await _walk_to(FarmPond.fishing_spot())
	_player.global_position = FarmPond.fishing_spot()
	_player.face_direction(FarmPond.dock_dir())
	await _frames(2)
	var got := 0
	while GameClock.minutes < end_minutes and _has_energy(Fishing.ENERGY) and Fishing.left_today() > 0:
		rod = _hold(_slot_of(Fishing.ROD))
		var kinds0 := Fishing.kinds()
		var bag0 := Inventory.slots.duplicate(true)
		_player.use_tool()
		await _frames(2)
		if _player.fishing == null:
			_fail("낚시를 시작하지 못함")
			break
		_casts += 1
		var frames := 2
		while _player.fishing and _player.fishing.state != FishingSession.State.BITE:
			await get_tree().process_frame
			frames += 1
		if _player.fishing == null:
			_advance(frames / 60.0)
			break
		await _frames(21)
		frames += 21
		_player.use_tool()
		await _frames(2)
		frames += 2
		if _rng.randf() < 0.75:
			var z: Vector2 = _player.fishing.zone() if _player.fishing else Vector2.ZERO
			while _player.fishing and _player.fishing.is_reeling() and not (_player.fishing.marker() > z.x + 0.02 and _player.fishing.marker() < z.y - 0.02):
				await get_tree().process_frame
				frames += 1
		else:
			var wait := _rng.randi_range(5, 90)
			await _frames(wait)
			frames += wait
		if _player.fishing:
			_player.use_tool()
		while _player.fishing:
			await get_tree().process_frame
			frames += 1
		_advance(frames / 60.0)
		if Inventory.slots != bag0:
			got += 1
			_fish_caught += 1
			for i in Inventory.SIZE:
				var it := Inventory.item_at(i)
				if it and Fishing.FISH.has(it.id) and (bag0[i].is_empty() or int(bag0[i].get("count", 0)) < Inventory.count_at(i)):
					_fish_value += it.sell_price
					if not _fish_first.has(it.id):
						_fish_first[it.id] = GameClock.format_date()
					break
		else:
			_fish_missed += 1
		if Fishing.kinds() > kinds0:
			_first("새 물고기: %s" % Fishing.records.keys().back())
	if got > 0:
		_fish_days += 1
		_first("첫 낚시")
	return got


func _forage(loc: StringName) -> int:
	var scene := World.current_scene()
	var n := 0
	for spot: Node in scene.find_children("*", "ForageSpot", true, false):
		if spot.is_queued_for_deletion():
			continue
		await _walk_to_node(spot)
		var before := Inventory.slots.duplicate(true)
		_player.interact()
		await _idle()
		await _dialog_done()
		if Inventory.slots != before:
			n += 1
		else:
			_fail("채집물을 못 주움(%s)" % loc)
	if n > 0:
		_first("첫 채집")
	return n


# ---------------------------------------------------------------- 이동·자기

func _go(loc: StringName) -> void:
	if World.location == loc:
		return
	# 길목까지 걸어간다
	var scene := World.current_scene()
	var exit_node: Node3D = null
	for n in scene.find_children("*", "", true, false):
		if n is LocationExit and n.to == loc:
			exit_node = n
			break
	if exit_node:
		await _walk_to(exit_node.global_position)
	await World.travel(loc, &"from_farm" if loc == &"town" else &"from_town")
	await _wait_location(loc)
	_refs()


func _sleep() -> void:
	if World.location != &"farm":
		await _go(&"farm")
	var door: Node = World.current_scene().get_node_or_null("Props/Door")
	var day0 := GameClock.total_days()
	if door:
		await _walk_to_node(door)
		var target := door.find_children("*", "Interactable", true, false)
		if door.has_method("interact"):
			door.interact(_player)
		elif not target.is_empty():
			target[0].interact(_player)
	await _frames(3)
	if GameClock.total_days() == day0:
		_fail("집 문으로 못 잠(직접 하루를 끝냄)")
		GameClock.end_day(false)
	await _frames(10)
	_first("%s 시작" % ["봄", "여름", "가을", "겨울"][GameClock.season])


func _walk_to_node(n: Node) -> void:
	if n == null or not (n is Node3D):
		return
	await _walk_to((n as Node3D).global_position)


## 길찾기로 거리를 재서 그만큼 시계를 돌리고, 목적지 가까이로 옮긴다.
func _walk_to(target: Vector3) -> void:
	var guide: PathGuide = World.current_scene().get_node_or_null("PathGuide")
	var dist := _player.global_position.distance_to(target)
	if guide:
		var path := guide._find_path(_player.global_position, target)
		if path.size() >= 2:
			dist = 0.0
			for i in path.size() - 1:
				dist += path[i].distance_to(path[i + 1])
		elif dist > 3.0:
			var key := "%s %s" % [World.location, Vector2i(target.x, target.z)]
			_unreachable[key] = int(_unreachable.get(key, 0)) + 1
	_walk_m += dist
	_advance(dist / _player.walk_speed)
	var to := target - _player.global_position
	to.y = 0.0
	var stand := target - to.normalized() * 1.0 if to.length() > 1.0 else _player.global_position
	_player.global_position = Vector3(stand.x, _player.global_position.y, stand.z)
	_player.velocity = Vector3.ZERO
	if to.length() > 0.05:
		_player.face_direction(to.normalized())
	await _frames(1)


func _stand_facing(c: Vector2i) -> void:
	var stand := c + Vector2i(-1, 0)
	for o in STAND_OFFSETS:
		var s := c + o
		if not _grid.has_crop(s) and _grid.debris_at(s) == &"" and not _grid.is_water(s):
			stand = s
			break
	var target := Player.cell_center(stand)
	var dist := _player.global_position.distance_to(target)
	if dist > 0.1:
		_walk_m += dist
		_advance(dist / _player.walk_speed)
	_player.global_position = Vector3(target.x, _player.global_position.y, target.z)
	_player.velocity = Vector3.ZERO
	_face(c, stand)


func _face(c: Vector2i, stand: Vector2i) -> void:
	var d := c - stand
	_player.facing = Vector3(d.x, 0, d.y).normalized()
	_player._update_facing_cell(true)
	_player._update_target()


## 실제 시간(초)만큼 게임 시계를 돌린다(하루 기본 길이 기준).
func _advance(seconds: float) -> void:
	var before := GameClock.minutes
	GameClock.minutes += int(round(seconds * GameClock.default_speed()))
	if GameClock.minutes / 60 != before / 60:
		EventBus.time_changed.emit(GameClock.minutes)


func _wait_until(minutes: int) -> void:
	if GameClock.minutes < minutes:
		GameClock.minutes = minutes
		EventBus.time_changed.emit(GameClock.minutes)
	await _frames(3)


func _wait_location(loc: StringName) -> void:
	for i in 600:
		if World.location == loc and World.current_scene() and World.current_scene().get_node_or_null("Player"):
			break
		await get_tree().process_frame
	await _frames(3)


# ---------------------------------------------------------------- 창 자동 응답

## 창이 열리면 사람처럼 넘기고 고른다: 대사는 넘기고, 고르기는 _policy(없으면 첫째), 확인은 예.
func _autopilot() -> void:
	while true:
		await get_tree().process_frame
		if not is_instance_valid(_dialogs):
			_dialogs = get_tree().get_first_node_in_group(&"dialogs")
		if _dialogs == null or not _dialogs.is_open():
			continue
		var buttons := _dialogs.find_children("*", "Button", true, false).filter(func(b: Button) -> bool: return b.is_visible_in_tree() and b.theme_type_variation == &"ChoiceButton")
		if not buttons.is_empty():
			var opts := PackedStringArray()
			for b: Button in buttons:
				opts.append(b.text)
			_choices_seen[" / ".join(opts)] = true
			var pick := 0
			if _policy.is_valid():
				pick = clampi(int(_policy.call(opts)), 0, opts.size() - 1)
			_dialogs.emit_signal(&"_chosen", pick)
			await _frames(2)
			continue
		if _dialogs.get("_talk_label") != null:
			_dialogs.call("_advance")
			await _frames(2)
			continue
		# 확인 창 등
		_dialogs.emit_signal(&"_closed", true)
		_dialogs.emit_signal(&"_menu_closed", -1)
		await _frames(2)


func _dialog_done() -> void:
	for i in 300:
		await get_tree().process_frame
		# 축제 놀이가 시작됐으면 끝날 때까지(놀이는 저절로 끝난다)
		while is_instance_valid(_player) and _player.playing:
			await get_tree().process_frame
		if not is_instance_valid(_dialogs) or not _dialogs.is_open():
			break
	if is_instance_valid(_dialogs) and _dialogs.is_open():
		_fail("창이 닫히지 않음")
	await _frames(2)
	_policy = Callable()


# ---------------------------------------------------------------- 도우미

func _refs() -> void:
	var scene := World.current_scene()
	_player = scene.get_node("Player")
	_grid = scene.get_node_or_null("FarmGrid")
	_dialogs = get_tree().get_first_node_in_group(&"dialogs")


func _tool_slot(tool: int) -> int:
	for i in Inventory.SIZE:
		var it := Inventory.item_at(i)
		if tool == ItemData.Tool.NONE:
			if it == null:
				return i
		elif it and it.tool == tool:
			return i
	return 0 if tool != ItemData.Tool.NONE else Inventory.SIZE - 1


## 사람처럼 가방에 든 것은 핫바로 옮겨 쥔다(도구가 아닌 칸과 바꾼다). 쥔 칸 번호를 돌려준다.
func _hold(slot: int) -> int:
	if slot < Inventory.HOTBAR_SIZE:
		Inventory.select(slot)
		return slot
	var to := -1
	for i in Inventory.HOTBAR_SIZE:
		if Inventory.item_at(i) == null:
			to = i
			break
	if to < 0:
		for i in range(Inventory.HOTBAR_SIZE - 1, -1, -1):
			var it := Inventory.item_at(i)
			if it and it.tool == ItemData.Tool.NONE and it.kind != ItemData.Kind.SEED:
				to = i
				break
	if to < 0:
		to = Inventory.HOTBAR_SIZE - 1
	Inventory.swap(slot, to)
	_fails["(가방에서 핫바로 옮김)"] = int(_fails.get("(가방에서 핫바로 옮김)", 0)) + 1
	Inventory.select(to)
	return to


func _slot_of(id: StringName) -> int:
	for i in Inventory.SIZE:
		var it := Inventory.item_at(i)
		if it and it.id == id:
			return i
	return -1


func _free_slot_for(id: StringName) -> int:
	for i in Inventory.SIZE:
		var s: Dictionary = Inventory.slots[i]
		if s.is_empty() or (s["id"] == id and int(s["count"]) < 99):
			return i
	return -1


func _has_energy(n: int) -> bool:
	return PlayerState.energy - n >= int(PlayerState.max_energy * KEEP_ENERGY)


func _idle() -> void:
	await _frames(2)
	var guard := 0
	while _player and _player.is_busy() and guard < 400:
		guard += 1
		await get_tree().process_frame
	_advance(0.6)
	await _frames(1)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


var _verbose := OS.get_cmdline_user_args().has("--verbose")
func _dbg(what: String) -> void:
	if _verbose:
		print("[봇] %s %s %s 돈 %d 기력 %d" % [GameClock.format_date(), GameClock.format_time() if GameClock.has_method("format_time") else str(GameClock.minutes), what, PlayerState.money, PlayerState.energy])


func _first(what: String) -> void:
	if _seen.has(what):
		return
	_seen[what] = true
	_firsts.append("%s: %s" % [GameClock.format_date(), what])


func _fail(what: String) -> void:
	_fails[what] = int(_fails.get(what, 0)) + 1
	_first("실패 " + what)


func _hearts() -> String:
	var parts := PackedStringArray()
	for id in Relationships.npcs.keys():
		parts.append("%s %.1f" % [id, Relationships.hearts_f(id)])
	return ", ".join(parts)


func _check_invariants() -> void:
	if PlayerState.money < 0:
		_findings.append("%s 돈이 음수 %d" % [GameClock.format_date(), PlayerState.money])
	if PlayerState.energy < 0 or PlayerState.energy > PlayerState.max_energy:
		_findings.append("%s 기력 범위 밖 %d" % [GameClock.format_date(), PlayerState.energy])
	for i in Inventory.SIZE:
		var s: Dictionary = Inventory.slots[i]
		if not s.is_empty() and (int(s["count"]) <= 0 or ItemDB.item(s["id"]) == null):
			_findings.append("%s 가방 칸 %d 깨짐 %s" % [GameClock.format_date(), i, s])


func _finish() -> void:
	var errs := {}
	for l in _log.lines:
		errs[l] = int(errs.get(l, 0)) + 1
	var out := PackedStringArray()
	out.append("# 한 해 플레이 기록 (봇: 보통 플레이어)\n")
	out.append("- 날 수: %d, 끝 날짜: %s, 돈: %d G, 걸은 거리: %.1f km" % [_days, GameClock.format_date(), PlayerState.money, _walk_m / 1000.0])
	out.append("- 하트: %s" % _hearts())
	out.append("- 일지 목표: %s" % _journal_summary())
	out.append("- 대화 %d번, 선물 %d번, 부탁 %d개, 장본 날 %d, 출하한 종류 %d, 시든 작물 %d, 가방 가득 %d번" % [_talks, _gifts, _requests_done, _shopping_days, _shipped_kinds.size(), _wasted_crops, _bag_full_days])
	out.append("- 18시 전에 할 일이 끝난 날 %d일(평균 %.0f분 남음)" % [_early_sleep_days, float(_idle_minutes) / maxf(1.0, _early_sleep_days)])
	out.append("- 산 씨앗: %s" % str(_bought))
	out.append("- 낚시: %d일, 던짐 %d, 낚음 %d, 놓침 %d, 낚은 물고기 값 %d G, 낚시에 쓴 시간 %d분, 종류 %d/%d" % [_fish_days, _casts, _fish_caught, _fish_missed, _fish_value, _fish_minutes, Fishing.kinds(), Fishing.FISH.size()])
	out.append("- 처음 낚은 날: %s" % str(_fish_first))
	out.append("- 마을 살이: 편지 %d통, 요리 %s(먹음 %d), 국수 %d그릇, 강아지 쓰다듬은 날 %d(하트 %d), 마당 꾸미기 %d개, 마을 가꾸기 맡긴 돈 %d G(마침 %s)" % [_letters_read, str(_cooked), _ate_food, _noodles, _pet_days, Pet.hearts(), _decor_placed, _donated, str(TownProjects.finished.keys())])
	out.append("- 사귀기: 꽃다발 %s, 청혼 %s, 혼례 %s, 배우자 %s" % [_bouquet_date, _propose_date, _wedding_date, Romance.spouse])
	out.append("\n## 오류·경고 (%d종)" % errs.size())
	for k in errs:
		out.append("- %d× %s" % [errs[k], k])
	out.append("\n## 상태 깨짐 (%d)" % _findings.size())
	for f in _findings:
		out.append("- " + f)
	out.append("\n## 실패한 동작")
	for k in _fails:
		out.append("- %d× %s" % [_fails[k], k])
	out.append("\n## 길을 못 찾은 곳")
	for k in _unreachable:
		out.append("- %d× %s" % [_unreachable[k], k])
	out.append("\n## 알림 글 빈도(상위)")
	var tk := _toasts.keys()
	tk.sort_custom(func(a: String, b: String) -> bool: return _toasts[a] > _toasts[b])
	for k in tk.slice(0, 40):
		out.append("- %d× %s" % [_toasts[k], k])
	out.append("\n## 고르기 창에서 본 선택지")
	for k in _choices_seen:
		out.append("- " + k)
	out.append("\n## 처음 겪은 일")
	for f in _firsts:
		out.append("- " + f)
	out.append("\n## 날마다\n\n| 날짜 | 돈 | 변화 | 남은 기력 | 한 일 |\n| --- | --- | --- | --- | --- |")
	out.append_array(_day_rows)
	var text := "\n".join(out)
	if _report_path != "":
		var f := FileAccess.open(_report_path, FileAccess.WRITE)
		f.store_string(text)
	print(text.substr(0, 6000))
	print("PLAYTHROUGH DONE errors=%d findings=%d" % [errs.size(), _findings.size()])
	get_tree().quit(0)


func _journal_summary() -> String:
	return "%d/%d" % [Journal.done.size(), Journal.GOALS.size()]
