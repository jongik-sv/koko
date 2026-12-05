class_name Player
extends Node2D
## 플레이어 캐릭터. 그룹 "players" 에 들어간다 (전역 싱글톤 아님).
## 입력은 자기 peer 의 로컬 플레이어만 읽는다. 판정(피해, 스킬 발사)은 authority 에서 돈다.
##
## 능력치 = 직업 기본값 × 패시브 × 시간제 버프. 버프는 오라가 매 틱 갱신한다.
## 버프 키: might, haste(공격 속도), area, speed, armor, crit, magnet, duration, all(전 능력치), amount

signal died(player: Player)
signal leveled_up(player: Player)

const ULT_TIME := 8.0
## 점멸: 짧은 순간이동 회피기
const BLINK_CD := 7.0
const BLINK_DIST := 84.0

var peer_id := 1
var class_id := "mage"
var cdef: Dictionary
var display_name := ""
var radius := 7.0
var base_max_hp := 100.0
var max_hp := 100.0
var hp := 100.0
var base_speed := 80.0
var facing := Vector2.RIGHT
var move_dir := Vector2.ZERO
## HUD 궁극기 버튼을 눌렀을 때 다음 틱에 쓴다
var ult_request := false
var blink_request := false
var blink_cd := 0.0
## 테스트 보고용: 받은 피해 합계, 가장 낮았던 체력 비율
var dmg_taken := 0.0
var min_hp_ratio := 1.0
## 최근 3초 받은 피해 (부딪힘 / 그 밖의 공격). 쓰러질 때 원인을 로그로 남긴다
var _recent := {"contact": 0.0, "hit": 0.0}
var _contact_flag := false
var weapons: Array[Weapon] = []
var passives := {}
var level := 1
var xp := 0
var xp_next := 5
var pending_levels := 0
var ult_charge := 0.0
var ult_t := 0.0 # 궁극기 남은 시간 (HUD 표시용)
var ult_total := 1.0
var alive := true
var autoplay := false
var game: Node

# 전투 상태
var buffs := {} # id -> {t, 키: 값...}
var shield := 0.0
var shield_t := 0.0
var invuln_t := 0.0
var taunt_t := 0.0
var taunt_r := 0.0
var thorns := 0.0
var dash_t := 0.0
var dash_vel := Vector2.ZERO
var auras: Array = [] # [반지름, 색] 발밑에 그릴 오라
var chorus_t := 0.0 # 대합창: 궁극기 충전 2배

var _sprite: AnimatedSprite2D
var _hurt := 0.0
var _hurt_sfx_cd := 0.0
var _bot_t := 0.0
var _bot_dir := Vector2.RIGHT
var _tmp: Array = []
var _ult_seq := 0.0
var _ult_hits := 0


func _ready() -> void:
	add_to_group("players")
	cdef = ClassDefs.DEFS[class_id]
	display_name = cdef.name
	base_max_hp = cdef.hp
	max_hp = base_max_hp
	hp = max_hp
	base_speed = cdef.speed
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = build_frames(class_id)
	_sprite.scale = Vector2.ONE * 0.8
	_sprite.offset = Vector2(0, -24)
	# 직업 색 입히기 (그림이 아직 없는 직업은 다른 직업 그림에 색만 바꿔 쓴다). 피격 깜빡임은 self_modulate 라 겹치지 않는다.
	_sprite.modulate = cdef.get("tint", Color.WHITE)
	add_child(_sprite)
	game.enemies.enemy_killed.connect(_on_enemy_killed)
	_sprite.play("idle")
	xp_next = xp_for(level)


## 직업 폴더에서 있는 프레임만 모은다 (직업마다 프레임 수가 다름).
static func build_frames(cls: String) -> SpriteFrames:
	var d: Dictionary = ClassDefs.DEFS[cls]
	var base: String = d.dir + d.prefix + "_"
	var f := SpriteFrames.new()
	f.remove_animation("default")
	for anim in ["idle", "walk_down", "walk_up", "walk_left", "walk_right", "hit", "death"]:
		f.add_animation(anim)
		f.set_animation_speed(anim, 5.0 if anim == "idle" or anim == "death" else 9.0)
		f.set_animation_loop(anim, anim != "death" and anim != "hit")
		for i in 8:
			var path := "%s%s_%d.png" % [base, anim, i]
			if not ResourceLoader.exists(path):
				break
			f.add_frame(anim, load(path))
		if f.get_frame_count(anim) == 0 and f.get_frame_count("idle") > 0:
			f.add_frame(anim, f.get_frame_texture("idle", 0))
	return f


