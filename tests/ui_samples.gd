extends Object
## 창마다 그럴듯한 내용을 채워 여는 곳. 화면 캡처(screenshot --ui=이름)와 창 크기 검사(ui_fit_test)가 같이 쓴다.

const NAMES := ["summary", "crop", "year", "faint", "social", "confirm", "choose", "menu", "settings", "mail", "letter", "cooking", "projects", "controls", "board", "bag", "ship", "chest", "crafts", "journal", "upgrades", "buildings", "upgrades3", "winter_shop", "toast"]


static func open(what: String, dialogs: Node, farm: Node) -> void:
	match what:
		"summary":
			dialogs.call("show_day_summary", {
				"date": "봄 5일", "lines": [
					{"name": "순무", "count": 12, "subtotal": 420},
					{"name": "마늘", "count": 3, "subtotal": 180},
				], "total": 600, "money": 1240, "weather": "맑음", "tomorrow": "비",
			})
		"crop":
			# 축제에 낼 작물 고르기: --location=town --season=2 --day=22 --time=12 --ui=crop (수박 잔치는 --season=1 --day=20)
			for id: StringName in [&"potato", &"pumpkin", &"corn", &"watermelon"]:
				Inventory.add_item(id, 2)
			Inventory.select(0)
			(farm.get_node("Npcs/sol") as Npc).call("_festival_crop", dialogs, Festivals.today()["id"])
		"year":
			# 한 해를 보낸 새해 아침의 돌아보기 창
			GameClock.year = 2
			GameClock.season = GameClock.Season.SPRING
			GameClock.day = 1
			Journal.rewards_enabled = false
			for e: Array in [[&"strawberry", 214], [&"tomato", 180], [&"corn", 96], [&"pumpkin", 74], [&"turnip", 60]]:
				EventBus.item_shipped.emit(e[0], e[1])
			Journal.total_earned = 86420
			for f in [&"crucian_carp", &"carp", &"smelt"]:
				for k in 9:
					Fishing.record(f, 18 + k * 4)
			Requests.done_count = 17
			Cooking.cooked = {&"potato_pancake": 12, &"grilled_corn": 5}
			for id: StringName in Relationships.npcs:
				Relationships.met[id] = true
			Relationships.add_points(&"mira", 1700)
			Festivals.played = {"1:0": 0.92, "1:1": true, "1:3": 1.0}
			EventBus.show_year_review.emit(YearBook.review())
		"faint":
			dialogs.call("show_day_summary", {
				"date": "봄 6일", "passed_out": true, "lost": 124, "lines": [],
				"total": 0, "money": 1116, "weather": "비", "tomorrow": "맑음",
			})
		"social":
			Relationships.talk(&"mira")
			Relationships.met[&"bau"] = true
			dialogs.call("open_social")
		"confirm":
			dialogs.call("confirm", dialogs.tr("오늘은 이만 잘까요?"), dialogs.tr("잠자기"), dialogs.tr("더 있기"))
		"choose":
			var npc := Relationships.npc(&"mira")
			dialogs.call("choose", npc, dialogs.tr("어서 와요! 뭐가 필요해요?"), PackedStringArray([dialogs.tr("물건 사기"), dialogs.tr("이야기하기"), dialogs.tr("선물하기")]))
		"menu":
			dialogs.call("open_menu")
		"settings":
			dialogs.call("open_settings")
		"mail":
			for id: StringName in [&"welcome", &"dodam_hello", &"recipe_potato_pancake", &"festival_flower"]:
				Mail.send(id, 0, ["yunseul"] if id == &"recipe_potato_pancake" else [])
			Mail.open_letter(Mail.inbox.size() - 1)
			dialogs.call("open_mail")
		"letter":
			Mail.send(&"recipe_potato_pancake", 0, ["yunseul"], {"recipe": &"potato_pancake"})
			dialogs.call("_letter", 0)
		"cooking":
			for r: StringName in [&"potato_pancake", &"grilled_corn", &"braised_carp", &"roasted_sweet_potato"]:
				Cooking.learn(r)
			Inventory.add_item(&"potato", 4)
			Inventory.add_item(&"sweet_potato", 1)
			Inventory.add_item(&"wood", 3)
			dialogs.call("open_cooking")
		"projects":
			PlayerState.money = 15000
			Inventory.add_item(&"wood", 22)
			TownProjects.given[&"flowers"] = {"money": 7000, "items": {&"fiber": 30}}
			dialogs.call("open_projects", Relationships.npc(&"sol"))
		"controls":
			dialogs.call("open_controls")
		"board":
			# 붙이는 날 둘을 지나 부탁 두 개, 하나는 건넬 수 있게
			for d in [1, 8]:
				GameClock.day = d
				Requests.on_new_day()
			Inventory.add_item(Requests.active[0]["item"], int(Requests.active[0]["count"]))
			# --year=2: 큰 주문도, 조금 모은 채로
			if GameClock.year >= 2:
				GameClock.day = 9
				Requests.on_new_day()
				var part: Dictionary = Requests.big["parts"][0]
				part["got"] = int(part["count"]) / 2
				Requests.big["parts"][2]["got"] = Requests.big["parts"][2]["count"]
				Inventory.add_item(part["item"], 5)
			dialogs.call("open_board")
		"bag", "ship":
			for id in [&"turnip", &"carrot", &"wood", &"stone", &"fiber", &"potato", &"garlic_seeds", &"strawberry", &"cauliflower", &"tomato_seeds", &"pumpkin"]:
				Inventory.add_item(id, 7)
			Inventory.swap(1, 9)
			if what == "ship":
				var bin := World.current_scene().get_node_or_null("Props/ShippingBin")
				bin.call("ship_slot", 5)
				dialogs.call("open_bag", bin)
			else:
				dialogs.call("open_bag")
		"chest", "crafts":
			var chest := World.current_scene().get_node_or_null("Props/StorageChest")
			for id in [&"turnip", &"carrot", &"wood", &"stone", &"fiber", &"potato"]:
				Inventory.add_item(id, 9)
			chest.call("add", &"wood", 120)
			chest.call("add", &"stone", 45)
			chest.call("add", &"strawberry", 14)
			chest.call("add", &"garlic_seeds", 20)
			if what == "chest":
				dialogs.call("open_chest", chest)
			else:
				PlayerState.money = 600
				dialogs.call("open_crafts", Relationships.npc(&"bau"))
		"journal":
			for id in [&"turnip", &"potato", &"carrot", &"strawberry", &"garlic"]:
				EventBus.item_shipped.emit(id, 12)
			Journal.add_sales(1240)
			for f in [&"crucian_carp", &"carp", &"smelt"]:
				Fishing.record(f, 24)
			dialogs.call("open_journal")
		"upgrades":
			PlayerState.money = 900
			Inventory.add_item(&"wood", 12)
			Inventory.add_item(&"stone", 4)
			PlayerState.tool_levels[&"axe"] = 2
			dialogs.call("open_upgrades", Relationships.npc(&"bau"))
		"buildings":
			PlayerState.money = 16000
			Inventory.add_item(&"wood", 40)
			Inventory.add_item(&"stone", 12)
			dialogs.call("open_buildings", Relationships.npc(&"bau"))
		"upgrades3":
			PlayerState.money = 3500
			Inventory.add_item(&"wood", 25)
			for id in [&"hoe", &"watering_can", &"axe"]:
				PlayerState.tool_levels[id] = 2
			PlayerState.tool_levels[&"pickaxe"] = 3
			dialogs.call("open_upgrades", Relationships.npc(&"bau"))
		"winter_shop":
			GameClock.season = GameClock.Season.WINTER
			Buildings.debug_build(Buildings.GREENHOUSE)
			PlayerState.money = 3000
			dialogs.call("open_shop")
		"toast":
			EventBus.toast.emit(dialogs.tr("돈이 모자라요"))
			EventBus.prompt_changed.emit(dialogs.tr("출하 상자"))
