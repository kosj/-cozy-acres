extends Node
## 나중에 받는 에셋 묶음(.pck). 웹에서 첫 화면을 빨리 띄우려고 마을 에셋(건물·소품·주민 모델)을 따로 묶어 둔다.
##
## 흐름(웹)
##   1. 농장이 뜨면 World 가 ensure_all() 을 부른다. 뒤에서 packs.json(묶음 이름·sha256)을 받고
##   2. user://packs/ 에 같은 해시로 받아 둔 파일이 있으면 그대로, 없거나 해시가 바뀌었으면 새로 받아
##      (다 받은 바이트는 여러 프레임에 나눠 해시를 맞추며 파일에 쓴다)
##   3. ProjectSettings.load_resource_pack() 으로 얹고, uid 를 몇 프레임에 나눠 등록한 뒤 준비됨으로 바꾼다.
##      그 뒤로는 res:// 경로로 그냥 불러올 수 있다.
## 마을로 가려는데 아직 다 못 받았으면 World.travel 은 화면을 막지 않고 진행률만 알려 준다(다 받으면 알림).
## 받는 동안 HUD 일력 아래에 "마을 준비 중 37%"가 보인다.
## 에디터·테스트·윈도우처럼 에셋이 이미 기본 묶음에 들어 있으면 처음부터 준비된 것으로 본다.
##
## packs.json 예: {"town": {"file": "town.pck", "sha256": "ab12…", "bytes": 14000000}}
## CI 가 내보내기 뒤에 만든다(.github/workflows/web.yml).

signal pack_ready(id: StringName)
signal pack_failed(id: StringName, reason: String)

## 묶음마다: 받을 파일, 들어 있는지 확인할 표식 리소스.
## dirs: 묶음 안 에셋이 있는 폴더(얹은 뒤 uid 를 등록할 때 훑는다).
const PACKS := {
	&"town": {
		"file": "town.pck",
		"marker": "res://assets/models/buildings/bld_general_store.glb",
		"dirs": ["res://assets/models/buildings", "res://assets/models/props", "res://assets/models/characters"],
	},
}
## 장소 → 그 장소에 필요한 묶음
const LOCATION_PACKS := {&"town": &"town"}
const MANIFEST := "packs.json"
const CACHE_DIR := "user://packs"
const MAX_TRIES := 6
## 전체 시간 제한은 두지 않는다. 휴대폰처럼 느린 연결에서는 12MB 를 받는 데 1분이 넘게 걸리기도 해서,
## 예전처럼 60초에 끊으면 끝나 갈 무렵 처음부터 다시 받기를 되풀이했다. 대신 이만큼(초) 한 바이트도 오지 않으면 다시 받는다.
const STALL_SECONDS := 25.0
## 한 프레임에 읽는 최대 크기(HTTPRequest 로 받을 때).
const CHUNK_BYTES := 1 << 20
## 웹에서는 묶음 파일을 브라우저 fetch 로 받는다. 스레드 없는 웹의 HTTPRequest 는 프레임마다 조각 하나(약 64KB)만 읽어서
## 화면이 느린 휴대폰(초당 몇 프레임)에서는 빠른 인터넷에서도 몇십 초가 걸렸다. fetch 는 프레임과 상관없이 받는다.
## 다 받은 바이트는 한 덩어리로 합치지 않고 받은 조각 그대로 두었다가, 게임이 take(n) 으로 조금씩 넘겨받아
## 해시를 맞추며 파일에 쓴다(한 프레임에 12MB 를 옮기고 해시하고 쓰느라 게임이 멈칫하던 것을 여러 프레임에 나눈다.
## 넘겨받은 조각은 바로 버려 메모리도 덜 쓴다). 넘겨받기가 안 되는 브라우저면 HTTPRequest 로 돌아간다.
const JS_FETCH := """(function (url) {
  const ctl = new AbortController();
  const s = window.__cozyPack = {done: false, ok: false, got: 0, total: 0, err: '', parts: [], pi: 0, po: 0, ctl: ctl};
  s.take = function (n) {
    let size = 0;
    for (let i = s.pi, o = s.po; i < s.parts.length && size < n; i++, o = 0) {
      size += Math.min(n - size, s.parts[i].length - o);
    }
    const out = new Uint8Array(size);
    let w = 0;
    while (w < size) {
      const p = s.parts[s.pi];
      const k = Math.min(size - w, p.length - s.po);
      out.set(p.subarray(s.po, s.po + k), w);
      w += k;
      s.po += k;
      if (s.po >= p.length) { s.parts[s.pi] = null; s.pi++; s.po = 0; }
    }
    return out;
  };
  fetch(url, {signal: ctl.signal}).then(async (r) => {
    if (!r.ok) { s.err = 'HTTP ' + r.status; s.done = true; return; }
    s.total = Number(r.headers.get('Content-Length') || 0);
    const reader = r.body.getReader();
    for (;;) {
      const {done, value} = await reader.read();
      if (done) break;
      s.parts.push(value);
      s.got += value.length;
    }
    s.ok = true;
    s.done = true;
  }).catch((e) => { s.err = String(e); s.done = true; });
  return 'started';
})(%s)"""
## 다 받은 묶음을 해시하고 파일에 쓰는 데 한 프레임에 쓰는 시간(ms)과 한 번에 넘겨받는 크기.
## 휴대폰에서도 한 프레임이 크게 늘지 않을 만큼만 하고 다음 프레임으로 넘긴다.
## 프레임이 원래 느린 기기에서는 한 프레임 시간의 1/4 까지 써서(최대 250ms) 너무 오래 끌지 않는다.
const STORE_BUDGET_MS := 5
const STORE_CHUNK := 256 * 1024
## uid 등록(.import 파일 읽기)도 한 프레임에 이만큼(ms)만
const UID_BUDGET_MS := 4

