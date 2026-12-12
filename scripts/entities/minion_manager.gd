class_name MinionManager
extends Node2D
## 아군 소환수(강령술사의 해골 하수인 등). 적처럼 배열로 한꺼번에 갱신한다.
## 소환수는 맞지 않고 수명이 다하면 사라진다. 피해는 주인(src)의 직업 패시브를 그대로 받는다.

const TEX := preload("res://assets/sprites/enemies/skeleton.png")
const MAX_TOTAL := 60
const SPEED := 96.0
## 망자의 군단 해골 기사: 내려치기 범위, 땅에 떨어질 때 충격 (반지름, 피해 배수)
const CLEAVE_R := 30.0
const LAND_R := 56.0
const LAND_MULT := 3.0

class Minion:
	var pos: Vector2
	var owner: Node2D
	var life := 0.0
	var dmg := 0.0
	var atk := 0.0
	var big := false
	var slot := 0.0 # 주인 주변 대기 위치 각도
	var sprite: Sprite2D

var game: Node
var active: Array[Minion] = []
var _pool: Array[Sprite2D] = []
var _tmp: Array = []


func summon(owner: Node2D, pos: Vector2, life: float, dmg: float, big := false) -> void:
	if active.size() >= MAX_TOTAL:
		# 가장 오래된 것을 밀어낸다
		_despawn(0)
	var m := Minion.new()
	m.pos = pos
	m.owner = owner
	m.life = life
	m.dmg = dmg
	m.big = big
	m.slot = GameRng.rng.randf() * TAU
	m.sprite = _pool.pop_back() if not _pool.is_empty() else _new_sprite()
	m.sprite.show()
	# 2026-12-11 사용자: "하수인이 너무 작아서 보이지도 않아" → 0.45 → 0.75 (적 해골 0.55 보다 크게), 해골 기사 0.62 → 1.0
	m.sprite.scale = Vector2.ONE * (1.0 if big else 0.75)
	m.sprite.self_modulate = Color(0.8, 1.9, 0.9) if big else Color(0.6, 1.4, 0.7)
	m.sprite.position = pos
	active.append(m)
	game.fx.death_burst(pos, Color(0.5, 1.6, 0.6), big)
	if big:
		# 땅을 뚫고 나오며 둘레를 친다
		_tmp.clear()
		game.enemies.in_radius(pos, LAND_R, _tmp)
		game.enemies.dmg_tag = Loc.t("궁극기")
		for o: EnemyManager.Enemy in _tmp:
			game.enemies.damage(o, dmg * LAND_MULT, pos, 90.0, false, false, owner, Elem.PHYS)
		game.enemies.dmg_tag = ""


func count_for(owner: Node2D) -> int:
	var n := 0
	for m in active:
		if m.owner == owner:
			n += 1
	return n


func clear_all() -> void:
	while not active.is_empty():
		_despawn(active.size() - 1)


func update(delta: float) -> void:
	var i := 0
	while i < active.size():
		var m := active[i]
		m.life -= delta
		if m.life <= 0.0 or not is_instance_valid(m.owner):
			_despawn(i)
			continue
		i += 1
		m.atk -= delta
		var reach := 12.0 if not m.big else 16.0
		var e: EnemyManager.Enemy = game.enemies.nearest(m.pos, 200.0)
		var goal: Vector2
		if e != null and e.pos.distance_to(m.owner.position) < 260.0:
			goal = e.pos
			if m.pos.distance_to(e.pos) <= reach + e.radius:
				goal = m.pos
				if m.atk <= 0.0:
					m.atk = 0.6
					game.enemies.dmg_tag = Loc.t("궁극기") if m.big else Loc.t("소환수") # 망자의 군단 해골 기사는 궁극기 몫
					if m.big:
						# 해골 기사: 내려치면 둘레의 적도 같이 벤다 (2026-12-10, 사용자: "강령술사 궁극기가 좀 안좋아")
						_tmp.clear()
						game.enemies.in_radius(e.pos, CLEAVE_R, _tmp)
						for o: EnemyManager.Enemy in _tmp:
							game.enemies.damage(o, m.dmg, m.pos, 50.0, false, false, m.owner, Elem.PHYS)
						game.fx.ring(e.pos, CLEAVE_R, Color(0.6, 1.6, 0.7), 0.25)
					else:
						game.enemies.damage(e, m.dmg, m.pos, 50.0, false, false, m.owner, Elem.PHYS)
					game.enemies.dmg_tag = ""
		else:
			goal = m.owner.position + Vector2.RIGHT.rotated(m.slot) * 30.0
		var to := goal - m.pos
		if to.length() > 2.0:
			var sp := SPEED * (1.3 if m.big else 1.0)
			if to.length() > 260.0:
				sp *= 3.0 # 멀리 떨어지면 따라잡는다
			m.pos += to.normalized() * minf(sp * delta, to.length())
			m.sprite.flip_h = to.x < 0.0
		m.sprite.position = m.pos
		m.sprite.modulate.a = clampf(m.life / 0.6, 0.0, 1.0)


func _despawn(i: int) -> void:
	var m := active[i]
	m.sprite.hide()
	_pool.append(m.sprite)
	active.remove_at(i)


func _new_sprite() -> Sprite2D:
	var s := Sprite2D.new()
	s.texture = TEX
	s.offset = Vector2(0, -TEX.get_height() * 0.5)
	add_child(s)
	return s
