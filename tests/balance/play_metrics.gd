extends Node
## 난이도 곡선·재미 지표. 헤드리스로 1초 안에 돈다.
##   godot --headless --path . res://tests/balance/play_metrics.tscn -- [--md=docs/play-metrics.md] [--csv=/tmp/play.csv]
##
## 재미는 숫자로 바로 잴 수 없어서, 사람 플레이 테스트에서 재미를 깎는 것으로 알려진 증상을 숫자로 바꿔 본다.
## 봇 세 명(느긋함·보통·효율, FarmSim)이 실제 게임 수치로 1년(봄·여름·가을 농사, 온실을 지었으면 겨울에도 온실 농사)을 보내고,
## 주민과 어울리는 방식 두 가지(다정함·가끔)를 게임 규칙대로 셈한다. 그 결과로:
##   1. 첫 수확까지 날 수(시작이 지루한가)
##   2. 하루 농사일이 하루 시간의 몇 %인가(바쁘기만 한가, 할 일이 없는가) — 주마다 곡선으로
##   3. 무엇에 막히는지의 변화(초반 돈 → 뒤에 기력·땅). 막힘이 바뀌어야 다음 목표(도구·스프링클러)가 생긴다
##   4. 새 목표·보상 사이 간격(가장 긴 빈 구간). 할 일이 끊기는 구간을 찾는다
##   5. 씨앗을 고를 거리(정답이 하나뿐인 날이 많은가)
##   6. 실력 보상(효율 봇 ÷ 느긋한 봇 수익)
##   7. 실수 관용(물을 깜박하고 계절 끝을 생각하지 않는 봇이 잃는 씨앗값)
##   8. 쉬어 가는 날(비 오는 날 수)
##   9. 성장 체감(계절마다 수익이 느는가)
##  10. 돈 쓸 곳(한 해 끝에 남는 돈이 한 번 사는 것들 — 도구 손보기 두 번, 온실 — 보다 너무 많은가)
## 각 항목을 목표 구간과 비교해 통과·주의·벗어남으로 매긴다. 목표 구간은 근거와 함께 BANDS 에 적어 둔다.
## 실패 판정은 하지 않는다(기록용). 사람 플레이 테스트를 대신하지 않고, 어디를 먼저 볼지 알려 준다.

const SEASON_DAYS := 28
## 목표 구간: [통과 아래, 통과 위, 주의 아래, 주의 위] 와 근거
const BANDS := {
	"first_harvest": [1, 5, 1, 7, "스타듀밸리도 첫 수확이 5일째(파스닙 4일). 일주일이 넘으면 첫 보상이 너무 늦다"],
	"chore_vs_ref": [0.9, 1.8, 0.6, 2.2, "보통 봇의 봄 농사일 비율이 같은 조건의 스타듀밸리 수치의 0.9~1.8배. 우리 게임은 광산·낚시처럼 남는 시간을 채울 거리가 적어서 하루를 조금 짧게(10분) 잡는다(tests/balance/day_budget)"],
	"longest_gap": [0, 7, 0, 10, "일주일 넘게 새 목표·보상이 없으면 지루해지기 쉽다"],
	"choices_vs_ref": [0.8, 99.0, 0.6, 99.0, "봄 장보는 날 고를 만한 씨앗(가장 좋은 것의 80% 이상) 수가 스타듀밸리 봄의 0.8배 이상"],
	"novelty_gap": [0, 10, 0, 14, "처음 해 보는 일(첫 수확·새 씨앗·하트 이벤트·축제·일지 목표 등, 되풀이되는 게시판 부탁은 빼고) 사이가 열흘 넘게 비면 할 일이 같은 것만 남는다"],
	"skill_ratio": [2.0, 6.0, 1.5, 8.0, "효율 플레이가 느긋한 플레이의 2~6배를 벌면 잘하면 보상받고, 느긋해도 뒤처지지 않는다"],
	"forgiveness": [0.0, 0.15, 0.0, 0.3, "느긋한 봇이 계절 끝에 시들어 잃는 씨앗값이 쓴 돈의 15% 아래"],
	"rain_days": [3, 7, 2, 9, "계절마다 비 오는 날(물 안 줘도 되는 날)이 3~7일"],
	"growth": [1.0, 99.0, 0.8, 99.0, "보통 봇의 계절 순이익이 봄 → 여름 → 가을로 줄지 않는다"],
	"money_sink": [0.0, 3.0, 0.0, 6.0, "한 해 끝에 남은 돈이 한 번 사는 것(도구 손보기 두 번, 온실, 재료값) 합의 3배 아래"],
}
## 봇이 온실을 맡기는 때: 온실 값 + 재료값 + 이만큼 남을 때(씨앗 살 돈)
const GREENHOUSE_RESERVE := 2000
## 한 사람과 어울리는 방식: 일주일에 마을 가는 날, 그날 말 거는 사람 수, 사람마다 주에 주는 좋아하는 선물, 부탁 들어주는 비율
const SOCIAL := {
	"다정함": {"town_days": 7, "gifts": 2, "requests": 1.0},
	"가끔": {"town_days": 3, "gifts": 1, "requests": 0.5},
}
## 경제 봇과 어울리는 방식 짝
const PAIR := {"casual": "가끔", "normal": "다정함", "efficient": "가끔"}
const NAMES := {"casual": "느긋함", "normal": "보통", "efficient": "효율"}