enum State { IDLE, MANIFEST, DOWNLOADING, READY, FAILED }

## 테스트·도구용: 이 폴더에서 묶음 파일을 직접 읽는다(웹이 아니어도). 명령줄 --pack-dir=<경로>
var local_dir := ""
## 테스트용: 로컬 묶음을 얹기 전에 이만큼(초) 받는 척한다. 기다림 화면 확인용. 명령줄 --pack-delay=<초>
var local_delay := 0.0

var _state: Dictionary = {}  # id -> State
var _progress: Dictionary = {}  # id -> 0..1
var _tries: Dictionary = {}
var _manifest: Dictionary = {}
var _manifest_loaded := false
var _base_url := ""
var _http: HTTPRequest
var _queue: Array[StringName] = []
var _current: StringName = &""
## 멈춤 감시: 마지막으로 받은 바이트 수와 그때 시각(ms)
var _last_bytes := -1
var _last_change_ms := 0
## 브라우저 fetch 로 받는 중인지, 이 브라우저에서 fetch 받기를 써도 되는지
var _js_active := false
var _js_usable := true
## 다 받은 묶음을 조금씩 해시하며 파일에 쓰는 중: 넘겨받을 곳(브라우저 조각 또는 HTTPRequest 본문), 쓴 바이트, 전체 바이트
var _store: Dictionary = {}
## 얹은 뒤 uid 를 조금씩 등록하는 중: 남은 .import 파일 경로들
var _uid_queue: PackedStringArray = []
var _uid_added := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--pack-dir="):
			local_dir = a.trim_prefix("--pack-dir=")
		elif a.begins_with("--pack-delay="):
			local_delay = float(a.trim_prefix("--pack-delay="))
	for id: StringName in PACKS:
		_state[id] = State.READY if _has_marker(id) else State.IDLE
		_progress[id] = 1.0 if _state[id] == State.READY else 0.0
	_http = HTTPRequest.new()
	_http.use_threads = false
	_http.download_chunk_size = CHUNK_BYTES
	_http.timeout = 0.0
	add_child(_http)
	_http.request_completed.connect(_on_request_completed)


# ---------------------------------------------------------------- 묻기

