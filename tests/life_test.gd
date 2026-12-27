extends Node
## 마을 살이 검사: 편지(Mail), 요리(Cooking), 사귀기·결혼(Romance), 강아지(Pet), 마당 꾸미기(Decorations),
## 마을 가꾸기(TownProjects), 새 주민(윤슬·도담)의 대사와 하트 이야기, 생일.
##   godot --headless --path . res://tests/life_test.tscn

const ROMANCE_KEYS := ["dating", "engaged", "bouquet_yes", "bouquet_early", "bouquet_again", "bouquet_taken",
	"propose_yes", "propose_early", "propose_not_dating", "propose_again", "propose_taken", "wedding_vow",
	"spouse_morning", "spouse_evening", "spouse_rain"]
const RESIDENT_KEYS := ["intro", "day", "rain", "h2", "h4", "h6", "h8", "again", "gift_loved", "gift_liked",
	"gift_neutral", "gift_disliked", "gift_done", "ev_h3", "ev_h6", "ev_h8", "ev_h10", "fest_flower", "fest_melon",
	"fest_harvest", "fest_stars", "kimjang", "dongji", "dongji_got", "birthday", "birthday_gift",
	"day_s0", "day_s1", "day_s2", "day_s3"]

var _failures: PackedStringArray = []


func _ready() -> void:
	Locale.set_language("ko", false)
	World.forced_weather = World.SUNNY
	World.weather = World.SUNNY
	World.auto_continue = true
	World.reset_state()
	_set_date(1, 0, 1)

	_test_content()
	_test_mail()
	_test_cooking()
	_test_romance()
	_test_pet()
	_test_projects()
	_test_birthdays()
	_test_fishing_links()
	_test_year_two()
	_test_big_order()
	_test_save_roundtrip()
	await _test_farm_scene()
	await _test_town_scene()
	_finish()


func _set_date(year: int, season: int, day: int) -> void:
	GameClock.year = year
	GameClock.season = season as GameClock.Season
	GameClock.day = day
	GameClock.minutes = 8 * 60


# ---------------------------------------------------------------- 글

func _test_content() -> void:
	for id: StringName in [&"yunseul", &"dodam"]:
		var npc := Relationships.npc(id)
		_expect(npc != null, "새 주민 %s 이(가) 있다" % id)
		if npc == null:
			continue
		_expect(ResourceLoader.exists(npc.model_path) if "model_path" in npc else true, "%s 모델이 있다" % id)
		for key: String in RESIDENT_KEYS:
			_expect(not Dialogue.lines(id, key).is_empty(), "%s 대사 %s" % [id, key])
		_expect(Relationships.EVENTS.has(id), "%s 하트 이야기 선물" % id)
		_expect(Festivals.SPOTS.has(id), "%s 축제 자리" % id)
	_expect(not Dialogue.lines(&"yunseul", "noodles").is_empty() and not Dialogue.lines(&"yunseul", "closed").is_empty(), "윤슬 국수·영업 끝 대사")
	var candidates := 0
	for npc: NpcData in Relationships.npcs.values():
		_expect(npc.birthday_season >= 0 and npc.birthday_day >= 1, "%s 생일이 있다" % npc.id)
		_expect(not Dialogue.lines(npc.id, "birthday").is_empty() and not Dialogue.lines(npc.id, "birthday_gift").is_empty(), "%s 생일 대사" % npc.id)
		if npc.marriageable:
			candidates += 1
			for key: String in ROMANCE_KEYS:
				_expect(not Dialogue.lines(npc.id, key).is_empty(), "%s 연애 대사 %s" % [npc.id, key])
			for lang: String in ["ko", "en"]:
				for l: String in Dialogue.lines(npc.id, "bouquet_yes", lang):
					_expect(not l.is_empty(), "%s bouquet_yes(%s) 비지 않음" % [npc.id, lang])
	_expect(candidates == 3, "결혼할 수 있는 사람은 셋(미라·윤슬·도담) (%d)" % candidates)
	for id: StringName in [&"bau", &"sol", &"hanul"]:
		_expect(not Relationships.npc(id).marriageable, "%s 은(는) 결혼 후보가 아니다" % id)
	for key: String in ["bouquet_no", "propose_no"]:
		_expect(not Dialogue.lines(&"_any", key).is_empty(), "결혼 후보가 아닌 사람의 대답 %s" % key)
	for key: String in ["wedding_open", "wedding_close"]:
		_expect(not Dialogue.lines(&"sol", key).is_empty(), "솔이 혼례를 연다 (%s)" % key)
	# 편지 글: 부치는 모든 편지에 글이 있다
	var ids: Array[StringName] = [&"welcome", &"dodam_hello", &"birthday_tomorrow", &"pet_coming", &"dating_letter",
		&"wedding_invite", &"wedding_thanks", &"project_intro", &"dodam_gift"]
	for s in 4:
		ids.append(StringName("season_seeds_%d" % s))
	for f: Dictionary in Festivals.FESTIVALS.values():
		ids.append(StringName("festival_%s" % f["id"]))
	for r: StringName in Cooking.RECIPES:
		ids.append(StringName("recipe_%s" % r))
		_expect(ItemDB.item(r) != null and ItemDB.item(r).kind == ItemData.Kind.FOOD, "요리 %s 아이템" % r)
		for need: StringName in Cooking.RECIPES[r]:
			_expect(ItemDB.item(need) != null, "요리 %s 재료 %s 가 있다" % [r, need])
	for p: StringName in TownProjects.ORDER:
		ids.append(StringName("project_%s" % p))
	for id in ids:
		_expect(Mail.has_letter_text(id), "편지 글 %s" % id)
	# 바우가 만드는 꾸미기·기러기
	for id: StringName in [&"wooden_geese", &"deco_lantern", &"deco_scarecrow", &"deco_cairn", &"deco_sotdae", &"deco_jangdok", &"deco_pyeongsang"]:
		_expect(PlayerState.CRAFTS.has(id), "바우가 %s 을(를) 만든다" % id)
		var it := ItemDB.item(id)
		_expect(it != null and it.icon != null, "%s 아이콘" % id)
		if it and it.kind == ItemData.Kind.DECOR:
			_expect(ResourceLoader.exists(it.model_path), "%s 모델" % id)
			_expect(it.sell_price == 0, "%s 은(는) 팔지 않는다" % id)


