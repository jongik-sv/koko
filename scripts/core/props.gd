class_name Props
extends Node2D
## 맵 장식과 장애물. 닫힌 경기장(Game.ARENA) 전체를 판 시작 때 한 번 배치한다.
## 배치는 (판 시드) 로만 정하므로 협동 참가자 모두 같은 자리에 같은 장애물이 생긴다 (네트워크 전송 없음).
##
## 스테이지 정의의 "props" 항목: [{"tex": 경로, "weight": 가중치, "scale": 배율}]
## "prop_density": 칸(CELL) 하나에 장식이 놓일 확률. 그림이 없으면 아무것도 그리지 않는다.
##
## 장애물: FOOT 표에 있는 그림(바위·기둥·석상 등)은 밑동에 충돌 원을 두어 막는다.
## 원근(위에서 비스듬히)이라 그림 전체가 아니라 바닥에 닿는 밑동만 막는다.
## - resolve(pos, r): 원을 장애물 밖으로 밀어낸다 (법선 방향 → 벽을 따라 미끄러진다)
## - steer(dir, ...): 앞에 장애물이 있으면 접선 쪽으로 방향을 튼다 (적·자동 조작)
## - blocks(p): 점이 장애물 안인지 (적 투사체 차단)
## 시험: --no-obstacles (그림은 그대로, 충돌만 끔), --debug-obstacles (충돌 원 표시)

const CELL := 96.0
## 막는 그림: 파일 이름 -> 충돌 원 [[x, y, 반지름], ...]. 원점은 장식 위치(그림 밑동), 위가 -y.
const FOOT := {
	"gravestone": [[1.0, -4.0, 11.0]],
	"obelisk": [[0.0, -5.0, 10.0]],
	"pillar_broken": [[0.0, -4.0, 10.0]],
	"pillar_rune": [[0.0, -4.0, 11.0]],
	"root_block": [[0.0, -7.0, 17.0]],
	"rubble": [[-11.0, -9.0, 12.0], [0.0, -9.0, 12.0], [11.0, -9.0, 12.0]],
	"statue_head": [[0.0, -9.0, 17.0]],
}
const COUNT_MIN := 10 # 장애물 수 (판마다 10~14)
const COUNT_MAX := 14
const GAP := 44.0 # 장애물 사이·벽과의 최소 통로 (플레이어 지름 14 × 3)
const CLEAR_R := 150.0 # 시작 지점 둘레는 비운다
const PAD := 36.0 # 격자 칸에 원을 넣을 때 여유 (가장 큰 보통 적 반지름 + 앞보기 거리)
const GRID := 32.0
const LOOK := 14.0 # 조향 앞보기 거리

var _defs: Array = []
var _texs: Array[Texture2D] = []
var bounds := Rect2() # 예전 호환 (배치는 Game.ARENA 기준)
## 막는 장식: [위치, 감싸는 반지름]. 장식 배치·사당 배치용
var solids: Array = []
var _circles := PackedFloat32Array() # 충돌 원 [x, y, r, ...]
var _cells: Array = [] # 격자 칸 -> PackedFloat32Array (그 칸 근처 원)
var _gw := 0
var _gh := 0
var _origin := Vector2.ZERO
var _off := false
var _debug := false
var _shadow: Node2D


func setup(stage: Dictionary, run_seed: int) -> void:
	var args := OS.get_cmdline_user_args()
	_off = args.has("--no-obstacles")
	_debug = args.has("--debug-obstacles")
	for d: Dictionary in stage.get("props", []):
		if not ResourceLoader.exists(d.tex):
			continue
		_defs.append(d)
		_texs.append(load(d.tex))
	var area: Rect2 = Game.ARENA
	# 판의 난수(GameRng.rng)는 건드리지 않는다: 시드 재현과 참가자 쪽 배치가 어긋나지 않게
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(run_seed, 0x50117))
	var solid_k: Array[int] = []
	var deco_k: Array[int] = []
	for i in _defs.size():
		if FOOT.has(_key(i)):
			solid_k.append(i)
		else:
			deco_k.append(i)
	# 1) 장애물: 서로·벽과 GAP 이상 떨어지게, 시작 지점 둘레는 비운다
	var want := rng.randi_range(COUNT_MIN, COUNT_MAX) if not solid_k.is_empty() else 0
	var tries := 0
	while solids.size() < want and tries < want * 40:
		tries += 1
		var k := _pick(solid_k, rng)
		var flip := rng.randf() < 0.5
		var sc: float = _defs[k].get("scale", 1.0)
		var foot: Array = FOOT[_key(k)]
		var br := _bound(foot) * sc
		var pos := Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y))
		if not area.grow(-(br + GAP)).has_point(pos) or pos.length() < CLEAR_R + br:
			continue
		var ok := true
		for s: Array in solids:
			if pos.distance_to(s[0]) < br + s[1] + GAP:
				ok = false
				break
		if not ok:
			continue
		solids.append([pos, br])
		_place(k, pos, flip)
		for c: Array in foot:
			_circles.append_array([pos.x + (-c[0] if flip else c[0]) * sc, pos.y + c[1] * sc, c[2] * sc])
	# 2) 장식(지나갈 수 있는 것): 칸마다 확률로. 장애물·벽·시작 지점과 겹치지 않게
	var density: float = stage.get("prop_density", 0.18) * 0.6
	if not deco_k.is_empty():
		for y in range(floori(area.position.y / CELL), ceili(area.end.y / CELL)):
			for x in range(floori(area.position.x / CELL), ceili(area.end.x / CELL)):
				if rng.randf() >= density:
					continue
				var k := _pick(deco_k, rng)
				var pos := Vector2((x + 0.15 + rng.randf() * 0.7) * CELL, (y + 0.15 + rng.randf() * 0.7) * CELL)
				var flip := rng.randf() < 0.5
				if not area.grow(-28.0).has_point(pos) or pos.length() < 60.0:
					continue
				if clearance(pos) < 10.0:
					continue
				_place(k, pos, flip)
	_build_grid(area)
	_make_shadows()
	print("[props] obstacles=%d circles=%d off=%s" % [solids.size(), _circles.size() / 3, _off])