func is_ready(id: StringName) -> bool:
	return _state.get(id, State.READY) == State.READY


func progress(id: StringName) -> float:
	return _progress.get(id, 1.0)


func has_failed(id: StringName) -> bool:
	return _state.get(id, State.READY) == State.FAILED


## 지금까지 다시 받은 횟수(0 = 첫 시도). 기다림 화면에 보여 준다.
func retries(id: StringName) -> int:
	return int(_tries.get(id, 0))


## 그 장소에 필요한 묶음 id. 없으면 &"".
func pack_for_location(location: StringName) -> StringName:
	return LOCATION_PACKS.get(location, &"")


# ---------------------------------------------------------------- 받기

## 모든 묶음을 뒤에서 받기 시작한다(이미 받았거나 받는 중이면 아무것도 안 한다).
func ensure_all() -> void:
	for id: StringName in PACKS:
		ensure(id)


func ensure(id: StringName) -> void:
	var st: int = _state.get(id, State.READY)
	if st == State.READY or st == State.MANIFEST or st == State.DOWNLOADING or _queue.has(id):
		return
	if st == State.FAILED:
		_tries[id] = 0
	_state[id] = State.IDLE
	_queue.append(id)
	_next()


func _next() -> void:
	if _current != &"" or _queue.is_empty():
		return
	_current = _queue.pop_front()
	var id := _current
	# 로컬 폴더(테스트) → 바로 얹는다.
	if not local_dir.is_empty():
		var path := local_dir.path_join(PACKS[id]["file"])
		if local_delay > 0.0:
			_state[id] = State.DOWNLOADING
			var t := 0.0
			while t < local_delay:
				await get_tree().process_frame
				t += get_process_delta_time()
				_progress[id] = clampf(t / local_delay, 0.0, 0.99)
		_finish(id, path, "")
		return
	if not OS.has_feature("web"):
		# 웹이 아닌데 표식이 없으면 받을 곳이 없다(내보내기 설정 문제).
		_fail(id, "묶음이 빌드에 없습니다")  # notr: 개발자 기록
		return
	_base_url = _page_base_url()
	if not _manifest_loaded:
		_state[id] = State.MANIFEST
		# 캐시를 피하려고 시각을 붙인다. 묶음 파일 자체는 해시로 판단한다.
		_request(_base_url + MANIFEST + "?t=%d" % Time.get_unix_time_from_system())
		return
	_start_download(id)


func _start_download(id: StringName) -> void:
	var info: Dictionary = _manifest.get(String(id), {})
	var file: String = info.get("file", PACKS[id]["file"])
	var sha: String = info.get("sha256", "")
	var cached := _cache_path(id)
	# 같은 해시로 받아 둔 파일이 있으면 그대로 쓴다.
	if not sha.is_empty() and FileAccess.file_exists(cached) and _read_text(cached + ".sha256") == sha:
		_finish(id, cached, sha)
		return
	DirAccess.make_dir_recursive_absolute(CACHE_DIR)
	_state[id] = State.DOWNLOADING
	_progress[id] = 0.0
	var url := _base_url + file
	if not sha.is_empty():
		url += "?v=" + sha.substr(0, 12)
	if OS.has_feature("web") and _js_usable:
		_last_bytes = -1
		_last_change_ms = Time.get_ticks_msec()
		# eval 은 JS 참/거짓을 정수로 돌려주므로 글자로 확인한다.
		_js_active = str(JavaScriptBridge.eval(JS_FETCH % JSON.stringify(url), true)) == "started"
		if _js_active:
			return
		_js_usable = false
	_request(url)


## 본문은 메모리로 받는다(웹에서 download_file 로 바로 쓰면 파일이 남지 않는 경우가 있었다). 마을 묶음은 20MB 정도.
func _request(url: String) -> void:
	_last_bytes = -1
	_last_change_ms = Time.get_ticks_msec()
	var err := _http.request(url)
	if err != OK:
		_retry(_current, "요청 실패 (%s)" % error_string(err))  # notr: 개발자 기록


