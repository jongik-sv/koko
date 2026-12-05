class_name EnemyManager
extends Node2D
## 모든 적을 한 곳에서 갱신한다. 적마다 _process 를 돌리지 않고 배열을 한 번에 돈다.
## 판정(이동, 피해, 처치)은 authority 에서만 실행한다. 1인 플레이는 항상 authority.

signal enemy_killed(pos: Vector2, kind: String, xp: int, elite: bool)


class Enemy:
	var id := 0
	var kind := ""
	var def: Dictionary
	var hp := 1.0
	var max_hp := 1.0
	var pos := Vector2.ZERO
	var knock := Vector2.ZERO
	var radius := 8.0
	var speed := 40.0
	var dmg := 5.0
	var elite := false
	var alive := false
	var flash := 0.0
	var slow_t := 0.0
	var burn_t := 0.0
	var burn_dps := 0.0
	var burn_tick := 0.0
	var phase := 0.0
	var charge_cd := 3.0
	var charge_state := 0 # 0 걷기, 1 예고, 2 돌진
	var charge_t := 0.0
	var charge_dir := Vector2.ZERO
	var sprite: Sprite2D


var game: Node
var active: Array = []
var _pool: Array = []
var _grid := SpatialGrid.new()
var _tmp: Array = []
var _tmp2: Array = []
var _next_id := 1
var _tex := {}


func _ready() -> void:
	y_sort_enabled = true


func spawn(kind: String, pos: Vector2, hp_mult := 1.0) -> Enemy:
	var def: Dictionary = EnemyDefs.DEFS[kind]
	var e: Enemy = _pool.pop_back() if not _pool.is_empty() else null
	if e == null:
		e = Enemy.new()
		e.sprite = Sprite2D.new()
		add_child(e.sprite)
	e.id = _next_id
	_next_id += 1
	e.kind = kind
	e.def = def
	e.max_hp = def.hp * hp_mult
	e.hp = e.max_hp
	e.pos = pos
	e.knock = Vector2.ZERO
	e.radius = def.radius
	e.speed = def.speed
	e.dmg = def.dmg
	e.elite = def.get("elite", false)
	e.alive = true
	e.flash = 0.0
	e.slow_t = 0.0
	e.burn_t = 0.0
	e.phase = GameRng.rng.randf() * TAU
	e.charge_cd = 3.0
	e.charge_state = 0
	var tex: Texture2D = _tex.get(def.tex)
	if tex == null:
		tex = load(def.tex)
		_tex[def.tex] = tex
	e.sprite.texture = tex
	e.sprite.scale = Vector2.ONE * def.scale
	e.sprite.offset = Vector2(0, -tex.get_height() * 0.38)
	e.sprite.position = pos
	e.sprite.self_modulate = Color.WHITE
	e.sprite.show()
	active.append(e)
	return e


func update(delta: float) -> void:
	# 죽은 적 정리
	var i := 0
	while i < active.size():
		var e: Enemy = active[i]
		if not e.alive:
			active[i] = active[active.size() - 1]
			active.pop_back()
			e.sprite.hide()
			_pool.append(e)
		else:
			i += 1
	_grid.clear()
	for e: Enemy in active:
		_grid.insert(e.pos, e)

	var n := active.size()
	for k in n:
		var e: Enemy = active[k]
		if not e.alive:
			continue
		var target: Node2D = game.nearest_player(e.pos)
		var dir := Vector2.ZERO
		var dist := 0.0
		if target != null:
			var to: Vector2 = target.position - e.pos
			dist = to.length()
			if dist > 0.01:
				dir = to / dist
		var spd := e.speed
		if e.slow_t > 0.0:
			e.slow_t -= delta
			spd *= 0.55
		if e.def.get("weave", false):
			e.phase += delta * 5.0
			dir = dir.rotated(sin(e.phase) * 0.6)
		if e.def.get("charge", false):
			spd = _charge_ai(e, dir, spd, delta)
			if e.charge_state == 2:
				dir = e.charge_dir
		# 서로 밀어내기
		var sep := Vector2.ZERO
		_grid.query(e.pos, e.radius * 2.0, _tmp)
		var cnt := 0
		for o: Enemy in _tmp:
			if o == e or not o.alive:
				continue
			var d := e.pos - o.pos
			var md := e.radius + o.radius
			var d2 := d.length_squared()
			if d2 < md * md and d2 > 0.0001:
				var dl := sqrt(d2)
				var w := 0.2 if e.elite else 1.0
				sep += d / dl * (md - dl) * w
				cnt += 1
				if cnt >= 6:
					break
		e.pos += dir * spd * delta + sep * 0.5 + e.knock * delta
		e.knock = e.knock.move_toward(Vector2.ZERO, 700.0 * delta)
		# 접촉 피해
		if target != null and dist < e.radius + target.radius:
			target.apply_contact(e.dmg * delta)
		# 화상
		if e.burn_t > 0.0:
			e.burn_t -= delta
			e.burn_tick -= delta
			if e.burn_tick <= 0.0:
				e.burn_tick = 0.5
				damage(e, e.burn_dps * 0.5, Vector2.INF, 0.0, false, true)
		# 표시
		var sp := e.sprite
		sp.position = e.pos
		if absf(dir.x) > 0.1:
			sp.flip_h = dir.x < 0.0
		if e.flash > 0.0:
			e.flash -= delta
			sp.self_modulate = Color(3.0, 3.0, 3.0)
		elif e.charge_state == 1:
			sp.self_modulate = Color(2.2, 0.6, 0.9)
		elif e.slow_t > 0.0:
			sp.self_modulate = Color(0.6, 0.95, 1.5)
		elif e.burn_t > 0.0:
			sp.self_modulate = Color(1.5, 0.8, 0.5)
		else:
			sp.self_modulate = Color.WHITE


