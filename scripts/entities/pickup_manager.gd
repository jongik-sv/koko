class_name PickupManager
extends Node2D
## 경험치 보석과 바닥 아이템. 경험치는 파티 공유(줍는 사람과 상관없이 모두 받음).

const DIR := "res://assets/sprites/items/"
const MAX_GEMS := 350

class Pickup:
	var alive := false
	var kind := "xp" # xp, potion, magnet, chest, coin
	var value := 1
	var pos := Vector2.ZERO
	var pulled := false
	var to: Node2D = null # 자석으로 끌려가는 대상 (금화는 자석을 먹은 사람 몫). 없으면 가장 가까운 사람
	var speed := 0.0
	var sprite: Sprite2D
	var beam: Node2D # 상자 빛기둥 (상자일 때만 보임)

var game: Node
var active: Array = []
var _pool: Array = []
var _tex := {}
var _clock := 0.0


func _ready() -> void:
	z_index = -1
	for k in ["gem_blue", "gem_green", "gem_red", "potion", "magnet", "chest", "coin"]:
		_tex[k] = load(DIR + k + ".png")


func _gem_tex(v: int) -> Texture2D:
	if v >= 25:
		return _tex.gem_red
	if v >= 5:
		return _tex.gem_green
	return _tex.gem_blue


func drop(kind: String, pos: Vector2, value := 1) -> void:
	if kind == "xp":
		var gems := 0
		for p: Pickup in active:
			if p.alive and p.kind == "xp":
				gems += 1
		if gems >= MAX_GEMS:
			# 너무 많으면 가장 먼 보석에 합친다
			var far: Pickup = null
			var fd := -1.0
			for p: Pickup in active:
				if p.alive and p.kind == "xp":
					var d := p.pos.distance_squared_to(pos)
					if d > fd:
						fd = d
						far = p
			if far != null:
				far.value += value
				far.sprite.texture = _gem_tex(far.value)
				return
	var p: Pickup = _pool.pop_back() if not _pool.is_empty() else null
	if p == null:
		p = Pickup.new()
		p.sprite = Sprite2D.new()
		add_child(p.sprite)
	p.alive = true
	p.kind = kind
	p.value = value
	p.pos = game.props.resolve(pos, 5.0) if game != null and game.props != null else pos # 장애물 안에 떨어지지 않게
	p.pulled = false
	p.to = null
	p.speed = 0.0
	p.sprite.texture = _gem_tex(value) if kind == "xp" else _tex[kind]
	p.sprite.scale = Vector2.ONE * (0.42 if kind == "xp" else 0.55)
	p.sprite.self_modulate = Color(1.7, 1.7, 1.7) if kind == "xp" else Color(1.3, 1.3, 1.3)
	p.sprite.position = pos
	p.sprite.show()
	if kind == "chest":
		if p.beam == null:
			p.beam = _make_beam()
			add_child(p.beam)
		p.beam.position = p.pos
		p.beam.show()
	elif p.beam != null:
		p.beam.hide()
	active.append(p)


## 스테이지가 끝나면: 남은 보석·금화·상자를 가장 가까운 플레이어가 곧바로 줍는다
func collect_all() -> void:
	for p: Pickup in active:
		if not p.alive:
			continue
		var pl: Node2D = game.nearest_player(p.pos, p.kind != "potion", p.kind == "potion") # AI 동료는 물약만 (다쳤을 때)
		if pl == null:
			p.alive = false
			continue
		_collect(p, pl)


func pull_all_xp() -> void:
	for p: Pickup in active:
		if p.alive and p.kind == "xp":
			p.pulled = true


## 자석: 맵의 모든 보석과 금화를 끌어온다. 금화는 by(자석을 먹은 사람)에게 간다 (협동에서 금화는 각자 지갑)
## 물약·상자는 끌어오지 않는다 (체력이 가득할 때 물약이 낭비되지 않게, 상자는 직접 열러 가게)
func pull_all_loot(by: Node2D) -> void:
	for p: Pickup in active:
		if not p.alive:
			continue
		if p.kind == "xp":
			p.pulled = true
		elif p.kind == "coin":
			p.pulled = true
			p.to = by


