class_name FarmSim
extends RefCounted
## 봄 한 철 농사 경제 시뮬레이터. 게임 규칙을 숫자로만 돌려 날마다 돈·기력·심은 칸을 기록한다.
## 같은 봇 전략을 "기준 게임 수치"와 "우리 수치"에 똑같이 돌려 두 곡선을 비교한다(balance_test.gd).
##
## 하루 흐름(게임과 같은 순서)
##   아침: 어제 출하한 값이 들어온다 → 다 자란 작물 수확(기력 0) → 출하
##   낮:   (상점에 가는 날이면) 씨앗 사기 → 빈 칸 갈기(기력) → 심기 → 물주기(기력, 비 오는 날은 생략)
##   밤:   물 받은 작물이 하루 자란다. 계절이 끝나면 남은 작물은 시든다.
## 제약: 돈, 기력(최대 기력 × 전략의 기력 사용률), 시간(하루 현실 초), 땅(밭 칸 수).
## 날마다 무엇이 심기를 막았는지(binding)를 남겨서 "돈에 막히다가 기력에 막히는" 곡선 모양을 비교할 수 있다.

## 작물 한 종: {id, seed, sell, days, regrow, extra, from_day, to_day}
var crops: Array[Dictionary] = []
var rules := {
	"start_money": 500, "start_crop": &"", "start_seeds": 15,
	"max_energy": 270, "tool_energy": 2, "water_capacity": 40,
	"seconds_per_game_minute": 0.7, "rain_chance": 0.183,
	"fixed_weather": {}, "field_tiles": 192, "season_days": 28,
}
## 행동 하나에 드는 현실 초(게임의 동작 길이 + 옆 칸으로 옮기는 시간).
var action_seconds := {"till": 0.9, "plant": 1.2, "water": 1.0, "harvest": 1.2}
## 하루 고정 시간: 아침 이동, 물 채우러 가기(한 번), 상점 다녀오기.
var overhead_seconds := {"morning": 20.0, "refill": 10.0, "shop": 120.0}

var _rng := RandomNumberGenerator.new()


## 전략: name, energy_use(0~1), reinvest(0~1), policy("cheapest"|"best"), shop_every(일), skip_water_every(일, 0=안 빼먹음), season_aware(bool)
static func strategies() -> Array[Dictionary]:
	return [
		# 농사는 조금만: 기력 30%, 싼 씨앗, 4일에 한 번 장보기, 일주일에 하루는 물을 깜빡한다.
		{"name": "casual", "energy_use": 0.3, "reinvest": 0.6, "policy": "cheapest", "shop_every": 4, "skip_water_every": 7, "season_aware": false},
		# 보통: 기력 절반은 농사, 나머지는 탐험·사람 만나기. 3일에 한 번 장보기.
		{"name": "normal", "energy_use": 0.5, "reinvest": 0.8, "policy": "best", "shop_every": 3, "skip_water_every": 0, "season_aware": true},
		# 효율: 기력 90%를 농사에, 매일 장보고 번 돈을 다 다시 심는다.
		{"name": "efficient", "energy_use": 0.9, "reinvest": 1.0, "policy": "best", "shop_every": 1, "skip_water_every": 0, "season_aware": true},
	]