var _md: PackedStringArray = []


func _ready() -> void:
	Locale.set_language("ko", false)
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"

	var econ := {}
	for st in FarmSim.strategies():
		econ[st["name"]] = _year(st)
	var social := {}
	for name: String in SOCIAL:
		social[name] = _social(SOCIAL[name])
	var calendar := _calendar()
	# 비교 기준: 같은 봇을 스타듀밸리 봄 수치로 돌린 것(tests/balance/reference)
	var ref := {}
	var ref_sim := FarmSim.from_reference()
	for st in FarmSim.strategies():
		var log := ref_sim.run(st, 7)
		for r: Dictionary in log:
			r["time_ratio"] = float(r["seconds_used"]) / maxf(float(r["day_seconds"]), 1.0)
		ref[st["name"]] = log

	var cards: Array[Dictionary] = _score(econ, social, calendar, ref)
	_report(econ, social, calendar, cards)
	if args.has("csv"):
		_write_csv(args["csv"], econ)
	if args.has("md"):
		var f := FileAccess.open(args["md"], FileAccess.WRITE)
		f.store_string("\n".join(_md) + "\n")
		print("썼음: ", args["md"])
	get_tree().quit(0)


# ---------------------------------------------------------------- 경제(1년)

## 봄·여름·가을을 이어서 돌린다(남은 돈을 다음 계절로). 온실 값이 모이면(GREENHOUSE_RESERVE 남기고) 그날 맡기고
## 계절이 끝날 때 값을 낸다. 가을까지 맡겼으면 겨울에 온실 농사를 짓고, 아니면 겨울은 돈이 그대로다.
func _year(st: Dictionary) -> Dictionary:
	var money: int = Balance.data.start_money
	var rows: Array[Dictionary] = []
	var seasons: Array[Dictionary] = []
	var cum := 0
	var kinds := 0
	var gh_cost := greenhouse_cost()
	var ordered := 0
	for s in [GameClock.Season.SPRING, GameClock.Season.SUMMER, GameClock.Season.FALL, GameClock.Season.WINTER]:
		var sim: FarmSim
		if s == GameClock.Season.WINTER:
			# 가을까지 못 맡겼어도 겨울 1일에 돈이 되면 맡긴다(3일부터 심는다).
			var first_day := 1
			if ordered == 0 and money >= gh_cost + GREENHOUSE_RESERVE:
				ordered = s * SEASON_DAYS + 1
				money -= gh_cost
				first_day = 1 + int(Buildings.LIST[Buildings.GREENHOUSE]["days"])
			if ordered == 0:
				break
			sim = FarmSim.from_ours_greenhouse_winter(money)
			sim.rules["first_day"] = first_day
		else:
			sim = FarmSim.from_ours_season(s, money, s == GameClock.Season.SPRING)
		var log := sim.run(st, 7 + s)
		var pay := 0
		for r: Dictionary in log:
			var row := r.duplicate()
			row["season"] = s
			row["gday"] = s * SEASON_DAYS + int(r["day"])
			cum += int(r["income_today"])
			row["cum_income"] = cum
			row["kinds_total"] = kinds + int(r["kinds"])
			row["time_ratio"] = float(r["seconds_used"]) / maxf(float(r["day_seconds"]), 1.0)
			row["energy_ratio"] = float(r["energy_used"]) / maxf(float(Balance.data.max_energy), 1.0)
			row["cash_morning"] = int(r["money"]) + int(r["spent_today"])
			if ordered == 0 and s != GameClock.Season.WINTER and int(row["cash_morning"]) >= gh_cost + GREENHOUSE_RESERVE:
				ordered = int(row["gday"])
				pay = gh_cost
			rows.append(row)
		var last: Dictionary = log[-1]
		kinds += int(last["kinds"])
		seasons.append({"season": s, "profit": last["profit"], "total": last["season_total"], "spent": last["spent_total"],
			"withered": last["withered_seed_value"], "money_end": int(last["money_end"]) - pay,
			"rain": log.filter(func(r: Dictionary) -> bool: return r["rain"]).size()})
		money = int(last["money_end"]) - pay
	return {"rows": rows, "seasons": seasons, "money_end": money, "greenhouse_day": ordered}