func _charge_ai(e: Enemy, dir: Vector2, spd: float, delta: float) -> float:
	match e.charge_state:
		0:
			e.charge_cd -= delta
			if e.charge_cd <= 0.0:
				e.charge_state = 1
				e.charge_t = 0.7
				e.charge_dir = dir
		1:
			e.charge_t -= delta
			if e.charge_t <= 0.0:
				e.charge_state = 2
				e.charge_t = 0.65
				game.fx.shake(2.0)
			return 0.0
		2:
			e.charge_t -= delta
			if e.charge_t <= 0.0:
				e.charge_state = 0
				e.charge_cd = 3.5
			return spd * 5.0
	return spd


func damage(e: Enemy, amount: float, from_pos := Vector2.INF, knock := 0.0, crit := false, dot := false) -> void:
	if not e.alive:
		return
	e.hp -= amount
	if not dot:
		e.flash = 0.07
	if knock > 0.0 and from_pos != Vector2.INF and not e.elite:
		e.knock += (e.pos - from_pos).normalized() * knock
	game.fx.damage_number(e.pos + Vector2(0, -e.radius * 2.0), amount, crit, dot)
	if e.hp <= 0.0:
		_kill(e)


func _kill(e: Enemy) -> void:
	e.alive = false
	e.sprite.hide()
	game.fx.death_burst(e.pos, e.def.tint, e.elite)
	if e.def.has("split"):
		for s in 2:
			var off := Vector2.RIGHT.rotated(GameRng.rng.randf() * TAU) * 6.0
			var c := spawn(e.def.split, e.pos + off, e.max_hp / e.def.hp)
			c.knock = off * 20.0
	enemy_killed.emit(e.pos, e.kind, e.def.xp, e.elite)


## p 에서 r 안에 닿는 살아 있는 적을 out 에 담는다.
func in_radius(p: Vector2, r: float, out: Array) -> void:
	out.clear()
	_grid.query(p, r + 20.0, _tmp2)
	for e: Enemy in _tmp2:
		if e.alive and e.pos.distance_squared_to(p) <= (r + e.radius) * (r + e.radius):
			out.append(e)


func nearest(p: Vector2, max_r: float, exclude := {}) -> Enemy:
	var best: Enemy = null
	var bd := max_r * max_r
	for e: Enemy in active:
		if not e.alive or exclude.has(e.id):
			continue
		var d := e.pos.distance_squared_to(p)
		if d < bd:
			bd = d
			best = e
	return best


## 가까운 적부터 count 마리. 투사체 여러 발을 서로 다른 적에게 보낼 때 쓴다.
func nearest_n(p: Vector2, max_r: float, count: int) -> Array:
	var cand: Array = []
	var r2 := max_r * max_r
	for e: Enemy in active:
		if e.alive:
			var d := e.pos.distance_squared_to(p)
			if d < r2:
				cand.append([d, e])
	cand.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	var out: Array = []
	for k in mini(count, cand.size()):
		out.append(cand[k][1])
	return out


func random_in_range(p: Vector2, max_r: float) -> Enemy:
	var cand: Array = []
	var r2 := max_r * max_r
	for e: Enemy in active:
		if e.alive and e.pos.distance_squared_to(p) < r2:
			cand.append(e)
	if cand.is_empty():
		return null
	return cand[GameRng.rng.randi() % cand.size()]


func elite_alive() -> Enemy:
	for e: Enemy in active:
		if e.alive and e.elite:
			return e
	return null
