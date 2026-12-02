extends Node
## 돈, 기력, 물뿌리개 물. 저장 대상.

signal energy_changed(current: int, maximum: int)
signal water_changed(current: int, maximum: int)

## 수치(시작 돈, 최대 기력, 물뿌리개 용량)는 Balance.data 에서 읽는다.

var save_key := "player"
var money: int = 0
var energy: int = 0
var water: int = 0
## 최대값. Balance.data 를 따른다.
var max_energy: int:
	get: return Balance.data.max_energy
var max_water: int:
	get: return Balance.data.water_capacity


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)
	money = Balance.data.start_money
	energy = max_energy
	water = max_water


func reset() -> void:
	money = Balance.data.start_money
	energy = max_energy
	water = max_water
	_emit_all()


func add_money(amount: int) -> void:
	money = maxi(money + amount, 0)
	EventBus.money_changed.emit(money)


func spend(amount: int) -> bool:
	if amount > money:
		return false
	add_money(-amount)
	return true


## 기력이 모자라면 false 를 돌려주고 깎지 않는다.
func use_energy(amount: int) -> bool:
	if energy < amount:
		return false
	energy -= amount
	energy_changed.emit(energy, max_energy)
	return true


func use_water() -> bool:
	if water <= 0:
		return false
	water -= 1
	water_changed.emit(water, max_water)
	return true


func refill_water() -> void:
	water = max_water
	water_changed.emit(water, max_water)


## 잠을 자고 일어날 때. 늦게 잘수록(24:00 이후) 기력이 덜 차고, 쓰러지면 절반만 찬다.
func rest(passed_out: bool, bed_minutes: int = 0) -> void:
	energy = Balance.data.energy_after_sleep(bed_minutes, passed_out)
	energy_changed.emit(energy, max_energy)


func to_dict() -> Dictionary:
	return {"money": money, "energy": energy, "water": water}


func from_dict(d: Dictionary) -> void:
	money = int(d.get("money", Balance.data.start_money))
	energy = int(d.get("energy", max_energy))
	water = int(d.get("water", max_water))
	_emit_all()


func _emit_all() -> void:
	EventBus.money_changed.emit(money)
	energy_changed.emit(energy, max_energy)
	water_changed.emit(water, max_water)
