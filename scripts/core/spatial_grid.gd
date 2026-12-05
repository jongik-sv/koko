class_name SpatialGrid
extends RefCounted
## 균일 격자 공간 해시. 매 프레임 비우고 다시 채운다.
## query() 는 후보만 돌려주므로 거리 검사는 호출한 쪽에서 한다.

var cell := 32.0
var _cells := {}


func clear() -> void:
	_cells.clear()


func _key(p: Vector2) -> Vector2i:
	return Vector2i(floori(p.x / cell), floori(p.y / cell))


func insert(p: Vector2, item: Variant) -> void:
	var k := _key(p)
	var a: Variant = _cells.get(k)
	if a == null:
		a = []
		_cells[k] = a
	a.append(item)


func query(p: Vector2, r: float, out: Array) -> void:
	out.clear()
	var a := _key(p - Vector2(r, r))
	var b := _key(p + Vector2(r, r))
	for x in range(a.x, b.x + 1):
		for y in range(a.y, b.y + 1):
			var c: Variant = _cells.get(Vector2i(x, y))
			if c != null:
				out.append_array(c)