# ---------------------------------------------------------------- 편지

func _test_mail() -> void:
	World.reset_state()
	_set_date(1, 0, 2)  # 둘째 날 아침
	Mail._morning()
	_expect(Mail.inbox.size() == 2 and Mail.unread() == 2, "둘째 날 아침 편지 두 통 (%d)" % Mail.inbox.size())
	var welcome := -1
	for i in Mail.inbox.size():
		if Mail.inbox[i]["id"] == &"welcome":
			welcome = i
	_expect(welcome >= 0, "환영 편지가 왔다")
	var money0 := PlayerState.money
	var got := Mail.open_letter(welcome)
	_expect(PlayerState.money == money0 + 200 and got.contains("200"), "환영 편지에 200G (%s)" % got)
	_expect(not Mail.has_attachment(welcome), "첨부는 한 번만 받는다")
	Mail.open_letter(welcome)
	_expect(PlayerState.money == money0 + 200, "다시 열어도 돈이 늘지 않는다")
	_expect(Mail.title_of(Mail.inbox[welcome]).contains("환영"), "제목이 나온다")
	# 같은 날 다시 아침이 와도 같은 편지는 다시 오지 않는다
	Mail._morning()
	_expect(Mail.inbox.size() == 2, "같은 편지는 한 번만")
	# 축제 이틀 전 초대장, 생일 전날 알림
	_set_date(1, 1, 18)
	Mail._morning()
	_expect(Mail.inbox[0]["id"] == &"festival_melon", "수박 잔치 이틀 전 초대장")
	Relationships.add_points(&"mira", 10)
	_set_date(1, 0, 10)  # 미라 생일(봄 11일) 전날
	Mail._morning()
	_expect(Mail.inbox[0]["id"] == &"birthday_tomorrow" and Mail.body_of(Mail.inbox[0]).contains("미라"), "생일 전날 알림에 이름이 들어간다")
	_expect(not Mail.body_of(Mail.inbox[0]).contains("("), "조사가 바르게 붙는다: %s" % Mail.title_of(Mail.inbox[0]))
	# 넷째 주: 마을 가꾸기 부탁
	_set_date(1, 0, TownProjects.UNLOCK_DAY + 1)
	Mail._morning()
	var intro := Mail.inbox.filter(func(x: Dictionary) -> bool: return x["id"] == &"project_intro")
	_expect(intro.size() == 1 and TownProjects.unlocked(), "넷째 주 첫날 솔의 마을 가꾸기 편지")
	_expect(Mail.from_of(intro[0]) == "솔" if intro.size() == 1 else false, "보낸 사람은 솔")
	# 영어
	Locale.set_language("en", false)
	_expect(intro.size() == 1 and Mail.title_of(intro[0]).contains("village"), "영어 편지 제목 (%s)" % (Mail.title_of(intro[0]) if intro.size() == 1 else ""))
	Locale.set_language("ko", false)


