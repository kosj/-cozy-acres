extends Node
## 저장과 불러오기.
## user:// 에 JSON으로 쓴다. 웹에서는 브라우저 저장소(IndexedDB)에 남고,
## 브라우저 데이터를 지우면 사라지므로 export_to_download()로 파일 백업을, import_text()로 되돌리기를 제공한다.
##
## 파일은 셋이다:
##   save_0.json      아침 저장(잠자리에 들 때). 임시 파일에 다 쓴 뒤 바꿔치기해서, 쓰다가 꺼져도 앞 저장이 남는다.
##   save_0.bak.json  그 앞날 아침 저장. save_0.json 이 망가졌을 때만 쓴다.
##   save_0.day.json  오늘 하던 자리(시각·장소·자리까지). 다음 아침 저장이 되면 지운다.
## 웹에서는 하던 자리를 브라우저 localStorage 에도 한 벌 둔다. user:// 파일은 게임이 다음 화면을 그릴 때에야
## IndexedDB 로 옮겨지는데, 가려진 탭은 화면을 그리지 않아서 그대로 닫히면 파일이 남지 않는다. localStorage 는 바로 남는다.
## 읽을 수 없는 파일은 지우지 않고 save_0.broken.json 으로 옮겨 둔다(나중에라도 살려 볼 수 있게).
##
## 저장 대상 시스템은 "saveable" 그룹에 들어가서 다음을 구현한다:
##   var save_key: String
##   func to_dict() -> Dictionary
##   func from_dict(d: Dictionary) -> void

const SAVE_VERSION := 1
const SLOT_PATH := "user://save_%d.json"
const TEMP_PATH := "user://save_%d.tmp.json"
const BACKUP_PATH := "user://save_%d.bak.json"
const TODAY_PATH := "user://save_%d.day.json"
const BROKEN_PATH := "user://save_%d.broken.json"
const SAVEABLE_GROUP := &"saveable"

## 마지막으로 불러온 저장이 하루 중간이면 그때 하던 자리(World 가 읽는다), 아침 저장이면 빈 사전.
var session: Dictionary = {}
## 마지막으로 불러올 때 원래 파일이 망가져 앞날 저장으로 되돌렸는지.
var recovered := false

## 불러온 데이터 중 아직 씬에 등장하지 않은 시스템 몫. 해당 시스템이 _ready에서 claim()으로 가져간다.
var _pending: Dictionary = {}


func _ready() -> void:
	if not OS.has_feature("web"):
		return
	JavaScriptBridge.eval("""window.cozyAcresShelf = (function () {
		var key = 'cozyacres.today';
		return {
			put: function (text) { try { localStorage.setItem(key, text); } catch (e) { this.clear(); } },  // 못 쓰면 옛 자리도 남기지 않는다
			take: function () { try { return localStorage.getItem(key) || ''; } catch (e) { return ''; } },
			clear: function () { try { localStorage.removeItem(key); } catch (e) {} }
		};
	})()""", true)
	_shelf = JavaScriptBridge.get_interface("cozyAcresShelf")
	# 지난번에 탭을 닫을 때 파일로 다 옮기지 못한 자리를 파일로 되살린다(늘 파일보다 새것이거나 같다).
	var text := str(_shelf.take()) if _shelf else ""
	if not parse(text).is_empty():
		_write(TODAY_PATH % 0, text, 0)


## 웹의 localStorage 자리(다른 곳에서는 null)
var _shelf: JavaScriptObject


## 이어 할 수 있는(읽을 수 있는) 저장이 있는지
func has_save(slot: int = 0) -> bool:
	return newest_path(slot) != ""


## 저장이 있기는 한데 하나도 읽을 수 없는지(첫 화면에서 알려 준다)
func is_broken(slot: int = 0) -> bool:
	return not has_save(slot) and (FileAccess.file_exists(SLOT_PATH % slot) or FileAccess.file_exists(BROKEN_PATH % slot))


## 저장의 날짜만 읽는다(첫 화면 "이어 하기" 표시용). 하루 중간 저장이면 "minutes"도 들어 있다. 없으면 빈 사전.
func peek_clock(slot: int = 0) -> Dictionary:
	var data := _read(newest_path(slot))
	if data.is_empty():
		return {}
	var clock: Dictionary = data["systems"].get("clock", {}).duplicate()
	if data.has("session"):
		clock["minutes"] = int(data["session"].get("minutes", GameClock.DAY_START_MINUTES))
	return clock


## 저장 파일을 지운다(새 게임).
func delete_slot(slot: int = 0) -> void:
	for path: String in [SLOT_PATH, TEMP_PATH, BACKUP_PATH, TODAY_PATH, BROKEN_PATH]:
		_remove(path % slot)
	_pending.clear()


## 아침 저장. 앞 저장은 한 벌 남겨 두고, 하루 중간 저장은 이제 옛것이라 지운다.
func save(slot: int = 0) -> bool:
	if not _write_main(JSON.stringify(_collect(), "\t"), slot):
		EventBus.toast.emit(tr("저장하지 못했어요. 저장 공간이 남아 있는지 확인해 주세요"))
		return false
	EventBus.game_saved.emit(slot)
	return true