## 예전 호출 호환: 경기장 전체를 미리 배치하므로 할 일이 없다
func refresh(_center: Vector2) -> void:
	pass


func _key(i: int) -> String:
	return String(_defs[i].tex).get_file().get_basename()


func _pick(ks: Array[int], rng: RandomNumberGenerator) -> int:
	var total := 0.0
	for k in ks:
		total += _defs[k].get("weight", 1.0)
	var r := rng.randf() * total
	for k in ks:
		r -= _defs[k].get("weight", 1.0)
		if r <= 0.0:
			return k
	return ks[ks.size() - 1]


func _bound(foot: Array) -> float:
	var b := 0.0
	for c: Array in foot:
		b = maxf(b, Vector2(c[0], c[1]).length() + c[2])
	return b


func _place(k: int, pos: Vector2, flip: bool) -> void:
	var s := Sprite2D.new()
	s.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	s.texture = _texs[k]
	s.offset = Vector2(0, -_texs[k].get_height() * 0.5 + 3.0) # 밑동이 칸 위치에 닿게
	s.position = pos
	s.scale = Vector2.ONE * _defs[k].get("scale", 1.0)
	s.flip_h = flip
	add_child(s)


# ---------------------------------------------------------------- 충돌

func _build_grid(area: Rect2) -> void:
	_origin = area.position
	_gw = ceili(area.size.x / GRID)
	_gh = ceili(area.size.y / GRID)
	_cells.clear()
	if _circles.is_empty():
		return
	_cells.resize(_gw * _gh)
	for i in _cells.size():
		_cells[i] = PackedFloat32Array()
	for i in range(0, _circles.size(), 3):
		var c := Vector2(_circles[i], _circles[i + 1])
		var rr := _circles[i + 2] + PAD
		var x0 := clampi(floori((c.x - rr - _origin.x) / GRID), 0, _gw - 1)
		var x1 := clampi(floori((c.x + rr - _origin.x) / GRID), 0, _gw - 1)
		var y0 := clampi(floori((c.y - rr - _origin.y) / GRID), 0, _gh - 1)
		var y1 := clampi(floori((c.y + rr - _origin.y) / GRID), 0, _gh - 1)
		for gy in range(y0, y1 + 1):
			for gx in range(x0, x1 + 1):
				var arr: PackedFloat32Array = _cells[gy * _gw + gx]
				arr.append_array([c.x, c.y, _circles[i + 2]])
				_cells[gy * _gw + gx] = arr


## pos 근처 원들 (r 이 PAD 보다 크면 전체)
func _near(pos: Vector2, r: float) -> PackedFloat32Array:
	if _off or _cells.is_empty():
		return PackedFloat32Array()
	if r > PAD:
		return _circles
	var gx := clampi(floori((pos.x - _origin.x) / GRID), 0, _gw - 1)
	var gy := clampi(floori((pos.y - _origin.y) / GRID), 0, _gh - 1)
	return _cells[gy * _gw + gx]


## 반지름 r 인 원을 장애물 밖으로 밀어낸다 (법선 방향이라 비스듬히 부딪히면 미끄러진다)
func resolve(pos: Vector2, r: float) -> Vector2:
	var c := _near(pos, r)
	if c.is_empty():
		return pos
	for _pass in 2:
		var moved := false
		for i in range(0, c.size(), 3):
			var dx := pos.x - c[i]
			var dy := pos.y - c[i + 1]
			var md := c[i + 2] + r
			if absf(dx) >= md or absf(dy) >= md:
				continue
			var d2 := dx * dx + dy * dy
			if d2 >= md * md:
				continue
			if d2 > 0.0001:
				var k := md / sqrt(d2)
				pos = Vector2(c[i] + dx * k, c[i + 1] + dy * k)
			else:
				pos = Vector2(c[i], c[i + 1] + md)
			moved = true
		if not moved:
			break
	return pos