func update(delta: float) -> void:
	_clock += delta
	var i := 0
	while i < active.size():
		var p: Pickup = active[i]
		if not p.alive:
			active[i] = active[active.size() - 1]
			active.pop_back()
			p.sprite.hide()
			if p.beam != null:
				p.beam.hide()
			_pool.append(p)
			continue
		i += 1
		var pl: Node2D = game.nearest_player(p.pos, p.kind != "potion", p.kind == "potion") # AI 동료는 물약만 (다쳤을 때)
		if p.to != null and is_instance_valid(p.to) and p.to.alive:
			pl = p.to
		if pl == null:
			continue
		var to: Vector2 = pl.position + Vector2(0, -8) - p.pos
		var d := to.length()
		if not p.pulled and d < pl.magnet_radius():
			p.pulled = true
		if p.pulled:
			p.speed = minf(p.speed + 700.0 * delta, 420.0)
			p.pos += to / maxf(d, 0.001) * minf(p.speed * delta, d)
			if d < 8.0:
				_collect(p, pl)
				continue
		p.sprite.position = p.pos + Vector2(0, sin(_clock * 4.0 + p.pos.x) * 1.5)
		if p.beam != null and p.kind == "chest":
			p.beam.position = p.pos
			p.beam.modulate.a = 0.75 + 0.25 * sin(_clock * 3.0 + p.pos.x)


func _collect(p: Pickup, pl: Node2D) -> void:
	p.alive = false
	match p.kind:
		"xp":
			game.give_party_xp(p.value)
			game.fx.sfx(p.pos, "gem")
		"potion":
			pl.heal(pl.max_hp * 0.3)
		"magnet":
			pull_all_loot(pl)
			game.hud.toast(Loc.t("자석! 모든 보석과 금화를 끌어옵니다"))
		"chest":
			game.open_chest(pl)
		"coin":
			pl.add_gold(p.value)
			game.fx.play("cel_coin", p.pos, 1.0, Color(1.4, 1.3, 1.0), 14.0, true, 0.0, 6.0)


## 상자 빛기둥 (2026-12-12 사용자: "상자가 바닥에 떨어져있어도 어디 있는지 모르겠어. 빛기둥 같은것으로")
## 그림 없이 꼭짓점 색 그라데이션 + 더하기 섞기. 적 위로 그려 무리 속에서도 보인다
func _make_beam() -> Node2D:
	var root := Node2D.new()
	root.z_as_relative = false
	root.z_index = 3
	var mat := CanvasItemMaterial.new()
	mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var gold := Color(1.0, 0.78, 0.3)
	# 바깥 넓은 빛, 안쪽 가는 심 (아래가 밝고 위로 사라진다)
	for layer: Array in [[13.0, 170.0, 0.32], [5.0, 150.0, 0.55]]:
		var w: float = layer[0]
		var h: float = layer[1]
		var a: float = layer[2]
		var poly := Polygon2D.new()
		poly.material = mat
		poly.polygon = PackedVector2Array([Vector2(-w, 0), Vector2(w, 0), Vector2(w * 0.55, -h), Vector2(-w * 0.55, -h)])
		var bot := Color(gold, a)
		var top := Color(gold, 0.0)
		poly.vertex_colors = PackedColorArray([bot, bot, top, top])
		root.add_child(poly)
	# 바닥 고리
	var ring := Polygon2D.new()
	ring.material = mat
	var pts := PackedVector2Array()
	var cols := PackedColorArray()
	pts.append(Vector2.ZERO)
	cols.append(Color(gold, 0.45))
	for k in 17:
		var t := TAU * k / 16.0
		pts.append(Vector2(cos(t) * 20.0, sin(t) * 8.0))
		cols.append(Color(gold, 0.0))
	var tris: Array = []
	for k in 16:
		tris.append(PackedInt32Array([0, k + 1, k + 2]))
	ring.polygon = pts
	ring.vertex_colors = cols
	ring.polygons = tris
	root.add_child(ring)
	return root


## ai: AI 동료가 찾아갈 것 = 물약만 (2026-12-12)
func nearest_gem(pos: Vector2, max_r: float, ai := false) -> Variant:
	var best: Variant = null
	var bd := max_r * max_r
	for p: Pickup in active:
		if p.alive and (p.kind == "potion" or not ai):
			var d := p.pos.distance_squared_to(pos)
			if d < bd:
				bd = d
				best = p.pos
	return best