## 하루 중간 저장: 지금 상태에 하던 자리(where)를 붙여 따로 쓴다. 아침 저장은 그대로 둔다.
func save_today(where: Dictionary, slot: int = 0) -> bool:
	var data := _collect()
	data["session"] = where
	var text := JSON.stringify(data)
	if _shelf and slot == 0:
		_shelf.put(text)
	return _write(TODAY_PATH % slot, text, slot)


func load_slot(slot: int = 0) -> bool:
	session = {}
	recovered = false
	var path := newest_path(slot)
	if FileAccess.file_exists(SLOT_PATH % slot) and _read(SLOT_PATH % slot).is_empty():
		push_warning("저장 파일이 손상됐습니다: slot %d" % slot)
		_move(SLOT_PATH % slot, BROKEN_PATH % slot)
		recovered = path == BACKUP_PATH % slot
	if path == "":
		return false
	var data := _migrate(_read(path))
	session = data.get("session", {})
	var systems: Dictionary = data["systems"]
	GameClock.from_dict(systems.get("clock", {}))
	_pending = systems.duplicate()
	for node in get_tree().get_nodes_in_group(SAVEABLE_GROUP):
		_restore(node)
	EventBus.game_loaded.emit(slot)
	return true


## 이어 할 저장 파일: 하루 중간 저장이 아침 저장보다 옛날이 아니면 그것, 아니면 아침 저장.
## 아침 저장이 없거나 망가졌으면 바꿔치기하려던 임시 파일, 그다음 앞날 저장을 본다. 없으면 "".
func newest_path(slot: int = 0) -> String:
	var morning := ""
	var morning_day := -1
	for path: String in [SLOT_PATH, TEMP_PATH, BACKUP_PATH]:
		var data := _read(path % slot)
		if not data.is_empty():
			morning = path % slot
			morning_day = _total_days(data)
			break
	var today := _read(TODAY_PATH % slot)
	if not today.is_empty() and _total_days(today) >= morning_day:
		return TODAY_PATH % slot
	return morning


## 저장 파일로 읽을 수 있으면 그 내용, 없거나 망가졌으면 빈 사전.
func _read(path: String) -> Dictionary:
	if path == "" or not FileAccess.file_exists(path):
		return {}
	return parse(FileAccess.get_file_as_string(path))


## 글이 이 게임의 저장이면 그 내용, 아니면 빈 사전(백업 파일을 고를 때도 쓴다).
func parse(text: String) -> Dictionary:
	var json := JSON.new()
	if text.is_empty() or json.parse(text) != OK or typeof(json.data) != TYPE_DICTIONARY:
		return {}
	var data: Dictionary = json.data
	var systems: Variant = data.get("systems")
	if typeof(systems) != TYPE_DICTIONARY or typeof(systems.get("clock")) != TYPE_DICTIONARY or typeof(systems.get("player")) != TYPE_DICTIONARY:
		return {}
	if data.has("session") and typeof(data["session"]) != TYPE_DICTIONARY:
		data.erase("session")
	return data


func _total_days(data: Dictionary) -> int:
	var c: Dictionary = data["systems"]["clock"]
	return ((int(c.get("year", 1)) - 1) * 4 + int(c.get("season", 0))) * GameClock.DAYS_PER_SEASON + int(c.get("day", 1)) - 1


## 임시 파일에 다 쓴 뒤 이름을 바꾼다. 쓰다가 멈추거나 공간이 모자라도 원래 파일은 그대로다.
func _write(path: String, text: String, slot: int) -> bool:
	var temp := TEMP_PATH % slot
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if f == null:
		push_error("저장 실패: %s" % error_string(FileAccess.get_open_error()))
		return false
	var ok := f.store_string(text)
	f.flush()
	ok = ok and f.get_error() == OK
	f.close()
	if not ok:
		push_error("저장 실패: 다 쓰지 못함")
		_remove(temp)
		return false
	return _move(temp, path)


## 아침 저장 자리에 쓴다. 읽을 수 있는 앞 저장만 백업으로 넘긴다(망가진 파일이 성한 백업을 덮지 않게).
func _write_main(text: String, slot: int) -> bool:
	var main := SLOT_PATH % slot
	var keep := main + ".old"
	var had := not _read(main).is_empty()
	if had and DirAccess.copy_absolute(main, keep) != OK:
		had = false
	if not _write(main, text, slot):
		_remove(keep)
		return false
	if had:
		_move(keep, BACKUP_PATH % slot)
	_remove(TODAY_PATH % slot)
	return true


func _remove(path: String) -> void:
	if _shelf and path == TODAY_PATH % 0:
		_shelf.clear()
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(path)


func _move(from: String, to: String) -> bool:
	var err := DirAccess.rename_absolute(from, to)
	if err != OK:
		push_error("저장 파일 옮기기 실패: %s → %s (%s)" % [from, to, error_string(err)])
	return err == OK


## 씬에 늦게 들어온 시스템이 자기 몫의 저장 데이터를 가져갈 때 쓴다.
func claim(node: Node) -> void:
	_restore(node)