## 날마다 기록 [{day, money, earned, planted, watered, energy_used, seconds_used, binding, rain}]
func run(strategy: Dictionary, seed_value: int = 7) -> Array[Dictionary]:
	_rng.seed = seed_value
	var days: int = rules["season_days"]
	var money: int = rules["start_money"]
	var pending_income := 0
	var earned := 0
	var spent := 0
	var tilled := 0  # 갈아 둔 빈 칸 수
	var plots: Array[Dictionary] = []  # {crop, age, harvests}
	var seeds := {}  # crop id -> 개수
	if rules["start_crop"] != &"":
		seeds[rules["start_crop"]] = rules["start_seeds"]
	var log: Array[Dictionary] = []
	var kinds := {}  # 거둔 작물 종류
	var energy_budget := int(rules["max_energy"] * strategy["energy_use"])
	var tool: int = rules["tool_energy"]
	var day_seconds: float = 20.0 * 60.0 * float(rules["seconds_per_game_minute"])

	for day in range(1, days + 1):
		var rain := _weather(day)
		money += pending_income
		earned += pending_income
		pending_income = 0
		var energy := 0
		var seconds: float = overhead_seconds["morning"]
		var binding := "none"

		# 수확
		var still: Array[Dictionary] = []
		for p in plots:
			var c := _crop(p["crop"])
			if p["age"] >= c["days"]:
				var count := 1.0 + float(c["extra"])  # 덤은 기대값으로 센다
				pending_income += int(round(c["sell"] * count))
				kinds[p["crop"]] = true
				seconds += action_seconds["harvest"]
				if c["regrow"] > 0:
					p["age"] = c["days"] - c["regrow"]
					p["harvested"] = true
					still.append(p)
				else:
					tilled += 1
			else:
				still.append(p)
		plots = still

		# 씨앗 사기: 기력이 매일 물을 줄 수 있는 칸 수와 땅 안에서, 돈(재투자 비율)만큼 산다.
		var money_short := false
		var spent_before := spent
		# first_day: 그날부터 심을 수 있다(계절 중간에 다 지은 온실 등)
		var first_day := int(rules.get("first_day", 1))
		var shop_day: bool = day >= first_day and (day - first_day) % int(strategy["shop_every"]) == 0
		if strategy.has("plan"):
			# 정해진 장보기 목록(재현 검사용): {날: {작물: 개수}}
			shop_day = false
			var order: Dictionary = strategy["plan"].get(day, {})
			for id: StringName in order:
				var cost := int(order[id]) * int(_crop(id)["seed"])
				if cost <= money:
					money -= cost
					spent += cost
					seeds[id] = int(seeds.get(id, 0)) + int(order[id])
		var choices := -1
		if shop_day:
			seconds += overhead_seconds["shop"]
			choices = viable_choices(day)
			var pick := _choose(strategy, day)
			if not pick.is_empty():
				var cap := mini(int(rules["field_tiles"]), _sustainable_tiles(energy_budget, tool))
				var held := 0
				for id: StringName in seeds:
					held += int(seeds[id])
				var want := maxi(cap - plots.size() - held, 0)
				var afford := int(money * float(strategy["reinvest"])) / int(pick["seed"])
				var n := mini(afford, want)
				money_short = afford < want
				if n > 0:
					money -= n * int(pick["seed"])
					spent += n * int(pick["seed"])
					seeds[pick["id"]] = int(seeds.get(pick["id"], 0)) + n

		# 심기(빈 칸 → 없으면 새로 갈기). 오늘 심고 물까지 줄 기력·시간이 있어야 심는다.
		var water_cost := 0 if rain else tool
		for id: StringName in seeds.keys():
			var c := _crop(id)
			while int(seeds[id]) > 0 and binding == "none":
				if strategy["season_aware"] and day + int(c["days"]) > days:
					break
				var till_cost := 0 if tilled > 0 else tool
				if energy + till_cost + (plots.size() + 1) * water_cost > energy_budget:
					binding = "energy"
					break
				if plots.size() >= int(rules["field_tiles"]):
					binding = "land"
					break
				var t: float = action_seconds["plant"] + (action_seconds["till"] if till_cost > 0 else 0.0)
				if seconds + t + (plots.size() + 1) * (0.0 if rain else action_seconds["water"]) > day_seconds:
					binding = "time"
					break
				energy += till_cost
				seconds += t
				if tilled > 0:
					tilled -= 1
				plots.append({"crop": id, "age": 0})
				seeds[id] = int(seeds[id]) - 1
		if binding == "none" and money_short:
			binding = "money"
		# 물을 다 주고도 기력이 거의 남지 않으면(5% 미만) 기력이 한계다.
		if binding == "none" and plots.size() * tool > energy_budget * 0.95:
			binding = "energy"

		# 물주기
		var watered := 0
		var skip := int(strategy["skip_water_every"]) > 0 and day % int(strategy["skip_water_every"]) == 0
		if not rain and not skip:
			for p in plots:
				if energy + tool > energy_budget or seconds + action_seconds["water"] > day_seconds:
					break
				energy += tool
				seconds += action_seconds["water"]
				p["watered"] = true
				watered += 1
			seconds += ceilf(float(watered) / float(rules["water_capacity"])) * overhead_seconds["refill"]

		# 밤
		for p in plots:
			if rain or p.get("watered", false):
				p["age"] += 1
			p["watered"] = false

		log.append({
			"day": day, "money": money, "spent_today": spent - spent_before, "earned": earned, "planted": plots.size(), "watered": watered,
			"energy_used": energy, "seconds_used": int(seconds), "binding": binding, "rain": rain,
			"income_today": pending_income, "kinds": kinds.size(), "choices": choices, "energy_budget": energy_budget,
			"day_seconds": int(day_seconds),
		})
	# 마지막 날 밤에 출하한 값까지 더한 시즌 합계
	log[-1]["season_total"] = earned + pending_income
	log[-1]["money_end"] = money + pending_income
	log[-1]["profit"] = earned + pending_income - spent
	# 계절이 끝나 한 번도 거두지 못하고 시든 작물의 씨앗값(다시 자라는 작물이 한 번이라도 열렸으면 뺀다)
	var lost := 0
	for p in plots:
		if not p.get("harvested", false):
			lost += int(_crop(p["crop"])["seed"])
	log[-1]["withered_seed_value"] = lost
	log[-1]["spent_total"] = spent
	return log


