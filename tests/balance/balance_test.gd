extends Node
## 밸런스 자동 검사. 헤드리스로 돌린다(1초 안에 끝난다).
##   godot --headless --path . res://tests/balance/balance_test.tscn -- [--out=balance.csv]
##
## 기준 게임(tests/balance/reference/*.csv, 출처 포함)과 우리 게임(data/)의 수치를 같은 시뮬레이터(FarmSim)에 넣고 비교한다.
##  1. 곡선: 느긋함·보통·효율 봇이 봄 28일 동안 번 돈이 7·14·21·28일째에 기준과 같은 범위인지
##  2. 모양: 초반엔 돈에 막히고(씨앗을 더 못 삼) 그 뒤 기력에 막히는 흐름이 기준과 같은 때에 오는지
##  3. 작물: 같은 역할의 작물끼리 하루당 이익(위키 공식)이 같은지, 손해 보는 작물이 없는지
##  4. 시뮬레이터 보정: 기준 게임을 보통 봇으로 돌린 봄 순이익이 커뮤니티가 말하는 범위(3,000~6,000G)인지
##  5. 호감도: 하트가 차는 속도가 기준과 같은지
## 결과 표는 CSV로 남긴다(CI 산출물). 하나라도 벗어나면 종료 코드 1.

const CHECK_DAYS := [7, 14, 21, 28]
## 체크 날짜에 번 돈이 기준과 이 비율 안에서 같아야 한다(전략별).
const CURVE_TOLERANCE := {"casual": 0.2, "normal": 0.15, "efficient": 0.15}
## 작물 하루당 이익 허용 오차
const CROP_TOLERANCE := 0.1
## 기준 게임 보통 플레이의 봄 순이익 범위.
## 근거: 봄 28일까지 작물로 3,000~5,000G를 목표로 하라는 1년차 공략(https://lootlore-d2ce2.web.app/en/stardew-valley/guides/year-one-money-guide).
## 봇은 채집·낚시를 하지 않는 대신 쉬지 않으므로 위쪽을 조금 넓혔다.
const REFERENCE_NORMAL_PROFIT := Vector2i(3000, 6000)

var _failures: Array[String] = []
var _rows: Array[String] = ["profile,strategy,day,money,earned,planted,watered,energy_used,seconds_used,binding,rain"]


func _ready() -> void:
	# 원문(한국어) 글과 비교하므로 기기 언어와 상관없이 한국어로 돌린다.
	Locale.set_language("ko", false)
	var args := {}
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"

	var ref := FarmSim.from_reference()
	var ours := FarmSim.from_ours()
	print("== 1·2. 봄 28일 곡선 (번 돈 누계)")
	for st in FarmSim.strategies():
		var a := ref.run(st)
		var b := ours.run(st)
		_record("reference", st["name"], a)
		_record("ours", st["name"], b)
		_check_curve(st["name"], a, b)
		_check_shape(st["name"], a, b)
		if st["name"] == "normal":
			var p: int = a[-1]["profit"]
			_expect(p >= REFERENCE_NORMAL_PROFIT.x and p <= REFERENCE_NORMAL_PROFIT.y,
				"시뮬레이터 보정: 기준 게임 보통 봇 봄 순이익 %d G 가 %d~%d G 안" % [p, REFERENCE_NORMAL_PROFIT.x, REFERENCE_NORMAL_PROFIT.y])

	print("== 3. 작물")
	_check_crops(ref, ours)
	print("== 5. 호감도")
	_check_friendship()

	var out: String = args.get("out", "user://balance_report.csv")
	var f := FileAccess.open(out, FileAccess.WRITE)
	if f:
		f.store_string("\n".join(_rows) + "\n")
		print("saved ", ProjectSettings.globalize_path(out) if out.begins_with("user://") else out)
	if _failures.is_empty():
		print("밸런스 검사 통과")
	else:
		print("밸런스 검사 실패: %d건" % _failures.size())
	get_tree().quit(0 if _failures.is_empty() else 1)