## 온실 값: 돈 + 재료(잡화점 값으로)
static func greenhouse_cost() -> int:
	var b: Dictionary = Buildings.LIST[Buildings.GREENHOUSE]
	var total := int(b["cost"])
	for mat: StringName in b["items"]:
		total += int(b["items"][mat]) * ItemDB.item(mat).buy_price
	return total


## 한 번만 사는 것 모두: 도구 손보기 두 번(돈 + 재료) + 온실
static func one_time_sinks() -> int:
	var total := greenhouse_cost()
	for table: Dictionary in [PlayerState.UPGRADES, PlayerState.UPGRADES_3]:
		for id: StringName in table:
			var u: Dictionary = table[id]
			total += int(u["cost"]) + int(u["count"]) * ItemDB.item(u["mat"]).buy_price
	return total


# ---------------------------------------------------------------- 사람과 어울리기

## 주민 넷과 1년 어울리면 언제 2·3·6하트가 되는지(게임 규칙: 말 걸기, 좋아하는 선물, 하루 안 보면 줄어듦,
## 주마다 부탁 하나, 축제 날 덤). 돌려주는 것: {npc: {2: 날, 3: 날, 6: 날}}
func _social(style: Dictionary) -> Dictionary:
	var b := Balance.data
	var liked: int = b.gift_points[&"liked"]
	var pts := {}
	var reached := {}
	var npcs: Array = Relationships.EVENTS.keys()
	for id in npcs:
		pts[id] = 0
		reached[id] = {}
	var req_turn := 0
	for gday in range(1, SEASON_DAYS * 4 + 1):
		var season := (gday - 1) / SEASON_DAYS
		var day := (gday - 1) % SEASON_DAYS + 1
		var weekday := (day - 1) % 7
		var in_town := weekday < int(style["town_days"]) or Festivals.is_day(season, day)
		for id in npcs:
			if in_town:
				pts[id] += b.talk_points
				# 선물은 주 앞쪽 마을 가는 날에 몰아서
				if weekday < int(style["gifts"]):
					pts[id] += liked
			elif b.decay_per_day > 0 and pts[id] < b.decay_stop_hearts * b.points_per_heart:
				pts[id] = maxi(pts[id] - b.decay_per_day, 0)
			if Festivals.is_day(season, day):
				pts[id] += Festivals.TALK_BONUS + Festivals.ALL_BONUS
		# 게시판 부탁: 붙는 날(1·8·15·22일)마다 하나, 들어주면 그 주민에게 점수(번갈아)
		if day in Requests.POST_DAYS:
			req_turn += 1
			if fmod(req_turn * float(style["requests"]), 1.0) < 0.001 or float(style["requests"]) >= 1.0:
				var who: StringName = npcs[req_turn % npcs.size()]
				pts[who] += Requests.POINTS
		for id in npcs:
			var h := int(pts[id]) / b.points_per_heart
			for mark in [2] + Relationships.EVENT_HEARTS:
				if h >= mark and not reached[id].has(mark):
					reached[id][mark] = gday
	return reached


