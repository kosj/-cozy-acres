class_name ResKeep
extends Object
## 장소를 오갈 때마다 같은 모델을 처음부터 다시 읽지 않게, 한 번 불러온 무거운 리소스(모델 씬)를 붙잡아 둔다.
##
## 마을 모델(주민 4명, 건물, 소품)은 코드에서 load() 로 불러와서, 마을을 떠나 씬이 사라지면 함께 풀렸다가
## 다시 올 때마다 새로 읽었다(주민 한 명에 30ms 남짓, 휴대폰에서는 그 몇 배). 붙잡아 두면 두 번째부터는 바로 쓴다.

static var _held := {}


## load() 와 같지만 한 번 읽은 것은 계속 쥐고 있다.
static func load_kept(path: String) -> Resource:
	var r: Resource = _held.get(path)
	if r == null:
		r = load(path)
		if r:
			_held[path] = r
	return r


static func count() -> int:
	return _held.size()
