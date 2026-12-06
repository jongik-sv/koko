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
	# 속성 상태이상 (Elem). spawn() 에서 모두 초기화한다 (풀에서 재사용하므로).
	var chill_n := 0 # 냉각 중첩 0~3
	var chill_t := 0.0
	var freeze_t := 0.0 # 빙결: 멈춤, 접촉 피해 없음
	var freeze_imm := 0.0 # 풀린 뒤 다시 얼지 않는 시간
	var shock_t := 0.0 # 감전: 받는 피해 증가
	var shock_hit := 0.0 # 감전 중 죽으면 튀는 번개 피해
	var poison_n := 0 # 중독 중첩 0~10
	var poison_t := 0.0
	var poison_unit := 0.0 # 중첩당 초당 피해
	var poison_tick := 0.0
	var stun_t := 0.0 # 눈부심·경직: 멈춤
	var stun_imm := 0.0
	var bleed_t := 0.0
	var bleed_dps := 0.0
	var bleed_tick := 0.0
	var react_cd := 0.0 # 반응은 한 적에게 0.5초에 한 번
	var stag := 0.0 # 보스·엘리트 무력화 게이지
	var stag_need := 100.0
	var stag_t := 0.0 # 무력화: 멈추고 받는 피해 +30%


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
	e.burn_dps = 0.0
	e.chill_n = 0
	e.chill_t = 0.0
	e.freeze_t = 0.0
	e.freeze_imm = 0.0
	e.shock_t = 0.0
	e.shock_hit = 0.0
	e.poison_n = 0
	e.poison_t = 0.0
	e.poison_unit = 0.0
	e.poison_tick = 0.5
	e.stun_t = 0.0
	e.stun_imm = 0.0
	e.bleed_t = 0.0
	e.bleed_dps = 0.0
	e.bleed_tick = 0.5
	e.react_cd = 0.0
	e.stag = 0.0
	e.stag_need = 100.0 if def.get("boss", false) else 60.0
	e.stag_t = 0.0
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
	elif def.get("ghost", false):
		e.charge_cd = 2.0 + GameRng.rng.randf() * 3.0 # 냉기 구슬 첫 발
	var tex_path: String = def.tex
	if def.has("texs"):
		tex_path = def.texs[GameRng.rng.randi() % def.texs.size()]
	var tex: Texture2D = _tex.get(tex_path)
	if tex == null:
		tex = load(tex_path)
		_tex[tex_path] = tex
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
	_update_shots(delta)
	_update_pools(delta)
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
		_tick_status(e, delta)
		if not e.alive:
			continue
		if e.chill_t > 0.0:
			spd *= 1.0 - e.chill_n * (0.067 if _big(e) else 0.15)
		# 빙결·기절·무력화: 제자리에 멈추고 행동·접촉 피해를 쉰다
		var held := e.freeze_t > 0.0 or e.stun_t > 0.0 or e.stag_t > 0.0
		if held:
			spd = 0.0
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
			# 냉기 구슬: 가까운 플레이어에게 천천히 날아가 맞으면 냉각
			if not held and target != null:
				e.charge_cd -= delta
				if e.charge_cd <= 0.0:
					e.charge_cd = 7.0 + GameRng.rng.randf() * 3.0
					if dist < 140.0 and _shots.size() < MAX_SHOTS:
						_shoot(e.pos + Vector2(0, -e.radius), (target.position - e.pos).normalized() * 62.0, e.dmg * 0.25, "chill")
		if held:
			dir = Vector2.ZERO
		elif e.def.get("charge", false):
			spd = _charge_ai(e, dir, spd, delta)
			if e.charge_state == 2:
				dir = e.charge_dir
		if e.def.get("dive", false) and not held:
			spd = _dive_ai(e, target, dist, spd, delta)
			if e.charge_state == 2:
				dir = Vector2.ZERO
		if e.ai != null and not held:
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
		if target != null and not held and dist < e.radius + target.radius:
			var th: float = target.apply_contact(e.dmg * delta)
			if e.charge_state == 2 and e.def.has("charge_status"):
				target.apply_status(e.def.charge_status)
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
				damage(e, e.burn_dps * 0.5, Vector2.INF, 0.0, false, true, null, Elem.FIRE, false)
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
		else:
			sp.self_modulate = _status_tint(e)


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
				hit_players(e.tgt, r, e.def.get("dive_dmg", 20.0), e.kind + " dive", "shock")
				game.fx.play("en_lightning", e.tgt, 1.2, Color(1.4, 1.4, 1.2), 14.0, true, 0.0, 4.0)
			return 0.0
	return spd