## 그날 살 만한 씨앗 수: 남은 기간 동안 칸·날 당 이익이 가장 좋은 것의 80% 이상인 작물(손해 보는 것은 빼고).
## 1이면 정답이 하나뿐인 날, 많을수록 고를 거리가 있는 날.
func viable_choices(day: int) -> int:
	var scores: Array[float] = []
	for c in crops:
		if day < int(c["from_day"]) or day > int(c["to_day"]):
			continue
		var remaining: int = rules["season_days"] - day + 1
		var harvests := _harvests(c, remaining)
		if harvests == 0:
			continue
		var occupied: float = float(c["days"]) + float(maxi(harvests - 1, 0) * int(c["regrow"]))
		var score := (harvests * float(c["sell"]) * (1.0 + float(c["extra"])) - float(c["seed"])) / maxf(occupied, 1.0)
		if score > 0.0:
			scores.append(score)
	if scores.is_empty():
		return 0
	var best: float = scores.max()
	return scores.filter(func(s: float) -> bool: return s >= best * 0.8).size()


## 오늘 살 작물. cheapest: 가장 싼 씨앗. best: 남은 기간 동안 칸·날 당 이익이 가장 큰 씨앗.
func _choose(strategy: Dictionary, day: int) -> Dictionary:
	var best := {}
	var best_score := -INF
	for c in crops:
		if day < int(c["from_day"]) or day > int(c["to_day"]):
			continue
		var remaining: int = rules["season_days"] - day + 1
		var harvests := _harvests(c, remaining)
		if strategy["season_aware"] and harvests == 0:
			continue
		var score: float
		if strategy["policy"] == "cheapest":
			score = -float(c["seed"])
		else:
			var occupied: float = float(c["days"]) + float(maxi(harvests - 1, 0) * int(c["regrow"]))
			score = (harvests * float(c["sell"]) * (1.0 + float(c["extra"])) - float(c["seed"])) / maxf(occupied, 1.0)
		if score > best_score:
			best_score = score
			best = c
	return best


## remaining = 오늘 포함 남은 날. 오늘 심으면 (오늘 + days)일 아침에 처음 거둔다.
static func _harvests(c: Dictionary, remaining: int) -> int:
	var first_gap := remaining - 1 - int(c["days"])
	if first_gap < 0:
		return 0
	if int(c["regrow"]) <= 0:
		return 1
	return 1 + first_gap / int(c["regrow"])


## 기력으로 매일 물을 줄 수 있는 칸 수. 새로 갈 칸의 기력을 조금 남겨 둔다(90%).
static func _sustainable_tiles(energy_budget: int, tool: int) -> int:
	return int(energy_budget * 0.9) / maxi(tool, 1)


func _weather(day: int) -> bool:
	var fixed: Dictionary = rules["fixed_weather"]
	if fixed.has(day):
		return fixed[day] == &"rain"
	if day == 1:
		return false
	return _rng.randf() < float(rules["rain_chance"])


func _crop(id: StringName) -> Dictionary:
	for c in crops:
		if c["id"] == id:
			return c
	return {}


# ---------------------------------------------------------------- 수치 묶음 만들기