# ---------------------------------------------------------------- 게임 달력(모두에게 같음)

## 날짜마다 새로 생기는 것: 계절, 새 씨앗, 축제, 게시판 부탁
func _calendar() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	for season in 4:
		var base := season * SEASON_DAYS
		out.append({"gday": base + 1, "what": "%s 시작" % GameClock.SEASON_NAMES[season]})
		var new_seeds := ItemDB.shop_items(season, 1).filter(func(it: ItemData) -> bool: return it.kind == ItemData.Kind.SEED).size()
		if new_seeds > 0 and season < 3:
			out.append({"gday": base + 1, "what": "새 씨앗 %d가지" % new_seeds})
		for it: ItemData in ItemDB.shop_items(season, 99):
			if it.kind == ItemData.Kind.SEED and it.shop_from_day > 1:
				out.append({"gday": base + it.shop_from_day, "what": "%s 하루 판매" % tr(it.display_name)})
		if season == GameClock.Season.WINTER:
			out.append({"gday": base + WinterDays.SNOW_FROM_DAY, "what": "눈사람 만들기"})
			out.append({"gday": base + WinterDays.KIMJANG_DAY, "what": "김장 날"})
			out.append({"gday": base + WinterDays.DONGJI_DAY, "what": "동지 팥죽 나르기"})
		var f: Dictionary = Festivals.FESTIVALS[season]
		out.append({"gday": base + int(f["day"]), "what": tr(f["name"])})
		for d in Requests.POST_DAYS:
			out.append({"gday": base + d, "what": "게시판 부탁"})
	return out


# ---------------------------------------------------------------- 점수

## 봇 한 명이 1년 동안 이루는 것(날짜): 경제 목표 + 사람 목표 + 달력
func milestones(e: Dictionary, social_reached: Dictionary, calendar: Array[Dictionary]) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var rows: Array = e["rows"]
	var marks := [
		["첫 수확", func(r: Dictionary) -> bool: return int(r["income_today"]) > 0],
		["스프링클러 살 돈(250G)", func(r: Dictionary) -> bool: return int(r["cash_morning"]) >= 250 and int(r["gday"]) > 1],
		["도끼·곡괭이 손볼 돈(400G)", func(r: Dictionary) -> bool: return int(r["cash_morning"]) >= 400 and int(r["gday"]) > 1],
		["괭이 손볼 돈(600G)", func(r: Dictionary) -> bool: return int(r["cash_morning"]) >= 600],
		["물뿌리개 손볼 돈(800G)", func(r: Dictionary) -> bool: return int(r["cash_morning"]) >= 800],
		["일지: 작물 5가지 출하", func(r: Dictionary) -> bool: return int(r["kinds_total"]) >= 5],
		["일지: 하루 1,000G", func(r: Dictionary) -> bool: return int(r["income_today"]) >= 1000],
		["일지: 출하 10,000G", func(r: Dictionary) -> bool: return int(r["cum_income"]) >= 10000],
	]
	for m in marks:
		for r: Dictionary in rows:
			if m[1].call(r):
				out.append({"gday": r["gday"], "what": m[0]})
				break
	if int(e.get("greenhouse_day", 0)) > 0:
		var d: int = e["greenhouse_day"]
		out.append({"gday": d, "what": "온실 맡김"})
		out.append({"gday": d + int(Buildings.LIST[Buildings.GREENHOUSE]["days"]), "what": "온실 완성"})
		for r: Dictionary in rows:
			if int(r["season"]) == GameClock.Season.WINTER and int(r["income_today"]) > 0:
				out.append({"gday": r["gday"], "what": "일지: 겨울 온실 첫 수확"})
				break
	var all2 := 0
	for id: StringName in social_reached:
		for mark: int in social_reached[id]:
			if mark == 2:
				all2 = maxi(all2, social_reached[id][mark])
				continue
			out.append({"gday": social_reached[id][mark], "what": "%s %d하트 이벤트" % [tr(Relationships.npc(id).display_name), mark]})
	if all2 > 0 and social_reached.values().all(func(r: Dictionary) -> bool: return r.has(2)):
		out.append({"gday": all2, "what": "일지: 모두와 2하트"})
	out.append_array(calendar)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["gday"] < b["gday"])
	return out