# ---------------------------------------------------------------- 요리

func _test_cooking() -> void:
	World.reset_state()
	_set_date(1, 0, 5)
	_expect(Cooking.known.is_empty(), "처음엔 아는 요리가 없다")
	Relationships.talk(&"yunseul")
	Mail._morning()
	_set_date(1, 0, 6)
	Mail._morning()
	var idx := -1
	for i in Mail.inbox.size():
		if Mail.inbox[i]["id"] == &"recipe_potato_pancake":
			idx = i
	_expect(idx >= 0, "윤슬을 만난 다음 날 감자전 요리법 편지")
	if idx >= 0:
		_expect(Mail.from_of(Mail.inbox[idx]) == "윤슬", "보낸 사람은 윤슬")
		Mail.open_letter(idx)
	_expect(Cooking.knows(&"potato_pancake"), "편지를 열면 요리법을 배운다")
	_expect(not Cooking.can_cook(&"potato_pancake"), "재료가 없으면 못 만든다")
	Inventory.add_item(&"potato", 2)
	var t0 := GameClock.minutes
	_expect(Cooking.cook(&"potato_pancake"), "감자 둘로 감자전을 만든다")
	_expect(Inventory.count_of(&"potato") == 0 and Inventory.count_of(&"potato_pancake") == 1, "재료를 쓰고 음식이 가방에")
	_expect(GameClock.minutes == t0 + Cooking.COOK_MINUTES, "30분이 흐른다")
	var food := ItemDB.item(&"potato_pancake")
	_expect(PlayerState.eat_energy(food) == food.energy and food.energy > 0, "요리는 정해진 기력을 채운다 (%d)" % PlayerState.eat_energy(food))
	_expect(food.sell_price > ItemDB.item(&"potato").sell_price * 2, "요리는 재료보다 비싸다")
	# 음식 선물: 싫어하지 않으면 좋아함 이상
	var r := Relationships.gift(&"bau", &"potato_pancake")
	_expect(r == &"liked" or r == &"loved", "음식 선물은 좋아한다 (%s)" % r)
	# 다른 주민 4하트 요리법
	Relationships.add_points(&"hanul", Balance.data.points_per_heart * 4)
	_expect(Mail.was_sent(&"recipe_watermelon_punch", ["hanul"]), "하늘 4하트 수박화채 요리법")
	# 윤슬 10하트 혜택: 가끔 하나 더
	Relationships.perks[&"cook_extra"] = true
	var extra := 0
	for i in 40:
		Inventory.add_item(&"potato", 2)
		Cooking.cook(&"potato_pancake")
		if Cooking.last_extra:
			extra += 1
		Inventory.remove_item(&"potato_pancake", Inventory.count_of(&"potato_pancake"))
		GameClock.minutes = 8 * 60
	_expect(extra > 0 and extra < 30, "비법 혜택으로 가끔 하나 더 (%d/40)" % extra)
	Relationships.perks.erase(&"cook_extra")


# ---------------------------------------------------------------- 사귀기·결혼