## pos 에서 r 안에 있는 살아 있는 플레이어에게 amount 피해. 맞힌 수를 돌려준다.
## 보스·가고일의 예고 공격 판정. 플레이어 참조를 들고 있지 않고 쏘는 순간 찾는다.
## tag: 로그용 공격 이름. 이 공격으로 쓰러지면 로그를 남긴다 (밸런스 확인용).
func hit_players(pos: Vector2, r: float, amount: float, tag := "", status := "") -> int:
	var n := 0
	for p in game.players:
		if is_instance_valid(p) and p.alive and p.position.distance_to(pos) <= r + p.radius:
			var pid: int = p.get_instance_id()
			if game.time < _hit_until.get(pid, -1.0):
				continue
			_hit_until[pid] = game.time + HIT_GRACE
			p.take_damage(amount)
			if status != "":
				p.apply_status(status)
			n += 1
			if not p.alive and tag != "":
				print("[enemy] player down by %s t=%.0f" % [tag, game.time])
	return n


## src: 피해를 준 플레이어 (직업 패시브 적용용). 없으면 null.
## elem: 속성 (Elem). proc 가 true 면 상태이상을 걸고 반응을 일으킨다.
## 지속 피해(화상·중독·출혈 틱)와 반응 피해는 proc=false 로 불러 연쇄를 막는다.
func damage(e: Enemy, amount: float, from_pos := Vector2.INF, knock := 0.0, crit := false, dot := false, src: Node2D = null, elem := "", proc := true) -> void:
	if not e.alive:
		return
	var be := Elem.base(elem)
	if proc and be != "":
		if be in e.def.get("weak", []):
			amount *= 1.25
		elif be in e.def.get("resist", []):
			amount *= 0.75
		if be == Elem.HOLY and e.def.get("undead", false):
			amount *= 1.3
		amount = _react(e, be, amount, knock)
		if not e.alive:
			return
	if e.vuln_t > 0.0:
		amount *= 1.0 + e.vuln_amt
	if e.shock_t > 0.0:
		amount *= 1.08 if _big(e) else 1.15
	if e.stag_t > 0.0:
		amount *= 1.3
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
	game.fx.damage_number(e.pos + Vector2(0, -e.radius * 2.0), amount, crit, dot, elem)
	if proc and elem != "" and e.hp > 0.0:
		_apply_status(e, elem, amount, knock, src)
	if e.hp <= 0.0:
		_kill(e)


func _kill(e: Enemy) -> void:
	e.alive = false
	e.sprite.hide()
	if e.ai != null:
		e.ai.on_death(e) # 승리 처리(enemy_killed) 전에 로그를 남긴다
		e.ai = null
	game.fx.death_burst(e.pos, e.def.tint, e.elite)
	_on_status_death(e)
	if e.def.has("death_pool") and _pools.size() < MAX_POOLS:
		_add_pool(e.pos, e.def.death_pool)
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


# ---------------------------------------------------------------- 속성 상태이상과 반응

## 반응 횟수 (시험 로그용)
var rx_count := {}
var _chain_depth := 0
var _tmp3: Array = []


## 보스·엘리트·미니 엘리트(heavy): 빙결·기절·경직 대신 무력화 게이지
func _big(e: Enemy) -> bool:
	return e.elite or e.def.get("heavy", false)


func _tick_status(e: Enemy, delta: float) -> void:
	if e.react_cd > 0.0:
		e.react_cd -= delta
	if e.chill_t > 0.0:
		e.chill_t -= delta
		if e.chill_t <= 0.0:
			e.chill_n = 0
	if e.freeze_t > 0.0:
		e.freeze_t -= delta
	if e.freeze_imm > 0.0:
		e.freeze_imm -= delta
	if e.shock_t > 0.0:
		e.shock_t -= delta
	if e.stun_t > 0.0:
		e.stun_t -= delta
	if e.stun_imm > 0.0:
		e.stun_imm -= delta
	if e.stag_t > 0.0:
		e.stag_t -= delta
	if e.poison_t > 0.0:
		e.poison_t -= delta
		e.poison_tick -= delta
		if e.poison_tick <= 0.0:
			e.poison_tick = 0.5
			damage(e, e.poison_n * e.poison_unit * 0.5, Vector2.INF, 0.0, false, true, null, Elem.POISON, false)
		if e.poison_t <= 0.0:
			e.poison_n = 0
	if e.bleed_t > 0.0 and e.alive:
		e.bleed_t -= delta
		e.bleed_tick -= delta
		if e.bleed_tick <= 0.0:
			e.bleed_tick = 0.5
			# 움직이는 동안 2배 (멈춰 있으면 절반만)
			var moving := e.freeze_t <= 0.0 and e.stun_t <= 0.0 and e.stag_t <= 0.0
			damage(e, e.bleed_dps * 0.5 * (2.0 if moving else 1.0), Vector2.INF, 0.0, false, true, null, Elem.BLADE, false)


