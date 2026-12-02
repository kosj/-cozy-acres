extends Node
## 돈, 기력, 물뿌리개 물. 저장 대상.

signal energy_changed(current: int, maximum: int)
signal water_changed(current: int, maximum: int)

const START_MONEY := 500
const MAX_ENERGY := 120
const MAX_WATER := 30
## 26:00까지 깨어 있다가 쓰러지면 다음 날 기력이 이만큼만 찬다.
const PASS_OUT_ENERGY_RATIO := 0.5

var save_key := "player"
var money: int = START_MONEY
var energy: int = MAX_ENERGY
var water: int = MAX_WATER


func _ready() -> void:
	add_to_group(SaveGame.SAVEABLE_GROUP)


func reset() -> void:
	money = START_MONEY
	energy = MAX_ENERGY
	water = MAX_WATER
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
	energy_changed.emit(energy, MAX_ENERGY)
	return true


func use_water() -> bool:
	if water <= 0:
		return false
	water -= 1
	water_changed.emit(water, MAX_WATER)
	return true


func refill_water() -> void:
	water = MAX_WATER
	water_changed.emit(water, MAX_WATER)


func rest(passed_out: bool) -> void:
	energy = int(MAX_ENERGY * PASS_OUT_ENERGY_RATIO) if passed_out else MAX_ENERGY
	energy_changed.emit(energy, MAX_ENERGY)


func to_dict() -> Dictionary:
	return {"money": money, "energy": energy, "water": water}


func from_dict(d: Dictionary) -> void:
	money = int(d.get("money", START_MONEY))
	energy = int(d.get("energy", MAX_ENERGY))
	water = int(d.get("water", MAX_WATER))
	_emit_all()


func _emit_all() -> void:
	EventBus.money_changed.emit(money)
	energy_changed.emit(energy, MAX_ENERGY)
	water_changed.emit(water, MAX_WATER)