static func xp_for(lv: int) -> int:
	return int(3.0 + lv * 3.5 + pow(lv, 1.7))


# ---------------------------------------------------------------- 능력치

func _p(id: String) -> int:
	return passives.get(id, 0)


func buff(key: String) -> float:
	var s := 0.0
	for b: Dictionary in buffs.values():
		s += b.get(key, 0.0)
	return s


func apply_buff(id: String, t: float, values: Dictionary) -> void:
	var b: Dictionary = values.duplicate()
	b.t = t
	buffs[id] = b


## 직업 공격 배율(power): 지원 직업은 혼자 싸우는 힘이 약하다
func might() -> float:
	return (1.0 + 0.08 * _p("might") + buff("might") + buff("all")) * cdef.get("power", 1.0)


func cooldown_mult() -> float:
	return pow(0.94, _p("wisdom")) / (1.0 + buff("haste") + buff("all") * 0.5)


func area() -> float:
	return 1.0 + 0.1 * _p("area") + buff("area") + buff("all") * 0.5


func amount() -> int:
	return _p("multi") + int(buff("amount"))


func duration() -> float:
	return 1.0 + 0.1 * _p("duration") + buff("duration")


func speed() -> float:
	return base_speed * (1.0 + 0.07 * _p("swift") + buff("speed") + buff("all") * 0.5)


func magnet_radius() -> float:
	return 44.0 * (1.0 + 0.25 * _p("attract") + buff("magnet"))


func armor() -> float:
	var a: float = cdef.armor
	if class_id == "knight" and hp < max_hp * 0.3:
		a *= 2.0
	return minf(a + 0.04 * _p("armor") + buff("armor"), 0.8)


func crit_chance() -> float:
	return cdef.crit + buff("crit")


func party_size() -> int:
	return game.players.size()


func recalc() -> void:
	var ratio := hp / max_hp
	max_hp = base_max_hp * (1.0 + 0.1 * _p("vigor"))
	hp = max_hp * ratio


# ---------------------------------------------------------------- 성장

func add_weapon(id: String) -> void:
	var w := Upgrades.make_weapon(id)
	w.setup(self, game)
	weapons.append(w)


func apply_upgrade(opt: Dictionary) -> void:
	match opt.kind:
		"weapon":
			for w in weapons:
				if w.id == opt.id:
					w.level += 1
					return
			add_weapon(opt.id)
		"passive":
			passives[opt.id] = _p(opt.id) + 1
			recalc()
		"heal":
			heal(max_hp * 0.3)
		"gold":
			game.gold += 25


func add_xp(v: int) -> void:
	if not alive:
		return
	xp += v
	while xp >= xp_next:
		xp -= xp_next
		level += 1
		xp_next = xp_for(level)
		pending_levels += 1
		leveled_up.emit(self)


func add_ult_charge(v: float) -> void:
	if ult_t <= 0.0:
		ult_charge = minf(ult_charge + v * (2.0 if chorus_t > 0.0 else 1.0), 100.0)


func on_kill() -> void:
	add_ult_charge(1.0)


# ---------------------------------------------------------------- 피해와 회복

## 적 접촉 피해. 반사 피해 비율을 돌려준다 (가시 갑주).
## 원소 공명 (룬 마법사 패시브): 서로 다른 스킬을 3초 안에 이어 쓰면 공명 +1 (최대 5).
## 공명 1당 피해 +4%, 3초 동안 이어 쓰지 않으면 사라진다.
var _last_cast := ""
var _resonance := 0


func on_cast(weapon_id: String) -> void:
	if class_id != "mage":
		return
	if buffs.has("element") and weapon_id != _last_cast:
		_resonance = mini(_resonance + 1, 5)
	elif not buffs.has("element"):
		_resonance = 1
	_last_cast = weapon_id
	apply_buff("element", 3.0, {"might": 0.04 * _resonance})


func apply_contact(amount: float) -> float:
	_contact_flag = true
	take_damage(amount * game.contact_scale())
	_contact_flag = false
	return thorns