func _test_romance() -> void:
	World.reset_state()
	_set_date(1, 1, 3)
	var per := Balance.data.points_per_heart
	_expect(not Romance.bouquet_on_sale(), "처음엔 꽃다발을 팔지 않는다")
	_expect(not ItemDB.shop_items().has(ItemDB.item(Romance.BOUQUET)), "잡화점 목록에 꽃다발이 없다")
	Relationships.add_points(&"yunseul", per * 7)
	_expect(Romance.bouquet_on_sale(), "결혼 후보가 7하트면 꽃다발을 판다")
	_expect(ItemDB.shop_items().has(ItemDB.item(Romance.BOUQUET)), "잡화점에 꽃다발이 들어온다")
	_expect(Romance.give_bouquet(&"bau") == "bouquet_no", "바우에게는 꽃다발을 줄 수 없다")
	_expect(Romance.give_bouquet(&"yunseul") == "bouquet_early", "8하트 전에는 이르다")
	Relationships.add_points(&"yunseul", per)
	_expect(Romance.give_geese(&"yunseul") == "propose_not_dating", "사귀기 전 청혼은 안 된다")
	_expect(Romance.give_bouquet(&"yunseul") == "bouquet_yes" and Romance.partner == &"yunseul", "8하트에 꽃다발: 사귄다")
	_expect(Romance.give_bouquet(&"yunseul") == "bouquet_again", "또 주면 이미 받았다고 한다")
	Relationships.add_points(&"mira", per * 9)
	_expect(Romance.give_bouquet(&"mira") == "bouquet_taken", "한 번에 한 사람만")
	_expect(Romance.give_geese(&"mira") == "propose_not_dating", "사귀지 않는 사람에게 청혼은 안 된다")
	_expect(Romance.give_geese(&"yunseul") == "propose_early", "10하트 전 청혼은 이르다")
	Relationships.add_points(&"yunseul", per * 3)
	_expect(Relationships.hearts(&"yunseul") == 10, "10하트")
	_expect(Romance.give_geese(&"yunseul") == "propose_yes" and Romance.engaged, "10하트에 나무 기러기: 약혼")
	_expect(Romance.days_to_wedding() == Romance.WEDDING_AFTER, "사흘 뒤 혼례 (%d)" % Romance.days_to_wedding())
	_expect(Mail.was_sent(&"wedding_invite", ["yunseul", Romance.wedding_day]), "혼례 안내 편지")
	var l := {"id": &"wedding_invite", "args": ["yunseul", Romance.wedding_day]}
	_expect(Mail.body_of(l).contains("여름 6일") and Mail.body_of(l).contains("윤슬과의"), "안내 편지에 날짜와 이름 (%s)" % Mail.body_of(l).get_slice("\n", 2))
	_expect(not Romance.wedding_today(), "아직 혼례 날이 아니다")
	# 혼례 날을 놓치면 다음 날로 미룬다
	_set_date(1, 1, 7)
	Romance._morning()
	_expect(Romance.wedding_day == GameClock.total_days(), "놓친 혼례는 다음 날로 미룬다")
	_expect(Romance.wedding_today(), "오늘이 혼례 날")
	# 축제 날은 피한다
	var fest := Romance._wedding_day_from(1 * GameClock.DAYS_PER_SEASON + 19)  # 여름 20일 = 수박 잔치
	_expect(fest == 1 * GameClock.DAYS_PER_SEASON + 20, "축제 날은 혼례를 하루 미룬다 (%d)" % fest)
	Romance.finish_wedding()
	_expect(Romance.is_married() and Romance.spouse == &"yunseul" and Romance.partner == &"", "혼례를 마치면 부부")
	_expect(Romance.give_bouquet(&"dodam") == "bouquet_taken" and Romance.give_geese(&"mira") == "propose_taken", "결혼 뒤에는 꽃다발·청혼을 받지 않는다")
	# 배우자 일과: 아침·저녁엔 농장, 낮엔 마을
	var steps := Romance.farm_steps(Relationships.npc(&"yunseul"), false)
	_expect(steps[0].begins_with("06:20 FarmPorch") and steps[steps.size() - 1].ends_with("FarmDoor inside"), "농장 일과 %s" % ", ".join(steps))
	for who: StringName in [&"mira", &"yunseul", &"dodam"]:
		for rain: bool in [false, true]:
			var st := Romance.farm_steps(Relationships.npc(who), rain)
			var ordered := true
			for i in range(1, st.size()):
				ordered = ordered and st[i].substr(0, 5) > st[i - 1].substr(0, 5)
			_expect(ordered, "%s 농장 일과 시간 순서 (%s)" % [who, ", ".join(st)])
	var town := Romance.town_steps(Relationships.npc(&"yunseul"), false)
	var gate := false
	for s: Dictionary in town:
		if s["inside"]:
			gate = s["to"] == &"TownGate"
	_expect(gate, "마을 일이 끝나면 집(농장) 쪽 길로 떠난다")
	# 아침 도움: 여러 날 중 하루는 돕는다
	Cooking.learn(&"potato_pancake")
	var helped := {}
	for d in range(8, 28):
		_set_date(1, 1, d)
		Romance._morning()
		if Romance.help_today != "":
			helped[Romance.help_today] = true
	_expect(helped.size() >= 2, "배우자가 아침마다 이것저것 돕는다 (%s)" % ", ".join(helped.keys()))


# ---------------------------------------------------------------- 강아지

func _test_pet() -> void:
	World.reset_state()
	_set_date(1, 0, Pet.ARRIVE_DAY)  # 하루 전
	Pet._morning()
	Mail._morning()
	_expect(not Pet.adopted and Mail.was_sent(&"pet_coming"), "강아지가 오기 전날 도담의 편지")
	_set_date(1, 0, Pet.ARRIVE_DAY + 1)
	Pet._morning()
	_expect(Pet.adopted and not Pet.named(), "봄 8일 강아지가 온다")
	_expect(Pet.pet() and not Pet.pet(), "하루 한 번 쓰다듬는다")
	Pet.set_name_index(1)
	_expect(Pet.pet_name() == "콩이", "이름 짓기")
	Pet.affection = Pet.FIND_FROM
	var found := 0
	for d in range(10, 28):
		_set_date(1, 0, d)
		Pet._morning()
		if Pet.found_today != &"":
			found += 1
			_expect(Pet.take_found() != "" and Pet.found_today == &"", "물어 온 것을 받는다")
	_expect(found > 0, "정이 들면 가끔 채집물을 물어 온다 (%d)" % found)