func _on_request_completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	var id := _current
	if id == &"":
		return
	var ok := result == HTTPRequest.RESULT_SUCCESS and code >= 200 and code < 300
	if _state[id] == State.MANIFEST:
		# packs.json 이 없어도(로컬 서버 등) 해시 없이 받는다.
		_manifest_loaded = true
		if ok:
			var parsed: Variant = JSON.parse_string(body.get_string_from_utf8())
			if typeof(parsed) == TYPE_DICTIONARY:
				_manifest = parsed
		_start_download(id)
		return
	if not ok:
		_retry(id, "받기 실패 (결과 %d, HTTP %d)" % [result, code])  # notr: 개발자 기록
		return
	if body.is_empty():
		_retry(id, "빈 파일을 받음")  # notr: 개발자 기록
		return
	_begin_store(id, body.size(), body)


## 다 받은 묶음을 해시를 맞춰 가며 user:// 에 조금씩 쓰기 시작한다(_store_step 이 프레임마다 이어 간다).
## body 가 비어 있으면 브라우저 조각(window.__cozyPack.take)에서 넘겨받는다.
func _begin_store(id: StringName, total: int, body: PackedByteArray = PackedByteArray()) -> void:
	var part := _cache_path(id) + ".part"
	var f := FileAccess.open(part, FileAccess.WRITE)
	if f == null:
		_js_drop()
		_retry(id, "저장 실패 (%s)" % error_string(FileAccess.get_open_error()))  # notr: 개발자 기록
		return
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	_store = {"id": id, "file": f, "part": part, "hash": ctx, "done": 0, "total": total, "body": body, "js": body.is_empty()}


func _store_step() -> void:
	var st := _store
	var id: StringName = st["id"]
	var f: FileAccess = st["file"]
	var ctx: HashingContext = st["hash"]
	var start := Time.get_ticks_msec()
	var budget := _frame_budget(STORE_BUDGET_MS)
	while int(st["done"]) < int(st["total"]) and Time.get_ticks_msec() - start < budget:
		var n := mini(STORE_CHUNK, int(st["total"]) - int(st["done"]))
		var chunk: PackedByteArray
		if st["js"]:
			var got: Variant = JavaScriptBridge.eval("window.__cozyPack.take(%d)" % n, true)
			chunk = got if got is PackedByteArray else PackedByteArray()
		else:
			chunk = (st["body"] as PackedByteArray).slice(int(st["done"]), int(st["done"]) + n)
		if chunk.is_empty():
			_store_abort()
			if st["js"]:
				# 이 브라우저에서는 바이트 넘겨받기가 안 된다: 다음부터 HTTPRequest 로 받는다.
				_js_usable = false
			_retry(id, "받은 바이트를 넘겨받지 못함 (%d/%d)" % [st["done"], st["total"]])  # notr: 개발자 기록
			return
		ctx.update(chunk)
		f.store_buffer(chunk)
		st["done"] = int(st["done"]) + chunk.size()
	if int(st["done"]) < int(st["total"]):
		return
	f.close()
	_js_drop()
	_store = {}
	var cached := _cache_path(id)
	var sha: String = _manifest.get(String(id), {}).get("sha256", "")
	var got_sha := ctx.finish().hex_encode()
	if not sha.is_empty() and got_sha != sha:
		DirAccess.remove_absolute(st["part"])
		_retry(id, "파일이 손상됐습니다 (%d바이트, %s)" % [st["total"], got_sha.substr(0, 12)])  # notr: 개발자 기록
		return
	if FileAccess.file_exists(cached):
		DirAccess.remove_absolute(cached)
	if DirAccess.rename_absolute(st["part"], cached) != OK:
		_retry(id, "저장 실패 (이름 바꾸기)")  # notr: 개발자 기록
		return
	_finish(id, cached, sha)


func _store_abort() -> void:
	if _store.is_empty():
		return
	(_store["file"] as FileAccess).close()
	DirAccess.remove_absolute(_store["part"])
	_store = {}