static func gaps(ms: Array[Dictionary], last_day: int) -> Dictionary:
	var days: Array[int] = []
	for m in ms:
		if not days.has(int(m["gday"])):
			days.append(int(m["gday"]))
	days.append(last_day + 1)
	var longest := 0
	var at := 0
	for i in range(1, days.size()):
		var g := days[i] - days[i - 1]
		if g > longest:
			longest = g
			at = days[i - 1]
	return {"longest": longest, "from": at, "count": days.size() - 1, "mean": float(last_day) / maxf(days.size() - 1, 1.0)}


func _score(econ: Dictionary, social: Dictionary, calendar: Array[Dictionary], ref: Dictionary) -> Array[Dictionary]:
	var cards: Array[Dictionary] = []
	var normal: Dictionary = econ["normal"]
	var casual: Dictionary = econ["casual"]
	var efficient: Dictionary = econ["efficient"]
	var nrows: Array = normal["rows"]
	# 1. 첫 수확
	var first := 99
	for r: Dictionary in nrows:
		if int(r["income_today"]) > 0:
			first = int(r["gday"])
			break
	var ref_first := 99
	for r: Dictionary in ref["normal"]:
		if int(r["income_today"]) > 0:
			ref_first = int(r["day"])
			break
	cards.append(_card("first_harvest", "첫 수확까지", first, "%d일째 (스타듀 %d일째)" % [first, ref_first]))
	# 2. 하루 농사일 비율(보통 봇, 농사 계절 평균)
	var share := _avg(nrows, "time_ratio")
	var spring_share := _avg(nrows.slice(0, SEASON_DAYS), "time_ratio")
	var ref_share := _avg(ref["normal"], "time_ratio")
	cards.append(_card("chore_vs_ref", "하루 농사일 비율(보통 봇)", spring_share / maxf(ref_share, 0.001),
		"봄 %d%% (스타듀 같은 조건 %d%%), 한 해 %d%%" % [roundi(spring_share * 100.0), roundi(ref_share * 100.0), roundi(share * 100.0)]))
	# 3. 처음 해 보는 일 사이 간격(보통 봇, 되풀이되는 부탁 빼고)
	var novel := milestones(normal, social["다정함"], calendar).filter(func(m: Dictionary) -> bool: return m["what"] != "게시판 부탁")
	var ng := gaps(novel, SEASON_DAYS * 4)
	cards.append(_card("novelty_gap", "처음 해 보는 일 사이 가장 긴 빈 구간(보통 봇)", ng["longest"],
		"%d일(%s부터), 한 해 %d번" % [ng["longest"], _date(ng["from"]), ng["count"]]))
	# 4. 목표 간격(세 봇 중 가장 나쁜 것)
	var worst := {}
	var worst_name := ""
	for name: String in econ:
		var ms := milestones(econ[name], social[PAIR[name]], calendar)
		var g := gaps(ms, SEASON_DAYS * 4)
		if worst.is_empty() or g["longest"] > worst["longest"]:
			worst = g
			worst_name = name
	cards.append(_card("longest_gap", "새 목표·보상 사이 가장 긴 빈 구간", worst["longest"],
		"%d일(%s 봇, %s부터)" % [worst["longest"], NAMES[worst_name], _date(worst["from"])]))
	# 5. 고를 거리
	# 심을 수 있는 게 하나도 없는 계절 끝 날은 뺀다.
	var spring_choice := _choices(econ["efficient"]["rows"].slice(0, SEASON_DAYS))
	var year_choice := _choices(econ["efficient"]["rows"])
	var ref_choice := _choices(ref["efficient"])
	cards.append(_card("choices_vs_ref", "장보는 날 고를 만한 씨앗", spring_choice["avg"] / maxf(ref_choice["avg"], 0.001),
		"봄 평균 %.1f가지 (스타듀 봄 %.1f), 한 해 %.1f가지, 정답이 하나뿐인 날 %d/%d" % [spring_choice["avg"], ref_choice["avg"], year_choice["avg"], year_choice["one"], year_choice["days"]]))
	# 6. 실력 보상
	var ce := _profit(efficient)
	var cc := _profit(casual)
	var ratio := float(ce) / maxf(float(cc), 1.0)
	cards.append(_card("skill_ratio", "실력 보상(효율 ÷ 느긋함 한 해 순이익)", ratio, "%.1f배 (%s G ÷ %s G)" % [ratio, _g(ce), _g(cc)]))
	# 7. 실수 관용
	var lost := 0
	var spent := 0
	for s: Dictionary in casual["seasons"]:
		lost += int(s["withered"])
		spent += int(s["spent"])
	var lost_share := float(lost) / maxf(float(spent), 1.0)
	var ref_last: Dictionary = ref["casual"][-1]
	var ref_lost := float(ref_last["withered_seed_value"]) / maxf(float(ref_last["spent_total"]), 1.0)
	cards.append(_card("forgiveness", "실수 관용(느긋한 봇이 계절 끝에 시들게 한 씨앗값)", lost_share,
		"쓴 돈의 %d%% (%s G, 스타듀 봄 %d%%)" % [roundi(lost_share * 100.0), _g(lost), roundi(ref_lost * 100.0)]))
	# 8. 비 오는 날(농사 계절 평균)
	var rain := 0.0
	for s: Dictionary in normal["seasons"].slice(0, 3):
		rain += int(s["rain"])
	rain /= 3.0
	cards.append(_card("rain_days", "계절마다 비 오는 날", rain, "평균 %.1f일" % rain))
	# 9. 성장 체감
	var ps: Array = normal["seasons"].map(func(s: Dictionary) -> int: return int(s["profit"]))
	var growth := minf(float(ps[1]) / maxf(float(ps[0]), 1.0), float(ps[2]) / maxf(float(ps[1]), 1.0))
	cards.append(_card("growth", "계절마다 수익이 느는가(보통)", growth, "봄 %s → 여름 %s → 가을 %s G" % [_g(ps[0]), _g(ps[1]), _g(ps[2])]))
	# 10. 돈 쓸 곳
	var sinks := one_time_sinks()
	var leftover := float(efficient["money_end"]) / float(sinks)
	cards.append(_card("money_sink", "한 해 끝에 남는 돈 ÷ 한 번 사는 것", leftover,
		"효율 봇 %s G = %.1f배, 보통 봇 %.1f배 (한 번 사는 것 %s G)" % [_g(efficient["money_end"]), leftover, float(normal["money_end"]) / float(sinks), _g(sinks)]))
	return cards