# ---------------------------------------------------------------- 마을 가꾸기·마당

func _test_projects() -> void:
	World.reset_state()
	_set_date(1, 0, 5)
	_expect(not TownProjects.unlocked(), "넷째 주 전에는 마을 가꾸기가 없다")
	_set_date(1, 1, 1)
	_expect(TownProjects.current() == &"flowers", "첫 가꾸기는 꽃밭")
	PlayerState.money = 5000
	_expect(TownProjects.give_money(&"flowers", 1000) == 1000 and TownProjects.money_left(&"flowers") == 11000, "1,000G 맡기기")
	_expect(TownProjects.give_money(&"flowers", 99999) == 4000 and PlayerState.money == 0, "가진 만큼만 맡긴다")
	PlayerState.money = 20000
	TownProjects.give_money(&"flowers", 99999)
	_expect(TownProjects.money_left(&"flowers") == 0 and not TownProjects.is_funded(&"flowers"), "돈만으로는 끝나지 않는다")
	Inventory.add_item(&"wood", 40)
	Inventory.add_item(&"fiber", 30)
	Relationships.add_points(&"mira", 10)
	var p0 := Relationships.points_of(&"mira")
	TownProjects.give_items(&"flowers")
	_expect(TownProjects.finished.has(&"flowers") and not TownProjects.is_built(&"flowers"), "다 모이면 다음 날 짓는다")
	_expect(Relationships.points_of(&"mira") - p0 == TownProjects.THANKS_POINTS, "만난 주민들이 고마워한다")
	_set_date(1, 1, 2)
	_expect(TownProjects.is_built(&"flowers") and TownProjects.current() == &"gate", "다음 날 꽃밭이 생기고 솟대 차례")
	# 마당 꾸미기
	Decorations.reset()
	var grid := FarmGrid.new()
	_expect(not Decorations.can_place(Vector2i(2, 2), &"deco_lantern", 0, grid), "밭에는 놓을 수 없다")
	_expect(Decorations.place(Vector2i(-4, 6), &"deco_pyeongsang", 0, grid), "마당에 평상(2x2)")
	_expect(not Decorations.can_place(Vector2i(-3, 7), &"deco_lantern", 0, grid), "겹쳐 놓을 수 없다")
	_expect(Decorations.anchor_at(Vector2i(-3, 7)) == Vector2i(-4, 6), "평상이 네 칸을 차지한다")
	_expect(not Decorations.can_place(Vector2i(30, 0), &"deco_lantern", 0, grid), "마당 밖은 안 된다")
	Decorations.place(Vector2i(-6, 6), &"deco_lantern", 0, grid)
	_expect(Decorations.count() == 2 and Decorations.kinds() == 2, "두 가지 꾸미기")
	_expect(Decorations.rotate(Vector2i(-6, 6), grid), "돌리기")
	_expect(Decorations.take(Vector2i(-6, 6)) == &"deco_lantern" and Inventory.count_of(&"deco_lantern") == 1, "가방에 다시 넣기")
	# 연못이 넓어지기 전 저장: 이제 물이 된 칸의 물건은 곁의 빈 마당 칸으로 옮긴다
	for c: Vector2i in [Vector2i(-4, 6), Vector2i(-3, 6), Vector2i(-4, 7)]:
		grid.water_cells[c] = true
	_expect(Decorations.settle(grid) == 1, "물에 잠긴 물건 하나를 옮긴다")
	var spot: Vector2i = Decorations.placed.keys()[0] if Decorations.placed.size() == 1 else Vector2i(99, 99)
	_expect(Decorations.placed.size() == 1 and spot.distance_to(Vector2i(-4, 6)) <= 3.0, "가까운 자리로 옮긴다 (%s)" % spot)
	var dry := true
	for c in Decorations.cells_of(spot, &"deco_pyeongsang", 0):
		dry = dry and not grid.is_water(c)
	_expect(dry, "옮긴 자리는 물이 아니다")
	_expect(Decorations.settle(grid) == 0, "다시 부르면 옮길 것이 없다")
	grid.free()