func take_damage(amount: float) -> void:
	if not alive or invuln_t > 0.0:
		return
	var a: float = amount * game.difficulty_dmg() * (1.0 - armor())
	if shield > 0.0:
		var absorbed := minf(shield, a)
		shield -= absorbed
		a -= absorbed
	if a <= 0.0:
		return
	hp -= a
	dmg_taken += a
	_recent["contact" if _contact_flag else "hit"] += a
	min_hp_ratio = minf(min_hp_ratio, maxf(hp, 0.0) / max_hp)
	_hurt = 0.12
	if _hurt_sfx_cd <= 0.0:
		_hurt_sfx_cd = 0.35
		game.fx.shake(1.2)
	if hp <= 0.0:
		hp = 0.0
		alive = false
		_sprite.play("death")
		print("[player] died t=%.0f class=%s last3s contact=%.0f hit=%.0f near=%d" % [game.time, class_id, _recent.contact, _recent.hit, game.enemies.active.size()])
		died.emit(self)


func heal(amount: float, show := true) -> float:
	if not alive:
		return 0.0
	var before := hp
	hp = minf(hp + amount, max_hp)
	var got := hp - before
	if show and got >= 1.0:
		game.fx.heal_text(position + Vector2(0, -30), got)
	return got


func add_shield(amount: float, t: float) -> void:
	shield = maxf(shield, amount)
	shield_t = t


func revive(ratio: float) -> void:
	alive = true
	hp = max_hp * ratio
	invuln_t = 2.0
	_sprite.play("idle")


func dash(dir: Vector2, dist: float, t: float) -> void:
	dash_t = t
	dash_vel = dir.normalized() * dist / t
	invuln_t = maxf(invuln_t, t + 0.1)


# ---------------------------------------------------------------- 갱신 (Game 이 호출)

func tick(delta: float) -> void:
	if not alive:
		return
	_hurt_sfx_cd -= delta
	invuln_t = maxf(invuln_t - delta, 0.0)
	taunt_t = maxf(taunt_t - delta, 0.0)
	chorus_t = maxf(chorus_t - delta, 0.0)
	if shield_t > 0.0:
		shield_t -= delta
		if shield_t <= 0.0:
			shield = 0.0
	for id: String in buffs.keys():
		buffs[id].t -= delta
		if buffs[id].t <= 0.0:
			buffs.erase(id)
	auras.clear()
	var dk := pow(0.5, delta / 1.5) # 반감기 1.5초
	_recent.contact *= dk
	_recent.hit *= dk
	move_dir = _bot_input(delta) if autoplay else _player_input()
	if move_dir.length_squared() > 0.01:
		facing = move_dir.normalized()
	if dash_t > 0.0:
		dash_t -= delta
		position += dash_vel * delta
	else:
		position += move_dir * speed() * delta
	if ult_t > 0.0:
		ult_t -= delta
		_ult_tick(delta)
	elif ult_charge >= 100.0 and (ult_request or (_local_input() and Input.is_action_just_pressed("ult")) or (autoplay and _bot_t < 0.1)):
		cast_ult()
	ult_request = false
	blink_cd = maxf(blink_cd - delta, 0.0)
	if blink_request or (_local_input() and Input.is_action_just_pressed("blink")):
		blink(_blink_dir())
	blink_request = false
	for w in weapons:
		w.update(delta)
	_animate(delta)


# ---------------------------------------------------------------- 궁극기

func _local_input() -> bool:
	return not autoplay and self == game.local_player


## 점멸 방향: 키보드로 움직이는 중이면 그 방향, 아니면 마우스 커서 쪽, 그것도 아니면 바라보는 쪽.
## 반환 벡터의 길이가 거리다 (커서가 가까우면 그만큼만).
func _blink_dir() -> Vector2:
	var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if v != Vector2.ZERO:
		return v.normalized() * BLINK_DIST
	var to := get_global_mouse_position() - (position + Vector2(0, -12))
	if to.length() > 8.0:
		return to.limit_length(BLINK_DIST)
	return facing * BLINK_DIST