func _apply_status(e: Enemy, elem: String, amount: float, knock: float, src: Node2D) -> void:
	if elem in e.def.get("immune", []):
		return
	# 주술 패시브: 상태이상 위력·지속 증가
	var pw: float = src.status_power() if src != null and is_instance_valid(src) else 1.0
	var big := _big(e)
	match elem:
		Elem.FIRE:
			# 화상: 3초 동안 맞힌 피해의 60%. 다시 맞으면 시간 갱신, 강한 쪽 유지
			var dps := amount * 0.6 / 3.0 * pw
			e.burn_dps = maxf(e.burn_dps if e.burn_t > 0.0 else 0.0, dps)
			e.burn_t = maxf(e.burn_t, 3.0 * pw)
		Elem.COLD:
			e.chill_t = 2.0 * pw
			if e.freeze_t > 0.0:
				return
			if e.chill_n >= 3:
				if big:
					_stagger(e, 20.0)
				elif e.freeze_imm <= 0.0:
					e.freeze_t = 1.5 * pw
					e.freeze_imm = e.freeze_t + 3.0
					e.chill_n = 0
			else:
				e.chill_n += 1
		Elem.LIGHT:
			e.shock_t = 3.0 * pw
			e.shock_hit = maxf(e.shock_hit, amount * 0.6)
		Elem.POISON:
			var add := 2 if e.vuln_t > 0.0 else 1 # 부식: 취약하면 2배로 쌓인다
			e.poison_n = mini(e.poison_n + add, 10)
			e.poison_t = 4.0 * pw
			e.poison_unit = maxf(e.poison_unit, amount * 0.12 * pw)
		Elem.DARK:
			if e.vuln_t <= 0.0:
				e.vuln_amt = 0.0
			e.vuln_amt = maxf(e.vuln_amt, (0.1 if big else 0.2))
			e.vuln_t = maxf(e.vuln_t, 4.0 * pw)
		Elem.HOLY:
			if big:
				_stagger(e, 6.0)
			elif e.stun_imm <= 0.0:
				e.stun_t = 0.6 * pw
				e.stun_imm = 2.0
		Elem.PHYS, Elem.BLADE:
			if knock >= 60.0:
				if big:
					_stagger(e, 3.0)
				elif e.stun_imm <= 0.0:
					e.stun_t = 0.3
					e.stun_imm = 1.0
			if elem == Elem.BLADE:
				e.bleed_dps = maxf(e.bleed_dps if e.bleed_t > 0.0 else 0.0, amount * 0.15 * pw)
				e.bleed_t = 3.0 * pw


## 보스·엘리트: 빙결·기절·경직 대신 게이지가 찬다. 가득 차면 2초 무력화, 다음엔 1.5배 필요.
## 궁극 노드 '묶기': 작은 적은 빙결, 큰 적(엘리트·보스)은 무력화 게이지를 크게 채운다
func hold(e: Enemy, t: float) -> void:
	if _big(e):
		_stagger(e, e.stag_need * 0.5)
	else:
		e.freeze_t = maxf(e.freeze_t, t)


func _stagger(e: Enemy, v: float) -> void:
	if e.stag_t > 0.0:
		return
	e.stag += v
	if e.stag >= e.stag_need:
		e.stag = 0.0
		e.stag_need *= 1.5
		e.stag_t = 2.0
		e.charge_state = 0
		game.fx.play("en_stagger", e.pos, 1.4, Color(1.6, 1.4, 1.0), 12.0, true, 0.0, e.radius * 2.6)
		game.fx.react_text(e.pos + Vector2(0, -e.radius * 3.0), "무력화!", Color(1.0, 0.85, 0.3))
		game.fx.shake(3.0)
		_count("stagger")