static func _avg(rows: Array, key: String) -> float:
	var t := 0.0
	for r: Dictionary in rows:
		t += float(r[key])
	return t / maxf(rows.size(), 1.0)


## 장보는 날(choices >= 1) 고를 만한 씨앗 수 평균, 하나뿐인 날 수
static func _choices(rows: Array) -> Dictionary:
	var days := rows.filter(func(r: Dictionary) -> bool: return int(r.get("choices", -1)) >= 1)
	var total := 0
	var one := 0
	for r: Dictionary in days:
		total += int(r["choices"])
		if int(r["choices"]) == 1:
			one += 1
	return {"avg": float(total) / maxf(days.size(), 1.0), "one": one, "days": days.size()}


func _card(key: String, label: String, value: float, shown: String) -> Dictionary:
	var b: Array = BANDS[key]
	var status := "벗어남"
	if value >= float(b[0]) and value <= float(b[1]):
		status = "통과"
	elif value >= float(b[2]) and value <= float(b[3]):
		status = "주의"
	return {"key": key, "label": label, "value": value, "shown": shown, "status": status, "why": b[4]}


static func _profit(e: Dictionary) -> int:
	var p := 0
	for s: Dictionary in e["seasons"]:
		p += int(s["profit"])
	return p


static func _date(gday: int) -> String:
	return "%s %d일" % [GameClock.SEASON_NAMES[clampi((gday - 1) / SEASON_DAYS, 0, 3)], (gday - 1) % SEASON_DAYS + 1]


