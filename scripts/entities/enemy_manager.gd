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
	var vuln_t := 0.0 # 약화: 받는 피해 증가
	var vuln_amt := 0.0
	var mark_t := 0.0 # 죽음의 표식
	var thorn_acc := 0.0
	var tgt := Vector2.ZERO # 가고일: 내리꽂을 위치
	var lift := 0.0 # 가고일: 떠오른 높이 (표시만)
	var ghost_t := 0.0 # 유령: 반투명 주기
	var phased := false # 유령: 반투명 중 (받는 피해 절반)
	var ai: BossTreant = null # 보스 전용 행동
	var sprite: Sprite2D


var game: Node
var active: Array = []
var _pool: Array = []
var _grid := SpatialGrid.new()
var _tmp: Array = []
var _tmp2: Array = []
var _next_id := 1
var _tex := {}
var _diving := 0 # 지금 예고 중이거나 내리꽂는 중인 가고일 수 (동시에 MAX_DIVERS 까지)
var _hit_until := {} # 플레이어 instance id -> 예고 공격 피해를 다시 받을 수 있는 시각

const MAX_DIVERS := 2
const HIT_GRACE := 0.5 # 예고 공격에 맞은 뒤 이 시간 동안은 예고 공격 피해를 더 받지 않는다 (겹친 원 연타 방지)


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
	e.vuln_t = 0.0
	e.vuln_amt = 0.0
	e.mark_t = 0.0
	e.thorn_acc = 0.0
	e.phase = GameRng.rng.randf() * TAU
	e.charge_cd = 3.0
	e.charge_state = 0
	e.charge_t = 0.0
	e.tgt = Vector2.ZERO
	e.lift = 0.0
	e.ghost_t = GameRng.rng.randf() * 4.0
	e.phased = false
	e.ai = null
	if def.has("dive"):
		e.charge_cd = 1.5 + GameRng.rng.randf() * 2.0
	var tex: Texture2D = _tex.get(def.tex)
	if tex == null:
		tex = load(def.tex)
		_tex[def.tex] = tex
	e.sprite.texture = tex
	e.sprite.scale = Vector2.ONE * def.scale
	e.sprite.offset = Vector2(0, -tex.get_height() * 0.38)
	e.sprite.position = pos
	e.sprite.self_modulate = Color.WHITE
	e.sprite.modulate = def.get("mod", Color.WHITE)
	e.sprite.show()
	active.append(e)
	if def.get("boss", false):
		e.ai = BossTreant.new(self, e)
	# 분대: 같은 체력 배율로 부하를 주변에 함께 내보낸다
	if def.has("squad"):
		var sq: Array = def.squad
		for k in int(sq[1]):
			var off := Vector2.RIGHT.rotated(TAU * k / float(sq[1])) * (e.radius * 2.6)
			spawn(sq[0], pos + off, hp_mult)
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
	_diving = 0
	for e: Enemy in active:
		_grid.insert(e.pos, e)
		if e.charge_state != 0 and e.def.has("dive"):
			_diving += 1

	var n := active.size()
	for k in n:
		var e: Enemy = active[k]
		if not e.alive:
			continue
		var target: Node2D = game.target_for(e.pos)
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
			spd *= e.def.get("slow_mult", 0.55)
		if e.def.get("weave", false):
			e.phase += delta * 5.0
			dir = dir.rotated(sin(e.phase) * 0.6)
		var is_ghost: bool = e.def.get("ghost", false)
		if is_ghost:
			# 천천히 흔들리며 떠다니고, 4초마다 1.2초 동안 반투명해진다
			e.phase += delta * 1.6
			dir = dir.rotated(sin(e.phase) * 0.8)
			e.ghost_t += delta
			if e.ghost_t >= 4.0:
				e.ghost_t -= 4.0
			e.phased = e.ghost_t >= 2.8
		if e.def.get("charge", false):
			spd = _charge_ai(e, dir, spd, delta)
			if e.charge_state == 2:
				dir = e.charge_dir
		if e.def.get("dive", false):
			spd = _dive_ai(e, target, dist, spd, delta)
			if e.charge_state == 2:
				dir = Vector2.ZERO
		if e.ai != null:
			spd *= e.ai.update(e, delta, target)
			if not e.alive:
				continue
		if e.def.get("heavy", false):
			e.knock = Vector2.ZERO
		# 서로 밀어내기 (유령, 내리꽂는 가고일은 무리를 통과한다)
		var sep := Vector2.ZERO
		if is_ghost or (e.charge_state == 2 and e.def.has("dive")):
			_tmp.clear()
		else:
			_grid.query(e.pos, e.radius * 2.0, _tmp)
		var cnt := 0
		for o: Enemy in _tmp:
			if o == e or not o.alive or o.phased or o.def.get("ghost", false):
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
			var th: float = target.apply_contact(e.dmg * delta)
			if not target.alive:
				print("[enemy] player down by %s contact t=%.0f" % [e.kind, game.time])
			if th > 0.0:
				e.thorn_acc += e.dmg * delta * th * target.might()
				if e.thorn_acc >= 4.0:
					var amt := e.thorn_acc
					e.thorn_acc = 0.0
					damage(e, amt, target.position, 30.0, false, true, target)
		if e.vuln_t > 0.0:
			e.vuln_t -= delta
		if e.mark_t > 0.0:
			e.mark_t -= delta
		# 화상
		if e.burn_t > 0.0:
			e.burn_t -= delta
			e.burn_tick -= delta
			if e.burn_tick <= 0.0:
				e.burn_tick = 0.5
				damage(e, e.burn_dps * 0.5, Vector2.INF, 0.0, false, true)
		# 표시
		var sp := e.sprite
		sp.position = e.pos + Vector2(0, -e.lift)
		if is_ghost:
			sp.modulate.a = 0.35 if e.phased else 0.85
		if absf(dir.x) > 0.1:
			sp.flip_h = dir.x < 0.0
		if e.flash > 0.0:
			e.flash -= delta
			sp.self_modulate = Color(3.0, 3.0, 3.0)
		elif e.mark_t > 0.0:
			sp.self_modulate = Color(2.0, 0.5, 1.4)
		elif e.charge_state == 1:
			sp.self_modulate = Color(2.2, 0.6, 0.9)
		elif e.ai != null and e.ai.winding():
			sp.self_modulate = Color(1.8, 1.2, 0.7)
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