## 가려는 방향 앞(LOOK 안)에 장애물이 있으면 그 둘레를 도는 접선 쪽으로 튼다. 길이는 dir 그대로.
## side: 정면으로 부딪힐 때 돌 쪽 (+1 / -1, 개체마다 고정이면 흔들리지 않는다)
func steer(pos: Vector2, dir: Vector2, r: float, side := 1.0) -> Vector2:
	if dir == Vector2.ZERO:
		return dir
	var c := _near(pos, r)
	if c.is_empty():
		return dir
	var ln := dir.length()
	var n := dir / ln
	var best := INF
	var out := dir
	for i in range(0, c.size(), 3):
		var to := Vector2(c[i] - pos.x, c[i + 1] - pos.y)
		var ahead := to.dot(n)
		if ahead <= 0.0:
			continue
		var md := c[i + 2] + r + 1.0
		var dist := to.length()
		if dist - md > LOOK or dist >= best:
			continue
		var lat := n.cross(to) # 원 중심이 진행 방향 옆으로 얼마나 벗어났나 (부호 = 쪽)
		if absf(lat) >= md:
			continue # 비켜 지나간다
		best = dist
		# 접선 둘 중 진행 방향과 같은 쪽 (n·t = |lat|/dist). 정면이면 side 쪽
		var t := Vector2(-to.y, to.x) / maxf(dist, 0.001) * (-signf(lat) if absf(lat) > 0.5 else side)
		# 가까울수록 접선 쪽으로 (닿아 있으면 거의 접선)
		var w := clampf(1.0 - (dist - md) / LOOK, 0.0, 1.0)
		out = (n * (1.0 - w) + t * (0.35 + 0.65 * w)).normalized() * ln
	return out


## 겉면까지 m(≤ PAD) 안쪽인 장애물에서 멀어지는 방향, 가까울수록 크게 (자동 조작이 벽처럼 피한다)
func push(pos: Vector2, m := 32.0) -> Vector2:
	var c := _near(pos, 0.0)
	var v := Vector2.ZERO
	for i in range(0, c.size(), 3):
		var d := Vector2(pos.x - c[i], pos.y - c[i + 1])
		var dl := d.length()
		var gap := dl - c[i + 2]
		if gap < m and dl > 0.001:
			v += d / dl * (1.0 - maxf(gap, 0.0) / m)
	return v


## 점이 장애물 안인가 (적 투사체)
func blocks(p: Vector2) -> bool:
	var c := _near(p, 0.0)
	for i in range(0, c.size(), 3):
		var dx := p.x - c[i]
		var dy := p.y - c[i + 1]
		if dx * dx + dy * dy < c[i + 2] * c[i + 2]:
			return true
	return false


## 가장 가까운 장애물 겉면까지 거리 (없으면 INF). 사당·장식 배치용
func clearance(p: Vector2) -> float:
	var best := INF
	for i in range(0, _circles.size(), 3):
		best = minf(best, Vector2(_circles[i], _circles[i + 1]).distance_to(p) - _circles[i + 2])
	return best


# ---------------------------------------------------------------- 그림

## 막는 장식 밑에 진한 그림자 (단단해 보이게). 디버그면 충돌 원도.
func _make_shadows() -> void:
	_shadow = Node2D.new()
	_shadow.z_index = -8 # 바닥(-10)·벽(-9) 위, 캐릭터 아래
	_shadow.draw.connect(_draw_shadows)
	add_child(_shadow)
	if _debug:
		var dbg := Node2D.new()
		dbg.z_index = 60
		dbg.draw.connect(_draw_debug.bind(dbg))
		add_child(dbg)


func _draw_shadows() -> void:
	for s: Array in solids:
		var p: Vector2 = s[0]
		var r: float = s[1]
		_shadow.draw_set_transform(p + Vector2(0, -r * 0.3), 0.0, Vector2(1.0, 0.42))
		_shadow.draw_circle(Vector2.ZERO, r * 1.05, Color(0, 0, 0, 0.22))
		_shadow.draw_circle(Vector2.ZERO, r * 0.8, Color(0, 0, 0, 0.25))
	_shadow.draw_set_transform(Vector2.ZERO)


func _draw_debug(n: Node2D) -> void:
	var src := PackedFloat32Array() if _off else _circles
	for i in range(0, src.size(), 3):
		n.draw_arc(Vector2(src[i], src[i + 1]), src[i + 2], 0.0, TAU, 24, Color(1, 0.2, 0.2, 0.9), 1.0)