static func _g(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	while s.length() > 3:
		out = "," + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if n < 0 else "") + s + out


# ---------------------------------------------------------------- 출력

func _line(s: String) -> void:
	print(s)
	_md.append(s)


func _report(econ: Dictionary, social: Dictionary, calendar: Array[Dictionary], cards: Array[Dictionary]) -> void:
	var passed := cards.filter(func(c: Dictionary) -> bool: return c["status"] == "통과").size()
	var warned := cards.filter(func(c: Dictionary) -> bool: return c["status"] == "주의").size()
	_line("# 난이도 곡선·재미 지표")
	_line("")
	_line("`tests/balance/play_metrics.gd`가 만든다(봇 시뮬레이션, 실제 게임 수치). 사람 플레이 테스트를 대신하지 않는다:")
	_line("재미를 깎는 것으로 알려진 증상(시작이 지루함, 할 일이 끊김, 정답이 하나뿐, 너무 바쁨, 돈이 남아돎)을 숫자로 바꿔 어디를 먼저 볼지 알려 준다.")
	_line("")
	_line("## 점검표: %d개 중 통과 %d, 주의 %d, 벗어남 %d" % [cards.size(), passed, warned, cards.size() - passed - warned])
	_line("")
	_line("| 항목 | 결과 | 판정 | 목표와 근거 |")
	_line("| --- | --- | --- | --- |")
	for c in cards:
		_line("| %s | %s | %s | %s |" % [c["label"], c["shown"], c["status"], c["why"]])
	_line("")
	_line("## 계절별 순이익(G)")
	_line("")
	_line("| 봇 | 봄 | 여름 | 가을 | 겨울(온실) | 온실 맡긴 날 | 한 해 끝 돈 | 비 온 날(봄·여름·가을) |")
	_line("| --- | --- | --- | --- | --- | --- | --- | --- |")
	for name: String in econ:
		var ss: Array = econ[name]["seasons"]
		var gd: int = econ[name]["greenhouse_day"]
		_line("| %s | %s | %s | %s | %s | %s | %s | %s |" % [NAMES[name], _g(ss[0]["profit"]), _g(ss[1]["profit"]), _g(ss[2]["profit"]),
			_g(ss[3]["profit"]) if ss.size() > 3 else "-", _date(gd) if gd > 0 else "못 지음", _g(econ[name]["money_end"]),
			"·".join(ss.slice(0, 3).map(func(s: Dictionary) -> String: return str(s["rain"])))])
	_line("")
	_line("## 주마다 하루 농사일 비율(하루 현실 시간 중 농사에 드는 몫)")
	_line("")
	var header := "| 봇 |"
	var rule := "| --- |"
	for w in 16:
		header += " %s%d |" % [GameClock.SEASON_NAMES[w / 4], w % 4 + 1]
		rule += " --- |"
	_line(header)
	_line(rule)
	for name: String in econ:
		var rows: Array = econ[name]["rows"]
		var line := "| %s |" % NAMES[name]
		for w in 16:
			var week := rows.slice(w * 7, w * 7 + 7)
			if week.is_empty():
				line += " - |"
				continue
			var avg := 0.0
			for r: Dictionary in week:
				avg += float(r["time_ratio"])
			line += " %d%% |" % roundi(avg / maxf(week.size(), 1.0) * 100.0)
		_line(line)
	_line("")
	_line("## 보통 봇(다정하게 어울림)의 한 해: 새 목표·보상")
	_line("")
	var ms := milestones(econ["normal"], social["다정함"], calendar)
	var by_day := {}
	for m in ms:
		var d: int = m["gday"]
		by_day[d] = by_day.get(d, PackedStringArray()) + PackedStringArray([m["what"]])
	var keys := by_day.keys()
	keys.sort()
	for d: int in keys:
		_line("- %s: %s" % [_date(d), ", ".join(by_day[d])])
	_line("")
	var g := gaps(ms, SEASON_DAYS * 4)
	_line("새 목표·보상이 있는 날 %d일, 평균 %.1f일마다 하나, 가장 긴 빈 구간 %d일(%s부터)." % [g["count"], g["mean"], g["longest"], _date(g["from"])])
	_line("")
	_line("## 하트(주민 넷, 어울리는 방식별로 하트 이벤트가 되는 날)")
	_line("")
	for style: String in social:
		var parts := PackedStringArray()
		for id: StringName in social[style]:
			var r: Dictionary = social[style][id]
			var marks := PackedStringArray()
			for h: int in Relationships.EVENT_HEARTS:
				marks.append("%d하트 %s" % [h, _date(r[h]) if r.has(h) else "못 됨"])
			parts.append("%s %s" % [tr(Relationships.npc(id).display_name), " · ".join(marks)])
		_line("- %s(%s): %s" % [style, "매일 마을, 주마다 좋아하는 선물 둘, 부탁 모두" if style == "다정함" else "주 3일 마을, 선물 하나, 부탁 절반", "; ".join(parts)])
	_line("")
	_line("## 한계")
	_line("")
	_line("- 봇은 채집·낚시·탐험을 하지 않고, 마을 일(부탁·선물)은 규칙으로만 센다. 실제 사람은 더 들쭉날쭉하다.")
	_line("- '재미'를 잰 것이 아니라 재미를 깎는 흔한 증상을 잰 것이다. 숫자가 좋아도 손맛·볼거리·이야기는 사람이 봐야 한다.")
	_line("- 목표 구간은 장르 관행(스타듀밸리 1년차 흐름)과 설계 원칙에서 정했고, 이 게임의 실제 플레이 기록으로 고쳐 가야 한다.")
	# 그래프용 한 줄(주마다 보통·효율·느긋 농사일 비율, 누적 출하)
	var chart := {}
	for name: String in econ:
		var rows: Array = econ[name]["rows"]
		var weekly: Array = []
		var income: Array = []
		for w in 16:
			var week := rows.slice(w * 7, w * 7 + 7)
			if week.is_empty():
				weekly.append(0.0)
				income.append(income[-1] if not income.is_empty() else 0)
				continue
			var avg := 0.0
			for r: Dictionary in week:
				avg += float(r["time_ratio"])
			weekly.append(snappedf(avg / maxf(week.size(), 1.0), 0.01))
			income.append(int(week[-1]["cum_income"]))
		chart[name] = {"chore": weekly, "income": income}
	print("CHART ", JSON.stringify(chart))


func _write_csv(path: String, econ: Dictionary) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_line("strategy,gday,season,day,money,income_today,cum_income,time_ratio,energy_ratio,binding,rain,choices")
	for name: String in econ:
		for r: Dictionary in econ[name]["rows"]:
			f.store_line("%s,%d,%d,%d,%d,%d,%d,%.3f,%.3f,%s,%s,%d" % [name, r["gday"], r["season"], r["day"], r["money"], r["income_today"],
				r["cum_income"], r["time_ratio"], r["energy_ratio"], r["binding"], r["rain"], r["choices"]])
	print("썼음: ", path)