func _count(k: String) -> void:
	rx_count[k] = rx_count.get(k, 0) + 1


## 반응: 이번 타격의 속성(be)과 이미 걸린 상태이상이 만나면 터진다. 바뀐 피해량을 돌려준다.
func _react(e: Enemy, be: String, amount: float, knock: float) -> float:
	if e.react_cd > 0.0:
		return amount
	var name := ""
	var col := Color.WHITE
	match be:
		Elem.FIRE:
			if e.freeze_t > 0.0:
				# 증기 폭발: 얼음이 터지며 주변에 화염 피해, 빙결은 풀린다
				e.freeze_t = 0.0
				_splash(e, 44.0, amount * 1.0, 60.0)
				game.fx.play("rx_steam", e.pos, 1.0, Color(1.3, 1.3, 1.3), 14.0, true, 0.0, 10.0)
				name = "증기 폭발"
				col = Color(1.0, 0.75, 0.5)
			elif e.shock_t > 0.0:
				name = "과부하"
		Elem.LIGHT:
			if e.burn_t > 0.0:
				name = "과부하"
			elif e.chill_t > 0.0 or e.freeze_t > 0.0:
				# 전도: 냉각된 적 사이로 번개가 한 번 더 튄다
				var o := nearest(e.pos, 80.0, {e.id: true})
				if o != null:
					var pts: Array[Vector2] = [e.pos + Vector2(0, -e.radius), o.pos + Vector2(0, -o.radius)]
					game.fx.lightning(pts, Color(1.4, 2.4, 3.2))
					damage(o, amount * 0.5, e.pos, 0.0, false, false, null, Elem.LIGHT, false)
				game.fx.play("rx_conduction", e.pos, 1.0, Color(1.3, 1.5, 1.8), 16.0, true, 0.0, e.radius)
				name = "전도"
				col = Color(0.6, 0.9, 1.0)
		Elem.PHYS:
			if e.freeze_t > 0.0 and not _big(e) and e.hp - amount <= e.max_hp * 0.15:
				# 파쇄: 얼어 있고 체력 15% 이하면 부서지고, 얼음 조각이 주변을 냉각
				game.fx.play("rx_shatter", e.pos, 1.0, Color(1.3, 1.4, 1.6), 14.0, true, 0.0, 10.0)
				in_radius(e.pos, 44.0, _tmp3)
				for o: Enemy in _tmp3:
					if o != e:
						o.chill_n = mini(o.chill_n + 1, 3)
						o.chill_t = 2.0
				e.react_cd = 0.5
				_count("shatter")
				game.fx.react_text(e.pos + Vector2(0, -e.radius * 3.0), "파쇄", Color(0.7, 0.95, 1.0))
				return e.hp + 1.0
		Elem.DARK:
			if e.poison_t > 0.0 and e.vuln_t <= 0.0:
				# 부식: 중독된 적이 취약해지면 독이 2배로 쌓인다 (쌓기는 _apply_status)
				e.poison_n = mini(e.poison_n * 2, 10)
				game.fx.play("rx_corrosion", e.pos, 0.8, Color(1.2, 1.3, 1.2), 12.0, true, 0.0, 8.0)
				name = "부식"
				col = Color(0.7, 1.0, 0.4)
		Elem.POISON:
			if e.vuln_t > 0.0 and e.poison_n == 0:
				game.fx.play("rx_corrosion", e.pos, 0.8, Color(1.2, 1.3, 1.2), 12.0, true, 0.0, 8.0)
				name = "부식"
				col = Color(0.7, 1.0, 0.4)
		Elem.HOLY:
			if e.vuln_t > 0.0:
				# 심판: 취약을 소모해 신성 피해 2배 (죽음의 표식은 남긴다)
				if e.mark_t <= 0.0:
					e.vuln_t = 0.0
				amount *= 2.0
				game.fx.play("rx_judgment", e.pos, 1.0, Color(1.4, 1.3, 1.1), 14.0, true, 0.0, 22.0)
				name = "심판"
				col = Color(1.0, 0.85, 0.4)
	if name == "과부하":
		# 과부하: 감전과 화염이 만나 작은 폭발과 넉백
		_splash(e, 38.0, amount * 0.6, 160.0)
		game.fx.play("rx_overload", e.pos, 0.9, Color(1.3, 1.3, 1.2), 14.0, true, 0.0, 10.0)
		col = Color(1.0, 0.9, 0.4)
	if name != "":
		e.react_cd = 0.5
		_count(name)
		game.fx.react_text(e.pos + Vector2(0, -e.radius * 3.0), name, col)
	return amount