## 가고일: 걷다가 가까워지면 대상 위치에 예고 원 -> 잠시 뒤 그 자리로 내리꽂혀 범위 피해.
## charge_state 0 걷기, 1 떠올라 예고, 2 내리꽂기. 돌려주는 값은 이번 프레임 걷는 속도.
func _dive_ai(e: Enemy, target: Node2D, dist: float, spd: float, delta: float) -> float:
	var r: float = e.def.get("dive_r", 24.0)
	match e.charge_state:
		0:
			e.charge_cd -= delta
			e.lift = move_toward(e.lift, 0.0, 60.0 * delta)
			if e.charge_cd <= 0.0 and target != null and dist < 150.0:
				if _diving >= MAX_DIVERS:
					# 동시에 여러 마리가 덮치지 않게 순서를 기다린다
					e.charge_cd = 0.4 + GameRng.rng.randf() * 0.6
					return spd
				_diving += 1
				e.charge_state = 1
				e.charge_t = 0.8
				e.tgt = target.position
				game.fx.telegraph(e.tgt, r, 0.8 + 0.18)
		1:
			e.charge_t -= delta
			e.lift = move_toward(e.lift, 18.0, 40.0 * delta)
			if e.charge_t <= 0.0:
				e.charge_state = 2
				e.charge_t = 0.18
			return 0.0
		2:
			e.charge_t -= delta
			var step := e.tgt - e.pos
			var k := clampf(delta / maxf(e.charge_t + delta, 0.001), 0.0, 1.0)
			e.pos += step * k
			e.lift = move_toward(e.lift, 0.0, 120.0 * delta)
			if e.charge_t <= 0.0:
				e.pos = e.tgt
				e.lift = 0.0
				e.charge_state = 0
				e.charge_cd = 4.0 + GameRng.rng.randf() * 1.5
				game.fx.ring(e.tgt, r * 1.2, Color(0.9, 0.8, 1.0), 0.35)
				game.fx.shake(1.5)
				hit_players(e.tgt, r, e.def.get("dive_dmg", 20.0), e.kind + " dive")
			return 0.0
	return spd


## pos 에서 r 안에 있는 살아 있는 플레이어에게 amount 피해. 맞힌 수를 돌려준다.
## 보스·가고일의 예고 공격 판정. 플레이어 참조를 들고 있지 않고 쏘는 순간 찾는다.
## tag: 로그용 공격 이름. 이 공격으로 쓰러지면 로그를 남긴다 (밸런스 확인용).
func hit_players(pos: Vector2, r: float, amount: float, tag := "") -> int:
	var n := 0
	for p in game.players:
		if is_instance_valid(p) and p.alive and p.position.distance_to(pos) <= r + p.radius:
			var pid: int = p.get_instance_id()
			if game.time < _hit_until.get(pid, -1.0):
				continue
			_hit_until[pid] = game.time + HIT_GRACE
			p.take_damage(amount)
			n += 1
			if not p.alive and tag != "":
				print("[enemy] player down by %s t=%.0f" % [tag, game.time])
	return n


## src: 피해를 준 플레이어 (직업 패시브 적용용). 없으면 null.
func damage(e: Enemy, amount: float, from_pos := Vector2.INF, knock := 0.0, crit := false, dot := false, src: Node2D = null) -> void:
	if not e.alive:
		return
	if e.vuln_t > 0.0:
		amount *= 1.0 + e.vuln_amt
	if e.phased:
		amount *= 0.5
	if src != null:
		if src.class_id == "hunter" and e.hp < e.max_hp * 0.2:
			amount *= 2.0
		elif src.class_id == "priest" and e.def.get("undead", false):
			amount *= 1.5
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
	if e.ai != null:
		e.ai.on_death(e) # 승리 처리(enemy_killed) 전에 로그를 남긴다
		e.ai = null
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


## 범위 안에서 체력 비율이 가장 낮은 적 (처형의 춤).
func weakest_in_range(p: Vector2, max_r: float) -> Enemy:
	var best: Enemy = null
	var br := INF
	var r2 := max_r * max_r
	for e: Enemy in active:
		if e.alive and e.pos.distance_squared_to(p) < r2:
			var r := e.hp / e.max_hp + (0.0 if e.elite else 0.01) + e.pos.distance_squared_to(p) * 0.000001
			if r < br:
				br = r
				best = e
	return best


## 범위 안에서 최대 체력이 가장 큰 적 (표식, 금서).
func toughest_in_range(p: Vector2, max_r: float) -> Enemy:
	var best: Enemy = null
	var bh := -1.0
	var r2 := max_r * max_r
	for e: Enemy in active:
		if e.alive and e.pos.distance_squared_to(p) < r2 and e.hp > bh:
			bh = e.hp
			best = e
	return best


## HUD 체력바에 보일 적: 보스가 있으면 보스, 아니면 엘리트.
func elite_alive() -> Enemy:
	var found: Enemy = null
	for e: Enemy in active:
		if e.alive and e.def.get("boss", false):
			return e
		if found == null and e.alive and e.elite:
			found = e
	return found