# ---------------------------------------------------------------- 곡선

func _check_curve(name: String, a: Array[Dictionary], b: Array[Dictionary]) -> void:
	var tol: float = CURVE_TOLERANCE[name]
	var parts := PackedStringArray()
	var ok := true
	for d: int in CHECK_DAYS:
		var ra: int = a[d - 1]["earned"] if d < 28 else a[-1]["season_total"]
		var rb: int = b[d - 1]["earned"] if d < 28 else b[-1]["season_total"]
		# 초반 0에 가까운 값에서 비율이 튀지 않게 시작 돈(500)을 바닥으로 둔다.
		var diff := absf(float(rb - ra)) / maxf(float(ra), 500.0)
		ok = ok and diff <= tol
		parts.append("%d일 %d/%d" % [d, rb, ra])
	_expect(ok, "%s 곡선이 기준 ±%d%% 안 (우리/기준: %s)" % [name, int(tol * 100), ", ".join(parts)])
	var pa: int = a[-1]["profit"]
	var pb: int = b[-1]["profit"]
	_expect(absf(float(pb - pa)) / maxf(float(pa), 500.0) <= tol, "%s 봄 순이익 %d G (기준 %d G)" % [name, pb, pa])


## 모양: 첫 주에 돈에 막힌 날 수, 처음 기력에 막힌 날이 기준과 비슷한가.
func _check_shape(name: String, a: Array[Dictionary], b: Array[Dictionary]) -> void:
	var money_a := _count(a, "money", 1, 7)
	var money_b := _count(b, "money", 1, 7)
	_expect(absi(money_a - money_b) <= 1, "%s 첫 주 돈에 막힌 날 %d일 (기준 %d일)" % [name, money_b, money_a])
	var ea := _first(a, "energy")
	var eb := _first(b, "energy")
	_expect((ea < 0 and eb < 0) or absi(ea - eb) <= 3, "%s 처음 기력에 막힌 날 %s (기준 %s)" % [name, _day_str(eb), _day_str(ea)])
	var peak_a := 0
	var peak_b := 0
	for r in a:
		peak_a = maxi(peak_a, r["planted"])
	for r in b:
		peak_b = maxi(peak_b, r["planted"])
	_expect(absf(float(peak_b - peak_a)) / maxf(float(peak_a), 10.0) <= 0.2, "%s 가장 많이 심은 칸 %d (기준 %d)" % [name, peak_b, peak_a])


func _count(log: Array[Dictionary], binding: String, from_day: int, to_day: int) -> int:
	var n := 0
	for r in log:
		if r["day"] >= from_day and r["day"] <= to_day and r["binding"] == binding:
			n += 1
	return n


func _first(log: Array[Dictionary], binding: String) -> int:
	for r in log:
		if r["binding"] == binding:
			return r["day"]
	return -1


func _day_str(d: int) -> String:
	return "%d일" % d if d > 0 else "없음"


# ---------------------------------------------------------------- 작물

## 위키 공식: 하루당 이익 = (거두는 횟수 × 한 번 값 − 씨앗 값) / 자리 차지 날 수, 봄 1일에 심었을 때.
func _gold_per_day(c: Dictionary, plant_day: int = 1) -> float:
	var remaining := 28 - plant_day + 1
	var h := FarmSim._harvests(c, remaining)
	if h == 0:
		return -float(c["seed"])
	var occupied := float(c["days"]) + float((h - 1) * int(c["regrow"]))
	return (h * float(c["sell"]) * (1.0 + float(c["extra"])) - float(c["seed"])) / occupied


