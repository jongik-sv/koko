class_name Props
extends Node2D
## 맵 장식(기둥, 무덤, 수풀 등)을 바닥 위에 흩뿌린다. 무한 맵이라 화면 주변 칸만 그린다.
## 칸마다 (칸 좌표, 판 시드) 해시로 놓을지·무엇을 놓을지 정하므로, 같은 판이면 협동 참가자 모두 같은 자리에 보인다.
##
## 스테이지 정의의 "props" 항목: [{"tex": 경로, "weight": 가중치, "scale": 배율, "solid": 막는지}]
## "prop_density": 칸(CELL) 하나에 장식이 놓일 확률. 그림이 없으면 아무것도 그리지 않는다.

const CELL := 96.0
const VIEW := Vector2(420, 260) # 화면 반너비/반높이 + 여유

var _defs: Array = []
var _texs: Array[Texture2D] = []
var _total := 0.0
var _density := 0.0
var _seed := 0
var _pool: Array[Sprite2D] = []
var _used := 0
var _last_cell := Vector2i(1 << 30, 0)
## 막는 장식: [위치, 반지름]. 이동 충돌은 M3 이후 (지금은 그림만).
var solids: Array = []


func setup(stage: Dictionary, run_seed: int) -> void:
	_seed = run_seed
	_density = stage.get("prop_density", 0.18)
	for d: Dictionary in stage.get("props", []):
		if not ResourceLoader.exists(d.tex):
			continue
		_defs.append(d)
		_texs.append(load(d.tex))
		_total += d.get("weight", 1.0)


func refresh(center: Vector2) -> void:
	if _defs.is_empty():
		return
	var cc := Vector2i(floori(center.x / CELL), floori(center.y / CELL))
	if cc == _last_cell:
		return
	_last_cell = cc
	_used = 0
	solids.clear()
	var rx := ceili(VIEW.x / CELL)
	var ry := ceili(VIEW.y / CELL)
	for y in range(cc.y - ry, cc.y + ry + 1):
		for x in range(cc.x - rx, cc.x + rx + 1):
			_cell(x, y)
	for i in range(_used, _pool.size()):
		_pool[i].hide()


func _cell(x: int, y: int) -> void:
	var h := hash(Vector3i(x, y, _seed))
	if float(h & 0xffff) / 65535.0 >= _density:
		return
	# 시작 지점 주변은 비워 둔다
	if absi(x) <= 1 and absi(y) <= 1:
		return
	var pick := float((h >> 16) & 0xffff) / 65535.0 * _total
	var k := 0
	for i in _defs.size():
		pick -= _defs[i].get("weight", 1.0)
		if pick <= 0.0:
			k = i
			break
	var jx := float((h >> 8) & 0xff) / 255.0
	var jy := float((h >> 24) & 0xff) / 255.0
	var pos := Vector2((x + 0.15 + jx * 0.7) * CELL, (y + 0.15 + jy * 0.7) * CELL)
	var s := _sprite()
	var d: Dictionary = _defs[k]
	s.texture = _texs[k]
	s.offset = Vector2(0, -_texs[k].get_height() * 0.5 + 3.0) # 밑동이 칸 위치에 닿게
	s.position = pos
	s.scale = Vector2.ONE * d.get("scale", 1.0)
	s.flip_h = (h & 0x100) != 0
	if d.get("solid", false):
		solids.append([pos, d.get("radius", 10.0)])


func _sprite() -> Sprite2D:
	if _used >= _pool.size():
		var s := Sprite2D.new()
		s.offset = Vector2(0, -8)
		s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		add_child(s)
		_pool.append(s)
	var s := _pool[_used]
	_used += 1
	s.show()
	return s