## 장소를 떠날 때 부른다. root 아래 저장 대상의 지금 상태를 맡아 두었다가,
## 다시 들어와서 claim() 하면 돌려준다. 맡아 둔 상태는 저장할 때도 함께 쓴다.
func stash(root: Node) -> void:
	for node in get_tree().get_nodes_in_group(SAVEABLE_GROUP):
		if not root.is_ancestor_of(node):
			continue
		var key: String = node.get("save_key")
		if not key.is_empty() and node.has_method("to_dict"):
			_pending[key] = node.call("to_dict")


## 새 게임: 맡아 둔 상태를 모두 버린다.
func clear_pending() -> void:
	_pending.clear()
	session = {}
	recovered = false


const EXPORT_NAME := "cozy-acres-save.json"


## 웹: 가장 새 저장을 내려받게 한다. 데스크톱: 문서 폴더에 사본을 쓴다. 저장이 없거나 쓰지 못하면 false.
func export_to_download(slot: int = 0) -> bool:
	var path := newest_path(slot)
	if path == "":
		return false
	var bytes := FileAccess.get_file_as_bytes(path)
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(bytes, EXPORT_NAME, "application/json")
		return true
	var f := FileAccess.open(OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS).path_join(EXPORT_NAME), FileAccess.WRITE)
	return f != null and f.store_buffer(bytes)


## 백업해 둔 파일의 글로 저장을 바꾼다. 지금 저장은 앞날 저장 자리로 밀려난다. 이 게임의 저장이 아니면 아무것도 바꾸지 않고 false.
func import_text(text: String, slot: int = 0) -> bool:
	if parse(text).is_empty() or not _write_main(text, slot):
		return false
	_remove(BROKEN_PATH % slot)
	return true


## 백업 파일을 고르게 한다(첫 화면). 고른 파일의 글을 done(text)으로 돌려준다. 취소하면 부르지 않는다.
func pick_file(done: Callable) -> void:
	if OS.has_feature("web"):
		# 브라우저는 파일 고르기를 <input type=file>로만 허락한다. 콜백은 붙잡아 두지 않으면 사라진다.
		_picked = JavaScriptBridge.create_callback(func(args: Array) -> void: done.call(str(args[0])))
		var window := JavaScriptBridge.get_interface("window")
		window.cozyAcresPicked = _picked
		JavaScriptBridge.eval("""(function () {
			// 문서에 붙여 둔다: 사파리는 붙어 있지 않은 입력칸을 고르는 사이에 치워 버릴 수 있다.
			var old = document.getElementById('cozy-acres-file');
			if (old) old.remove();
			var input = document.createElement('input');
			input.id = 'cozy-acres-file';
			input.type = 'file';
			input.accept = '.json,application/json';
			input.style.display = 'none';
			document.body.appendChild(input);
			input.onchange = function () {
				var file = input.files[0];
				if (file) file.text().then(function (text) { window.cozyAcresPicked(text); });
			};
			input.click();
		})()""", true)
		return
	var folder := OS.get_system_dir(OS.SYSTEM_DIR_DOCUMENTS)
	if DisplayServer.has_feature(DisplayServer.FEATURE_NATIVE_DIALOG_FILE):
		DisplayServer.file_dialog_show(tr("저장 파일 불러오기"), folder, EXPORT_NAME, false, DisplayServer.FILE_DIALOG_MODE_OPEN_FILE,
			PackedStringArray(["*.json"]), func(ok: bool, paths: PackedStringArray, _filter: int) -> void:
				if ok and not paths.is_empty():
					done.call(FileAccess.get_file_as_string(paths[0])))
		return
	# 파일 창이 없는 곳에서는 백업이 쓰는 자리를 바로 읽는다.
	done.call(FileAccess.get_file_as_string(folder.path_join(EXPORT_NAME)))


var _picked: JavaScriptObject


func _collect() -> Dictionary:
	var systems := {"clock": GameClock.to_dict()}
	for node in get_tree().get_nodes_in_group(SAVEABLE_GROUP):
		var key: String = node.get("save_key")
		if key.is_empty() or not node.has_method("to_dict"):
			continue
		systems[key] = node.call("to_dict")
	# 지금 씬에 없는 장소(예: 마을에 있을 때의 밭)는 맡아 둔 상태로 저장한다.
	for key: String in _pending:
		if not systems.has(key):
			systems[key] = _pending[key]
	return {
		"version": SAVE_VERSION,
		"saved_at": Time.get_datetime_string_from_system(true),
		"systems": systems,
	}


func _restore(node: Node) -> void:
	var key: String = node.get("save_key")
	if key.is_empty() or not _pending.has(key) or not node.has_method("from_dict"):
		return
	node.call("from_dict", _pending[key])
	_pending.erase(key)


## 저장 형식이 바뀌면 여기서 옛 버전을 새 버전으로 올린다.
func _migrate(data: Dictionary) -> Dictionary:
	var version := int(data.get("version", 1))
	if version > SAVE_VERSION:
		push_warning("더 새 버전에서 만든 저장 파일입니다: v%d" % version)
	return data