func _test_birthdays() -> void:
	World.reset_state()
	var mira := Relationships.npc(&"mira")
	_set_date(1, mira.birthday_season, mira.birthday_day)
	var p0 := Relationships.points_of(&"mira")
	Relationships.gift(&"mira", &"strawberry")
	var bday := Relationships.points_of(&"mira") - p0
	_set_date(1, mira.birthday_season, mira.birthday_day + 1)
	Relationships._start_of_day()
	Relationships.gifted_today.clear()
	var p1 := Relationships.points_of(&"mira")
	Relationships.gift(&"mira", &"strawberry")
	var normal := Relationships.points_of(&"mira") - p1
	_expect(normal > 0 and bday == normal * Relationships.BIRTHDAY_MULT, "생일 선물은 세 배 (%d / %d)" % [bday, normal])


func _test_fishing_links() -> void:
	World.reset_state()
	Fishing.rod_given = true
	_set_date(1, Fishing.CONTEST_SEASON, Fishing.CONTEST_DAY - 2)
	Mail._morning()
	_expect(Mail.inbox.size() > 0 and Mail.inbox[0]["id"] == &"fish_contest", "낚시 대회 이틀 전 윤슬의 안내")
	_set_date(1, Fishing.CONTEST_SEASON, Fishing.CONTEST_DAY)
	Fishing.record(&"crucian_carp", 28)
	Fishing.record(&"pale_chub", 12)
	_expect(Fishing.contest_best == 28 and Fishing.contest_fish == &"crucian_carp", "대회 날 가장 큰 물고기를 적는다")
	_set_date(1, Fishing.CONTEST_SEASON, Fishing.CONTEST_DAY + 1)
	var money0 := PlayerState.money
	Fishing._contest_morning()
	_expect(Fishing.contest_best == 0 and Mail.inbox[0]["id"] == &"fish_contest_result", "다음 날 아침 결과 편지")
	var body := Mail.body_of(Mail.inbox[0])
	_expect(body.contains("붕어 28cm") and body.contains("2등을"), "결과 편지에 물고기·크기·등수 (%s)" % body.get_slice("\n", 2))
	Mail.open_letter(0)
	_expect(PlayerState.money - money0 == 1000, "2등 상금 1,000G")
	_expect(Fishing.contest_rank(45) == 0 and Fishing.contest_rank(10) == 2, "등수 나누기")
	# 윤슬의 물고기 부탁
	_set_date(1, 1, 1)
	_expect(Requests.fish_products().size() >= 3, "여름에 부탁할 물고기 (%d)" % Requests.fish_products().size())
	var fish_asked := 0
	for t in range(0, 200):
		var r := Requests.make_request(t)
		if r.get("npc", &"") == &"yunseul" and Fishing.FISH.has(r["item"]):
			fish_asked += 1
			_expect(int(r["count"]) >= 2 and int(r["reward"]) >= 150, "물고기 부탁 개수·보상 (%s %d개 %dG)" % [r["item"], r["count"], r["reward"]])
			break
	_expect(fish_asked > 0, "윤슬이 물고기를 부탁한다")
	_set_date(1, 3, 5)
	_expect(Requests.fish_products().map(func(i: ItemData) -> StringName: return i.id) == [&"smelt"], "겨울엔 빙어만")
	Fishing.rod_given = false
	_expect(Requests.fish_products().is_empty(), "낚싯대가 없으면 물고기를 부탁하지 않는다")


func _test_year_two() -> void:
	World.reset_state()
	for npc: NpcData in Relationships.npcs.values():
		_expect(Dialogue.lines(npc.id, "y2").size() >= 2, "%s 두 번째 해 대사" % npc.id)
		for key in ["y2_s0", "y2_s1", "y2_s2", "y2_s3", "y3"]:
			_expect(not Dialogue.lines(npc.id, key).is_empty(), "%s 대사 %s" % [npc.id, key])
	_set_date(2, 0, 1)
	Mail._morning()
	var ann := Mail.inbox.filter(func(x: Dictionary) -> bool: return x["id"] == &"anniversary")
	_expect(ann.size() == 1, "두 번째 봄 첫날 솔의 감사 편지")
	var y1 := Requests.make_request(GameClock.DAYS_PER_SEASON * 4 - 28)
	var y2 := Requests.make_request(GameClock.DAYS_PER_SEASON * 4)
	_expect(not y2.is_empty() and int(y2["reward"]) >= 170, "두 번째 해 부탁은 더 크다 (%s %d개 %dG)" % [y2.get("item", ""), y2.get("count", 0), y2.get("reward", 0)])
	_expect(not y1.is_empty(), "첫해 부탁")
	# 축제는 해마다 달라진다
	_expect(FestivalGame.dance_of(1) != FestivalGame.dance_of(2) and FestivalGame.dance_of(2) != FestivalGame.dance_of(3) and FestivalGame.dance_of(3) != FestivalGame.dance_of(4), "해마다 장단이 바뀐다")
	_expect(FestivalGame.rival(&"bau", 9) < 7.9, "이웃 기록은 잘 뱉으면 넘을 수 있는 만큼만 는다 (%.2f)" % FestivalGame.rival(&"bau", 9))
	for id: StringName in Festivals.LATER:
		_expect(tr(Festivals.LATER[id]) != "", "두 번째 해 축제 말 %s" % id)