func _finish(id: StringName, path: String, sha: String) -> void:
	# 이미 있는 파일(스크립트, 프로젝트 설정, uid 목록)은 덮어쓰지 않고 새 파일만 더한다.
	if not ProjectSettings.load_resource_pack(path, false):
		DirAccess.remove_absolute(path)
		_retry(id, "묶음을 열 수 없습니다")  # notr: 개발자 기록
		return
	if not _has_marker(id):
		_retry(id, "묶음에 필요한 파일이 없습니다")  # notr: 개발자 기록
		return
	if not sha.is_empty():
		var f := FileAccess.open(path + ".sha256", FileAccess.WRITE)
		if f:
			f.store_string(sha)
	_progress[id] = 0.99
	print("[ContentPacks] %s 얹음 (%s)" % [id, path])
	# uid 등록은 _register_step 이 프레임마다 조금씩 하고, 끝나면 _ready_now.
	_uid_queue = _import_files(id)
	_uid_added = 0
	if _uid_queue.is_empty():
		_ready_now(id)


func _ready_now(id: StringName) -> void:
	if _uid_added > 0:
		print("[ContentPacks] %s: uid %d개 등록" % [id, _uid_added])
	_state[id] = State.READY
	_progress[id] = 1.0
	_current = &""
	print("[ContentPacks] %s 준비됨" % id)
	pack_ready.emit(id)
	_next()


func _retry(id: StringName, reason: String) -> void:
	_js_abort()
	_store_abort()
	_uid_queue = PackedStringArray()
	_tries[id] = int(_tries.get(id, 0)) + 1
	push_warning("[ContentPacks] %s: %s (%d/%d)" % [id, reason, _tries[id], MAX_TRIES])
	if _tries[id] >= MAX_TRIES or not local_dir.is_empty():
		_fail(id, reason)
		return
	_state[id] = State.IDLE
	_progress[id] = 0.0
	_current = &""
	# 1, 2, 4초 … 뒤에 다시(최대 8초)
	await get_tree().create_timer(minf(pow(2.0, _tries[id] - 1), 8.0), true, false, true).timeout
	_queue.push_front(id)
	_next()


func _fail(id: StringName, reason: String) -> void:
	_state[id] = State.FAILED
	_current = &""
	push_warning("[ContentPacks] %s 실패: %s" % [id, reason])
	pack_failed.emit(id, reason)
	_next()


func _process(_delta: float) -> void:
	if _current == &"":
		return
	if not _store.is_empty():
		_store_step()
		return
	if not _uid_queue.is_empty():
		_register_step()
		return
	var st: int = _state.get(_current, State.IDLE)
	if st != State.DOWNLOADING and st != State.MANIFEST:
		return
	if _js_active:
		_poll_js()
		return
	var got := _http.get_downloaded_bytes()
	var now := Time.get_ticks_msec()
	if got != _last_bytes:
		_last_bytes = got
		_last_change_ms = now
	elif now - _last_change_ms > int(STALL_SECONDS * 1000.0):
		# 한동안 아무것도 오지 않았다: 끊고 다시 받는다.
		_http.cancel_request()
		_retry(_current, "%d초 동안 받지 못함 (%d바이트에서 멈춤)" % [int(STALL_SECONDS), got])  # notr: 개발자 기록
		return
	if st == State.DOWNLOADING:
		var total := _http.get_body_size()
		if total <= 0:
			total = int(_manifest.get(String(_current), {}).get("bytes", 0))
		if total > 0:
			_progress[_current] = clampf(float(got) / float(total), 0.0, 0.99)