## 반응 피해: 주변 적에게 (상태이상·반응 없이)
func _splash(e: Enemy, r: float, amount: float, knock: float) -> void:
	in_radius(e.pos, r, _tmp3)
	for o: Enemy in _tmp3.duplicate():
		if o != e and o.alive:
			damage(o, amount, e.pos, knock, false, false, null, Elem.FIRE, false)


## 상태이상 중 죽은 적: 화상은 불똥, 감전은 번개, 중독은 독을 옮긴다
func _on_status_death(e: Enemy) -> void:
	if _chain_depth > 2:
		return
	_chain_depth += 1
	if e.burn_t > 0.0:
		var o := nearest(e.pos, 40.0, {e.id: true})
		if o != null and not (Elem.FIRE in o.def.get("immune", [])):
			o.burn_dps = maxf(o.burn_dps if o.burn_t > 0.0 else 0.0, e.burn_dps * 0.5)
			o.burn_t = maxf(o.burn_t, 2.0)
	if e.shock_t > 0.0 and e.shock_hit > 0.0:
		var o := nearest(e.pos, 90.0, {e.id: true})
		if o != null:
			var pts: Array[Vector2] = [e.pos + Vector2(0, -e.radius), o.pos + Vector2(0, -o.radius)]
			game.fx.lightning(pts, Color(2.6, 2.6, 1.2))
			damage(o, e.shock_hit, e.pos, 0.0, false, false, null, Elem.LIGHT, false)
	if e.poison_n >= 2:
		var half := e.poison_n / 2
		in_radius(e.pos, 50.0, _tmp3)
		var k := 0
		for o: Enemy in _tmp3:
			if o == e or not o.alive or Elem.POISON in o.def.get("immune", []):
				continue
			o.poison_n = mini(o.poison_n + half, 10)
			o.poison_t = maxf(o.poison_t, 4.0)
			o.poison_unit = maxf(o.poison_unit, e.poison_unit)
			k += 1
			if k >= 3:
				break
	_chain_depth -= 1


## 상태이상 색조 (우선순위: 빙결 > 기절/무력화 > 감전 > 화상 > 냉각 > 중독 > 취약 > 둔화)
func _status_tint(e: Enemy) -> Color:
	if e.freeze_t > 0.0:
		return Color(1.5, 1.9, 2.6)
	if e.stun_t > 0.0 or e.stag_t > 0.0:
		return Color(2.0, 1.8, 0.7)
	var blink := int(game.time * 8.0) % 2 == 0
	if e.shock_t > 0.0 and blink:
		return Color(1.9, 1.9, 0.7)
	if e.burn_t > 0.0:
		return Color(1.7, 0.8, 0.45) if blink else Color(1.4, 0.95, 0.7)
	if e.chill_t > 0.0 or e.slow_t > 0.0:
		return Color(0.6, 0.95, 1.5)
	if e.poison_t > 0.0:
		return Color(0.75, 1.45, 0.6)
	if e.vuln_t > 0.0:
		return Color(1.35, 0.75, 1.55)
	return Color.WHITE


# ---------------------------------------------------------------- 적의 속성 공격 (냉기 구슬, 독 웅덩이)

const FX2 := "res://assets/sprites/fx2/"
const MAX_SHOTS := 6 # 동시에 날아다니는 냉기 구슬 최대 수 (많으면 피하기 어려움)
const MAX_POOLS := 6
var _shots: Array = [] # [sprite, pos, vel, 남은 시간, 피해, 상태]
var _shot_pool: Array[Sprite2D] = []
var _pools: Array = [] # [sprite, pos, 남은 시간, 반지름, 초당 피해]
var _pool_sprites: Array[Sprite2D] = []
var _orb_tex: Array[Texture2D] = []
var _pool_tex: Array[Texture2D] = []
var _anim_clock := 0.0


func _fx2_tex(arr: Array[Texture2D], name: String, n: int) -> Array[Texture2D]:
	if arr.is_empty():
		for i in n:
			var p := "%s%s_%d.png" % [FX2, name, i]
			if ResourceLoader.exists(p):
				arr.append(load(p))
	return arr