## 두 번째 해부터 계절마다 붙는 큰 주문: 나눠서 건네기, 다 채우면 돈·호감도·선물 편지, 못 채우면 모은 만큼 값.
func _test_big_order() -> void:
	World.reset_state()
	_set_date(1, 0, 3)
	Requests.on_new_day()
	_expect(Requests.big.is_empty(), "첫해에는 큰 주문이 없다")
	for season in 4:
		World.reset_state()
		_set_date(2, season, 2)
		Requests.on_new_day()
		_expect(Requests.big.is_empty(), "계절 %d: 둘째 날에는 아직 없다" % season)
		_set_date(2, season, 3)
		Requests.on_new_day()
		var big := Requests.big
		_expect(not big.is_empty() and (big["parts"] as Array).size() == 3, "계절 %d: 셋째 날 큰 주문이 붙는다" % season)
		var names := {}
		for p: Dictionary in big["parts"]:
			names[p["item"]] = true
			_expect(ItemDB.item(p["item"]) != null, "계절 %d: 물건 %s" % [season, p["item"]])
			_expect(not Fishing.FISH.has(p["item"]) and not Cooking.RECIPES.has(p["item"]), "낚싯대·요리법이 없으면 물고기·요리를 부탁하지 않는다 (%s)" % p["item"])
			for it: ItemData in ItemDB.items.values():
				var c := ItemDB.crop(it.crop_id) if it.kind == ItemData.Kind.SEED else null
				if c and c.product_id == p["item"]:
					_expect(c.seasons.has(season) and c.total_days() <= 14 and it.shop_until_day > 1, "계절 %d: %s 은(는) 그 계절에 길러 낼 수 있다" % [season, p["item"]])
		_expect(names.size() == 3, "계절 %d: 물건 셋이 서로 다르다" % season)
		_expect(int(big["reward"]) >= Requests.BIG_REWARD_MIN, "계절 %d: 보상 %d" % [season, big["reward"]])
		_expect(Requests.big_line() != "" and ItemDB.item(Requests.big_gift()) != null, "계절 %d: 부탁하는 말과 선물" % season)
		_expect(ResourceLoader.exists(ItemDB.item(Requests.big_gift()).model_path), "계절 %d: 선물 모델" % season)
		_expect(Mail.has_letter_text(StringName("big_thanks_%d" % season)), "계절 %d: 고마움 편지 글" % season)
		_expect(Requests.make_big(season, 2)["parts"][0]["item"] == big["parts"][0]["item"], "같은 해에는 같은 주문")
		_expect(int(Requests.make_big(season, 4)["parts"][0]["count"]) >= int(Requests.BIG[season]["parts"][0].map(func(c: Array) -> int: return c[1]).min() * 1.4), "해가 갈수록 는다")
		# 조금만 건네고, 저장했다 불러오고, 마저 건넨다
		_expect(Requests.give_big() == 0 and Requests.big_ready() == 0, "빈손으로는 건넬 것이 없다")
		var first: Dictionary = big["parts"][0]
		Inventory.add_item(first["item"], 2)
		_expect(Requests.big_ready() == 2 and not Requests.big_can_finish(), "가진 만큼만")
		_expect(Requests.give_big() == 2 and int(Requests.big["parts"][0]["got"]) == 2 and Inventory.count_of(first["item"]) == 0, "조금씩 나눠 건넨다")
		var saved := JSON.parse_string(JSON.stringify(Requests.to_dict())) as Dictionary
		Requests.from_dict(saved)
		_expect(int(Requests.big["parts"][0]["got"]) == 2 and Requests.big["parts"][0]["item"] == first["item"], "저장했다 불러와도 모은 것이 남는다")
		Requests.on_new_day()
		_expect(int(Requests.big["parts"][0]["got"]) == 2, "한 계절에 한 번만 붙는다")
		for p: Dictionary in Requests.big["parts"]:
			Inventory.add_item(p["item"], int(p["count"]) - int(p["got"]) + 1)
		_expect(Requests.big_can_finish(), "다 모으면 채울 수 있다")
		var gift := Requests.big_gift()
		var who: StringName = Requests.big["npc"]
		var reward := Requests.big_reward()
		var money := PlayerState.money
		var points := Relationships.points_of(who)
		Journal.rewards_enabled = false
		Requests.give_big()
		Journal.rewards_enabled = true
		_expect(Requests.big.is_empty() and PlayerState.money == money + reward, "계절 %d: 다 채우면 보상 %d" % [season, reward])
		_expect(Relationships.points_of(who) == points + Requests.BIG_POINTS, "부탁한 사람과 가까워진다")
		_expect(Requests.big_count() == 1 and Requests.big_done.size() == 1, "채운 횟수")
		_set_date(2, season, 4)
		Requests.on_new_day()
		_expect(Requests.big.is_empty(), "채운 뒤 그 계절에는 또 붙지 않는다")
		Mail._morning()
		var at := -1
		for i in Mail.inbox.size():
			if Mail.inbox[i]["id"] == StringName("big_thanks_%d" % season):
				at = i
		_expect(at >= 0, "계절 %d: 다음 날 아침 고마움 편지" % season)
		if at >= 0:
			Mail.open_letter(at)
			_expect(Inventory.count_of(gift) == 1, "계절 %d: 편지에 선물 %s" % [season, gift])
	# 못 채우면 모은 만큼 값을 받는다
	World.reset_state()
	_set_date(2, 0, 5)
	Requests.on_new_day()
	_expect(not Requests.big.is_empty(), "셋째 날을 지나 이어 한 저장에도 붙는다")
	var part: Dictionary = Requests.big["parts"][0]
	Inventory.add_item(part["item"], 3)
	Requests.give_big()
	var before := PlayerState.money
	_set_date(2, 1, 1)
	Requests.on_new_day()
	_expect(Requests.big.is_empty() and PlayerState.money == before + 3 * ItemDB.item(part["item"]).sell_price, "기한을 넘기면 모은 만큼 값을 받는다 (+%d)" % (PlayerState.money - before))
	World.reset_state()