## 점멸: 순간이동하고 아주 잠깐 무적. 성공하면 true.
func blink(offset: Vector2) -> bool:
	if not alive or blink_cd > 0.0 or offset == Vector2.ZERO:
		return false
	blink_cd = BLINK_CD
	var from := position
	position += offset
	dash_t = 0.0
	invuln_t = maxf(invuln_t, 0.3)
	var c: Color = cdef.color
	game.fx.ring(from, 22.0, c, 0.3)
	game.fx.ring(position, 26.0, c, 0.35)
	var pts: Array[Vector2] = [from + Vector2(0, -12), position + Vector2(0, -12)]
	game.fx.lightning(pts, Color(c.r * 2.4, c.g * 2.4, c.b * 2.4))
	return true


## 강령술사: 하수인 최대 수 보너스 (패시브 +2)
func minion_bonus() -> int:
	return 2 if class_id == "necro" else 0


func _on_enemy_killed(pos: Vector2, _kind: String, _xp: int, _elite: bool) -> void:
	# 망자의 군주 (강령술사 패시브): 근처에서 적이 죽으면 4% 확률로 해골 하수인이 일어난다
	if class_id != "necro" or not alive:
		return
	if pos.distance_squared_to(position) < 160.0 * 160.0 and GameRng.rng.randf() < 0.04:
		if game.minions.count_for(self) < 6 + minion_bonus() + _p("multi") * 2:
			game.minions.summon(self, pos, 6.0 * duration(), 10.0 * might() * (1.0 + level * 0.05))


func cast_ult() -> void:
	ult_charge = 0.0
	game.fx.level_up_burst(position)
	game.fx.shake(4.0)
	var line := ""
	match cdef.ult:
		"rune_surge":
			ult_total = ULT_TIME
			apply_buff("ult", ULT_TIME, {"haste": 1.0, "amount": 2})
			line = "재사용 대기 절반, 투사체 +2"
		"iron_citadel":
			ult_total = 6.0
			invuln_t = 6.0
			taunt_t = 6.0
			taunt_r = 400.0
			for p: Player in game.players:
				if p != self and p.alive and p.position.distance_to(position) < 140.0:
					p.apply_buff("citadel", 6.0, {"armor": 0.5})
			game.fx.ring(position, 140.0, cdef.color, 0.5)
			line = "6초 무적, 모든 적을 도발"
		"execution_dance":
			ult_total = 1.8
			invuln_t = 2.0
			_ult_seq = 0.0
			_ult_hits = 0
			line = "약한 적부터 20번 베어 넘깁니다"
		"grand_chorus":
			ult_total = 10.0
			for p: Player in game.players:
				if p.alive:
					p.apply_buff("chorus", 10.0, {"all": 0.4})
					p.chorus_t = 10.0
			game.fx.ring(position, 200.0, cdef.color, 0.6)
			line = "10초 동안 파티 전 능력치 +40%"
		"sanctuary":
			ult_total = 4.0
			for p: Player in game.players:
				if p.position.distance_to(position) < 120.0:
					if not p.alive:
						p.revive(0.5)
					p.invuln_t = maxf(p.invuln_t, 4.0)
					p.heal(p.max_hp * 0.5)
			game.fx.ring(position, 120.0, cdef.color, 0.8)
			line = "4초 무적, 체력 50% 회복, 쓰러진 동료 부활"
		"legion":
			ult_total = 10.0
			for k in 10:
				var at := position + Vector2.RIGHT.rotated(TAU * k / 10.0) * 40.0
				game.minions.summon(self, at, 10.0, 24.0 * might() * (1.0 + level * 0.04), true)
			game.fx.ring(position, 160.0, cdef.color, 0.6)
			line = "강력한 해골 기사 10기가 10초 동안 싸웁니다"
	ult_t = ult_total
	if self == game.local_player:
		game.hud.ult_banner(cdef.ult_name, line, cdef.color)
	print("[player] ult cast %s t=%.0f" % [cdef.ult, game.time])


func _ult_tick(delta: float) -> void:
	if cdef.ult != "execution_dance":
		return
	_ult_seq -= delta
	if _ult_seq > 0.0 or _ult_hits >= 20:
		return
	_ult_seq = 0.08
	var target: EnemyManager.Enemy = game.enemies.weakest_in_range(position, 220.0)
	if target == null:
		return
	_ult_hits += 1
	var from := position
	position = target.pos + Vector2(randf_range(-6, 6), randf_range(-6, 6))
	var pts: Array[Vector2] = [from + Vector2(0, -12), position + Vector2(0, -12)]
	game.fx.lightning(pts, Color(3.0, 0.8, 2.2))
	game.enemies.damage(target, 60.0 * might(), from, 0.0, true, false, self)