func _check_crops(ref: FarmSim, ours: FarmSim) -> void:
	var f := FileAccess.open("res://tests/balance/reference/role_map.csv", FileAccess.READ)
	f.get_csv_line()
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() < 2:
			continue
		var mine := ours._crop(StringName(row[0]))
		var theirs := ref._crop(StringName(row[1]))
		if mine.is_empty():
			_expect(false, "%s 작물이 상점에 없다" % row[0])
			continue
		# 기준 게임에서 파는 날 그대로 심었을 때로 비교한다(딸기는 13일). 첫해에 안 파는 작물은 1일.
		var day: int = int(theirs["from_day"]) if int(theirs["from_day"]) <= 28 else 1
		var gm := _gold_per_day(mine, day)
		var gt := _gold_per_day(theirs, day)
		_expect(absf(gm - gt) <= absf(gt) * CROP_TOLERANCE + 0.05,
			"%s(%s 역할) %d일에 심으면 하루당 %.2f G (기준 %.2f G)" % [row[0], row[1], day, gm, gt])
		_expect(gm > 0.0, "%s 는 제때 심으면 이익이 난다" % row[0])


# ---------------------------------------------------------------- 호감도

## 매일 대화 + 주 2번 아주 좋아하는 선물을 줄 때 하트 4·8·10칸에 닿는 날.
func _check_friendship() -> void:
	var kv := {}
	var f := FileAccess.open("res://tests/balance/reference/stardew_rules.csv", FileAccess.READ)
	f.get_csv_line()
	while not f.eof_reached():
		var row := f.get_csv_line()
		if row.size() >= 2:
			kv[row[0]] = row[1]
	var b := Balance.data
	var ref_rules := {
		"heart": int(kv["points_per_heart"]), "talk": int(kv["talk_points"]), "loved": int(kv["gift_loved"]),
		"per_week": int(kv["gifts_per_week"]), "bonus": int(kv["full_week_gift_bonus"]), "decay": int(kv["decay_per_day"]),
	}
	var our_rules := {
		"heart": b.points_per_heart, "talk": b.talk_points, "loved": int(b.gift_points[&"loved"]),
		"per_week": b.gifts_per_week, "bonus": b.full_week_gift_bonus, "decay": b.decay_per_day,
	}
	for plan in [{"name": "매일 대화 + 주 2번 선물", "talk": 1, "gifts": 2}, {"name": "이틀에 한 번 대화", "talk": 2, "gifts": 0}]:
		for h in [4, 8, 10]:
			var dr := _days_to_hearts(ref_rules, plan, h)
			var do := _days_to_hearts(our_rules, plan, h)
			_expect(absi(dr - do) <= 3, "%s: 하트 %d칸까지 %d일 (기준 %d일)" % [plan["name"], h, do, dr])


func _days_to_hearts(r: Dictionary, plan: Dictionary, hearts: int) -> int:
	var pts := 0
	var week_gifts := 0
	for day in range(1, 2000):
		if (day - 1) % 7 == 0:
			if week_gifts >= int(r["per_week"]):
				pts += int(r["bonus"])
			week_gifts = 0
		var talked := (day - 1) % int(plan["talk"]) == 0
		if talked:
			pts += int(r["talk"])
		# 주 첫날부터 이틀 간격으로 선물
		if week_gifts < mini(int(plan["gifts"]), int(r["per_week"])) and (day - 1) % 7 in [0, 3]:
			pts += int(r["loved"])
			week_gifts += 1
		if not talked:
			pts -= int(r["decay"])
		pts = maxi(pts, 0)
		if pts >= hearts * int(r["heart"]):
			return day
	return 9999


# ---------------------------------------------------------------- 기록

func _record(profile: String, strategy: String, log: Array[Dictionary]) -> void:
	for r in log:
		_rows.append("%s,%s,%d,%d,%d,%d,%d,%d,%d,%s,%d" % [profile, strategy, r["day"], r["money"], r["earned"], r["planted"], r["watered"], r["energy_used"], r["seconds_used"], r["binding"], int(r["rain"])])


func _expect(ok: bool, what: String) -> void:
	print(("  PASS  " if ok else "  FAIL  ") + what)
	if not ok:
		_failures.append(what)