func _shoot(pos: Vector2, vel: Vector2, dmg: float, status: String) -> void:
	var s: Sprite2D = _shot_pool.pop_back() if not _shot_pool.is_empty() else null
	if s == null:
		s = Sprite2D.new()
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		s.material = m
		s.z_index = 4
		add_child(s)
	var tex := _fx2_tex(_orb_tex, "en_frost_orb", 4)
	if not tex.is_empty():
		s.texture = tex[0]
	s.scale = Vector2.ONE * 1.4
	s.self_modulate = Color(1.3, 1.6, 2.0)
	s.position = pos
	s.rotation = vel.angle()
	s.show()
	_shots.append([s, pos, vel, 3.0, dmg, status])


func _update_shots(delta: float) -> void:
	_anim_clock += delta
	var i := 0
	while i < _shots.size():
		var sh: Array = _shots[i]
		sh[1] += sh[2] * delta
		sh[3] -= delta
		var s: Sprite2D = sh[0]
		s.position = sh[1]
		if not _orb_tex.is_empty():
			s.texture = _orb_tex[int(_anim_clock * 10.0 + i) % _orb_tex.size()]
		var gone: bool = sh[3] <= 0.0
		if not gone:
			for p in game.players:
				if is_instance_valid(p) and p.alive and p.position.distance_to(sh[1] + Vector2(0, 10)) < p.radius + 5.0:
					p.take_damage(sh[4])
					if sh[5] != "":
						p.apply_status(sh[5])
					game.fx.play("en_frost_hit", sh[1], 1.2, Color(1.3, 1.5, 1.8), 16.0, true)
					gone = true
					break
		if gone:
			s.hide()
			_shot_pool.append(s)
			_shots.remove_at(i)
		else:
			i += 1


## 정화(사제): 범위 안 적 투사체를 지운다
func clear_shots(pos: Vector2, r: float) -> void:
	var i := 0
	while i < _shots.size():
		if _shots[i][1].distance_to(pos) <= r:
			_shots[i][0].hide()
			_shot_pool.append(_shots[i][0])
			_shots.remove_at(i)
		else:
			i += 1


func _add_pool(pos: Vector2, dps: float) -> void:
	var s: Sprite2D = _pool_sprites.pop_back() if not _pool_sprites.is_empty() else null
	if s == null:
		s = Sprite2D.new()
		s.z_index = -1
		add_child(s)
	var tex := _fx2_tex(_pool_tex, "en_poison_pool", 4)
	if not tex.is_empty():
		s.texture = tex[0]
	s.scale = Vector2.ONE * 0.7
	s.self_modulate = Color(1, 1, 1, 0.85)
	s.position = pos
	s.show()
	_pools.append([s, pos, 2.5, 13.0, dps])


func _update_pools(delta: float) -> void:
	var i := 0
	while i < _pools.size():
		var pl: Array = _pools[i]
		pl[2] -= delta
		var s: Sprite2D = pl[0]
		if not _pool_tex.is_empty():
			s.texture = _pool_tex[int(_anim_clock * 6.0 + i) % _pool_tex.size()]
		s.modulate.a = clampf(pl[2] / 0.5, 0.0, 1.0)
		if pl[2] <= 0.0:
			s.hide()
			_pool_sprites.append(s)
			_pools.remove_at(i)
			continue
		i += 1
		for p in game.players:
			if is_instance_valid(p) and p.alive and p.position.distance_to(pl[1]) < pl[3] + p.radius:
				p.apply_status("poison", pl[4])


## 판 정리: 적 투사체와 웅덩이를 모두 지운다
func clear_hazards() -> void:
	clear_shots(Vector2.ZERO, INF)
	for pl: Array in _pools:
		pl[0].hide()
		_pool_sprites.append(pl[0])
	_pools.clear()


## 자동 플레이용: pos 로 다가오는 적 투사체가 있거나 독 웅덩이 안이면 비켜설 방향
func shot_dodge(pos: Vector2, r: float) -> Vector2:
	for pl: Array in _pools:
		var away: Vector2 = pos + Vector2(0, 10) - pl[1]
		if away.length() < pl[3] + 8.0:
			return away.normalized() if away.length() > 0.5 else Vector2.RIGHT
	for sh: Array in _shots:
		var to: Vector2 = pos - sh[1]
		var v: Vector2 = sh[2]
		if to.length() < r and to.dot(v) > 0.0:
			var side := v.orthogonal().normalized()
			return side if side.dot(to) > 0.0 else -side
	return Vector2.ZERO
