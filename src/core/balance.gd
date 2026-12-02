extends Node
## 지금 쓰는 밸런스 수치(BalanceData). 다른 시스템은 Balance.data.max_energy 처럼 읽는다.
## 테스트는 use() 로 다른 수치 묶음을 끼울 수 있다.

const DEFAULT_PATH := "res://data/balance/default.tres"

var data: BalanceData


func _init() -> void:
	data = load(DEFAULT_PATH) as BalanceData
	if data == null:
		push_error("밸런스 파일이 없습니다: %s" % DEFAULT_PATH)
		data = BalanceData.new()


func use(d: BalanceData) -> void:
	data = d