func _test_save_roundtrip() -> void:
	for node: Node in [Mail, Cooking, Romance, Pet, Decorations, TownProjects]:
		var d: Dictionary = node.call("to_dict")
		var j := JSON.parse_string(JSON.stringify(d)) as Dictionary
		node.call("from_dict", j)
		_expect(JSON.stringify(node.call("to_dict")) == JSON.stringify(d), "%s 저장·불러오기 왕복" % node.get("save_key"))


# ---------------------------------------------------------------- 장면

func _test_farm_scene() -> void:
	World.reset_state()
	_set_date(1, 1, 10)
	Pet.adopted = true
	Romance.spouse = &"dodam"
	Romance.married_on = 0
	Decorations.placed[Vector2i(-4, 6)] = {"id": &"deco_jangdok", "rot": 0}
	var farm: Node3D = load("res://scenes/farm.tscn").instantiate()
	add_child(farm)
	await _frames(5)
	for n: String in ["Props/Mailbox", "Props/Cauldron", "Props/Doghouse", "Markers/FarmPorch", "Markers/FarmDoor", "Markers/FarmGate"]:
		_expect(farm.get_node_or_null(n) != null or farm.find_child(n.get_file(), true, false) != null, "농장에 %s" % n)
	_expect(farm.find_children("*", "PetDog", true, false).size() == 1, "농장에 강아지")
	_expect(farm.find_children("*", "DecorPiece", true, false).size() == 1, "마당에 장독대")
	var spouse := false
	for n: Npc in farm.find_children("*", "Npc", true, false):
		if n.data.id == &"dodam":
			spouse = true
	_expect(spouse, "배우자가 농장에 산다")
	farm.queue_free()
	await _frames(3)
	World.reset_state()


func _test_town_scene() -> void:
	World.reset_state()
	_set_date(1, 0, 5)
	TownProjects.finished = {&"flowers": 0, &"gate": 0, &"pavilion": 0}
	var town: Node3D = load("res://scenes/town.tscn").instantiate()
	add_child(town)
	await _frames(5)
	var ids := {}
	for n: Npc in town.find_children("*", "Npc", true, false):
		ids[n.data.id] = true
	_expect(ids.has(&"yunseul") and ids.has(&"dodam"), "마을에 윤슬·도담")
	for m: String in ["NoodleCounter", "NoodleGuest", "PostboxFront", "Pavilion", "SquareWest", "SquareEast"]:
		_expect(town.find_child(m, true, false) != null, "마을 자리 %s" % m)
	town.queue_free()
	await _frames(3)
	World.reset_state()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _expect(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)


func _finish() -> void:
	if _failures.is_empty():
		print("마을 살이 테스트 통과")
		get_tree().quit(0)
	else:
		print("마을 살이 테스트 실패: %d건" % _failures.size())
		get_tree().quit(1)