## 기준 게임: tests/balance/reference/ 의 CSV.
static func from_reference() -> FarmSim:
	var sim := FarmSim.new()
	var f := FileAccess.open("res://tests/balance/reference/stardew_spring_y1.csv", FileAccess.READ)
	var header := f.get_csv_line()
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < header.size():
			continue
		var r := {}
		for i in header.size():
			r[header[i]] = row[i]
		sim.crops.append({
			"id": StringName(r["id"]), "seed": int(r["seed"]), "sell": int(r["sell"]), "days": int(r["days"]),
			"regrow": int(r["regrow"]), "extra": float(r["extra"]), "from_day": int(r["from_day"]), "to_day": int(r["to_day"]),
		})
	var rules_file := FileAccess.open("res://tests/balance/reference/stardew_rules.csv", FileAccess.READ)
	rules_file.get_csv_line()
	var kv := {}
	while not rules_file.eof_reached():
		var row := rules_file.get_csv_line()
		if row.size() >= 2:
			kv[row[0]] = row[1]
	sim.rules["start_money"] = int(kv["start_money"])
	sim.rules["start_crop"] = &"parsnip"
	sim.rules["start_seeds"] = int(kv["start_seeds"])
	sim.rules["max_energy"] = int(kv["max_energy"])
	sim.rules["tool_energy"] = int(kv["tool_energy"])
	sim.rules["water_capacity"] = int(kv["water_capacity"])
	sim.rules["seconds_per_game_minute"] = float(kv["seconds_per_game_minute"])
	sim.rules["rain_chance"] = float(kv["spring_rain_chance"])
	sim.rules["fixed_weather"] = {1: &"sunny", 2: &"sunny", 3: &"rain", 4: &"sunny", 5: &"sunny"}
	return sim


## 우리 게임: data/crops, data/items, data/balance 의 실제 값(1년차 봄).
static func from_ours() -> FarmSim:
	return from_ours_season(GameClock.Season.SPRING, Balance.data.start_money, true)


## 우리 게임의 한 계절(봄·여름·가을). 1년차 봄이면 처음 받은 씨앗과 정해 둔 첫 주 날씨로 시작한다.
## 우리 게임의 겨울 온실: 잡화점이 파는 온실 씨앗(봄·여름·가을, 하루만 파는 것 빼고)을 온실 밭(48칸)에 심는다.
## 지붕이 있어 비가 물을 주지 않는다.
static func from_ours_greenhouse_winter(start_money: int) -> FarmSim:
	var sim := from_ours_season(GameClock.Season.WINTER, start_money, false, ItemDB.greenhouse_seeds())
	sim.rules["field_tiles"] = Greenhouse.CELLS.size.x * Greenhouse.CELLS.size.y
	sim.rules["rain_chance"] = 0.0
	return sim


static func from_ours_season(season: int, start_money: int, first_spring: bool, seeds: Array[ItemData] = []) -> FarmSim:
	var sim := FarmSim.new()
	var b := Balance.data
	for it: ItemData in (seeds if not seeds.is_empty() else ItemDB.shop_items(season, 99)):
		if it.kind != ItemData.Kind.SEED:
			continue
		var c := ItemDB.crop(it.crop_id)
		var product := ItemDB.item(c.product_id)
		sim.crops.append({
			"id": c.id, "seed": it.buy_price, "sell": product.sell_price * c.harvest_count, "days": c.total_days(),
			"regrow": c.regrow_days, "extra": c.extra_chance, "from_day": it.shop_from_day, "to_day": it.shop_until_day,
		})
	sim.rules["start_money"] = start_money
	if first_spring:
		var start: Dictionary = b.start_seeds
		for id: StringName in start:
			sim.rules["start_crop"] = ItemDB.item(id).crop_id
			sim.rules["start_seeds"] = int(start[id])
	sim.rules["max_energy"] = b.max_energy
	sim.rules["tool_energy"] = b.tool_energy
	sim.rules["water_capacity"] = b.water_capacity
	# 실제 게임의 기본 하루 길이(메뉴 "하루 길이" 보통)
	sim.rules["seconds_per_game_minute"] = b.seconds_per_game_minute / float(GameClock.DAY_LENGTHS[GameClock.DEFAULT_DAY_LENGTH])
	sim.rules["rain_chance"] = b.rain_chance[season]
	sim.rules["fixed_weather"] = b.first_spring_weather if first_spring else {}
	return sim