## 브라우저 fetch 진행을 본다. 다 받으면 _begin_store 로 조금씩 넘겨받기 시작한다.
func _poll_js() -> void:
	var id := _current
	var info: Variant = JSON.parse_string(str(JavaScriptBridge.eval(
		"(function(){const s=window.__cozyPack;return s?JSON.stringify([s.got,s.total,s.done,s.ok,s.err]):'null';})()", true)))
	if not info is Array:
		_js_active = false
		_js_usable = false
		_retry(id, "브라우저 받기 상태를 읽지 못함")  # notr: 개발자 기록
		return
	var got := int(info[0])
	var total := int(info[1])
	if total <= 0:
		total = int(_manifest.get(String(id), {}).get("bytes", 0))
	if total > 0:
		_progress[id] = clampf(float(got) / float(total), 0.0, 0.99)
	var now := Time.get_ticks_msec()
	if got != _last_bytes:
		_last_bytes = got
		_last_change_ms = now
	if not info[2]:
		if now - _last_change_ms > int(STALL_SECONDS * 1000.0):
			_retry(id, "%d초 동안 받지 못함 (%d바이트에서 멈춤)" % [int(STALL_SECONDS), got])  # notr: 개발자 기록
		return
	_js_active = false
	if not info[3]:
		_retry(id, "받기 실패 (%s)" % str(info[4]))  # notr: 개발자 기록
		return
	if got <= 0:
		_retry(id, "빈 파일을 받음")  # notr: 개발자 기록
		return
	print("[ContentPacks] %s: 브라우저로 받음 (%.1fMB)" % [id, got / 1e6])
	_begin_store(id, got)


func _js_abort() -> void:
	if _js_active:
		_js_active = false
		JavaScriptBridge.eval("(function(){const s=window.__cozyPack;if(s){s.ctl.abort();}window.__cozyPack=null;})()", true)


## 브라우저 쪽 조각을 버린다(다 넘겨받았거나 그만둘 때).
func _js_drop() -> void:
	if OS.has_feature("web"):
		JavaScriptBridge.eval("window.__cozyPack = null", true)


# ---------------------------------------------------------------- 도우미

## 기본 묶음의 uid 목록에는 따로 묶은 파일이 없다. 그대로면 모델이 텍스처를 uid 대신 경로로 찾으며 경고를 낸다.
## 묶음에 든 .import 파일의 uid 를 읽어 등록해 둔다. 여기서는 읽을 파일 목록만 만들고, 읽기는 _register_step 이 나눠서 한다.
func _import_files(id: StringName) -> PackedStringArray:
	var out := PackedStringArray()
	for dir: String in PACKS[id].get("dirs", []):
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".import"):
				out.append(dir.path_join(f))
	return out


func _register_step() -> void:
	var re := RegEx.create_from_string("uid=\"(uid://[a-z0-9]+)\"")
	var start := Time.get_ticks_msec()
	var budget := _frame_budget(UID_BUDGET_MS)
	while not _uid_queue.is_empty() and Time.get_ticks_msec() - start < budget:
		var path := _uid_queue[_uid_queue.size() - 1]
		_uid_queue.resize(_uid_queue.size() - 1)
		var m := re.search(FileAccess.get_file_as_string(path))
		if m == null:
			continue
		var uid := ResourceUID.text_to_id(m.get_string(1))
		if uid != ResourceUID.INVALID_ID and not ResourceUID.has_id(uid):
			ResourceUID.add_id(uid, path.trim_suffix(".import"))
			_uid_added += 1
	if _uid_queue.is_empty():
		_ready_now(_current)


## 이번 프레임에 나눠 하는 일에 쓸 시간(ms): 기본값, 또는 프레임이 느리면 지난 프레임 시간의 1/4(최대 250ms)
func _frame_budget(base_ms: int) -> int:
	return clampi(int(get_process_delta_time() * 250.0), base_ms, 250)


func _has_marker(id: StringName) -> bool:
	return ResourceLoader.exists(PACKS[id]["marker"])


func _cache_path(id: StringName) -> String:
	return CACHE_DIR.path_join(PACKS[id]["file"])


func _read_text(path: String) -> String:
	return FileAccess.get_file_as_string(path).strip_edges() if FileAccess.file_exists(path) else ""


## 페이지 주소에서 파일 이름·쿼리를 뗀 폴더 주소. 예: https://kosj.github.io/-cozy-acres/
func _page_base_url() -> String:
	var href := str(JavaScriptBridge.eval("window.location.href", true))
	href = href.split("#")[0].split("?")[0]
	return href.substr(0, href.rfind("/") + 1)