# ---------------------------------------------------------------- 표시

func _animate(delta: float) -> void:
	var anim := "idle"
	if move_dir.length_squared() > 0.01:
		if absf(move_dir.x) > absf(move_dir.y):
			anim = "walk_right" if move_dir.x > 0.0 else "walk_left"
		else:
			anim = "walk_down" if move_dir.y > 0.0 else "walk_up"
	if _sprite.animation != anim:
		_sprite.play(anim)
	if _hurt > 0.0:
		_hurt -= delta
		_sprite.self_modulate = Color(2.5, 0.6, 0.6)
	elif invuln_t > 0.0 and dash_t <= 0.0:
		var p := 1.3 + 0.4 * sin(Time.get_ticks_msec() * 0.03)
		_sprite.self_modulate = Color(p, p, p * 1.2)
	elif ult_t > 0.0:
		var p := 1.2 + 0.4 * sin(Time.get_ticks_msec() * 0.02)
		var c: Color = cdef.color
		_sprite.self_modulate = Color(c.r * p, c.g * p, c.b * p)
	else:
		_sprite.self_modulate = Color.WHITE
	queue_redraw()


func _draw() -> void:
	if not alive:
		return
	# 오라: 가장자리 선 + 아주 옅은 안쪽 (여러 개가 겹쳐도 바닥이 회색으로 덮이지 않게 안쪽은 가장 작은 것만)
	var inner := -1
	for i in auras.size():
		if inner < 0 or auras[i][0] < auras[inner][0]:
			inner = i
	for i in auras.size():
		var c: Color = auras[i][1]
		var r: float = auras[i][0]
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 64, Color(c.r * 1.6, c.g * 1.6, c.b * 1.6, 0.5), 1.0)
		draw_arc(Vector2.ZERO, r - 3.0, 0.0, TAU, 64, Color(c.r, c.g, c.b, 0.12), 4.0)
		if i == inner:
			draw_circle(Vector2.ZERO, r, Color(c.r, c.g, c.b, 0.03))
	if taunt_t > 0.0:
		draw_arc(Vector2(0, -34), 4.0, 0.0, TAU, 12, Color(2.5, 0.5, 0.5), 1.5)
	var w := 20.0
	draw_rect(Rect2(-w * 0.5, 3, w, 2.5), Color(0.1, 0.05, 0.1, 0.9))
	draw_rect(Rect2(-w * 0.5, 3, w * hp / max_hp, 2.5), Color(1.8, 0.3, 0.35))
	if shield > 0.0:
		draw_rect(Rect2(-w * 0.5, 6, w * minf(shield / max_hp, 1.0), 1.5), Color(1.6, 1.8, 2.4))


## 키보드·패드가 우선, 입력이 없으면 마우스 왼쪽 버튼을 누르고 있는 동안 커서 쪽으로 걷는다.
func _player_input() -> Vector2:
	var v := Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if v != Vector2.ZERO or not game.mouse_move or not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		return v
	var to := get_global_mouse_position() - (position + Vector2(0, -12))
	var d := to.length()
	if d < 4.0:
		return Vector2.ZERO
	return to / d * clampf(d / 24.0, 0.3, 1.0)


## 자동 플레이(테스트용): 주변 적을 피하고, 보석 쪽으로 움직이며 크게 원을 그린다.
func _bot_input(delta: float) -> Vector2:
	_bot_t -= delta
	if _bot_t <= 0.0:
		_bot_t = 1.5
		_bot_dir = _bot_dir.rotated(1.1)
	game.enemies.in_radius(position, 55.0, _tmp)
	if not _tmp.is_empty():
		var away := Vector2.ZERO
		for e: EnemyManager.Enemy in _tmp:
			var d := position - e.pos
			away += d / maxf(d.length_squared(), 1.0)
		# 둘러싸이면 점멸로 빠져나간다
		if _tmp.size() >= 5 and blink_cd <= 0.0:
			blink(away.normalized() * BLINK_DIST)
		return (away.normalized() + away.normalized().orthogonal() * 0.6 + _bot_dir * 0.2).limit_length(1.0)
	var gem: Variant = game.pickups.nearest_gem(position, 300.0)
	if gem != null:
		return (gem - position).normalized()
	return _bot_dir
