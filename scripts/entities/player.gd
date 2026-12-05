class_name Player
extends Node2D
## 플레이어 캐릭터. 그룹 "players" 에 들어간다 (전역 싱글톤 아님).
## 입력은 자기 peer 의 로컬 플레이어만 읽는다. 판정(피해, 스킬 발사)은 authority 에서 돈다.

signal died(player: Player)
signal leveled_up(player: Player)

const FRAME_DIR := "res://assets/sprites/player/"
const ULT_TIME := 8.0

var peer_id := 1
var class_id := "mage"
var display_name := "마법사"
var radius := 7.0
var base_max_hp := 100.0
var max_hp := 100.0
var hp := 100.0
var base_speed := 80.0
var facing := Vector2.RIGHT
var move_dir := Vector2.ZERO
var weapons: Array[Weapon] = []
var passives := {}
var level := 1
var xp := 0
var xp_next := 5
var pending_levels := 0
var ult_charge := 0.0
var ult_t := 0.0
var alive := true
var autoplay := false
var game: Node

var _sprite: AnimatedSprite2D
var _hurt := 0.0
var _hurt_sfx_cd := 0.0
var _bot_t := 0.0
var _bot_dir := Vector2.RIGHT
var _tmp: Array = []


func _ready() -> void:
	add_to_group("players")
	_sprite = AnimatedSprite2D.new()
	_sprite.sprite_frames = _build_frames()
	_sprite.scale = Vector2.ONE * 0.8
	_sprite.offset = Vector2(0, -24)
	add_child(_sprite)
	_sprite.play("idle")
	xp_next = xp_for(level)


func _build_frames() -> SpriteFrames:
	var f := SpriteFrames.new()
	f.remove_animation("default")
	for anim in ["idle", "walk_down", "walk_up", "walk_left", "walk_right"]:
		f.add_animation(anim)
		f.set_animation_speed(anim, 5.0 if anim == "idle" else 9.0)
		for i in 4:
			f.add_frame(anim, load("%s%s_%s_%d.png" % [FRAME_DIR, class_id, anim, i]))
	f.add_animation("death")
	f.set_animation_loop("death", false)
	f.set_animation_speed("death", 5.0)
	for i in 3:
		f.add_frame("death", load("%s%s_death_%d.png" % [FRAME_DIR, class_id, i]))
	return f


static func xp_for(lv: int) -> int:
	return int(3.0 + lv * 3.5 + pow(lv, 1.7))


# ---------------------------------------------------------------- 능력치

func _p(id: String) -> int:
	return passives.get(id, 0)


func might() -> float:
	return 1.0 + 0.08 * _p("might")


func cooldown_mult() -> float:
	var m := pow(0.94, _p("wisdom"))
	return m * (0.5 if ult_t > 0.0 else 1.0)


func area() -> float:
	return 1.0 + 0.1 * _p("area")


func amount() -> int:
	return _p("multi") + (2 if ult_t > 0.0 else 0)


func duration() -> float:
	return 1.0 + 0.1 * _p("duration")


func speed() -> float:
	return base_speed * (1.0 + 0.07 * _p("swift"))


func magnet_radius() -> float:
	return 44.0 * (1.0 + 0.25 * _p("attract"))


func armor() -> float:
	return minf(0.04 * _p("armor"), 0.5)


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


func on_kill() -> void:
	if ult_t <= 0.0:
		ult_charge = minf(ult_charge + 1.0, 100.0)


# ---------------------------------------------------------------- 피해

func apply_contact(amount: float) -> void:
	take_damage(amount)


func take_damage(amount: float) -> void:
	if not alive:
		return
	hp -= amount * (1.0 - armor())
	_hurt = 0.12
	if _hurt_sfx_cd <= 0.0:
		_hurt_sfx_cd = 0.35
		game.fx.shake(1.2)
	if hp <= 0.0:
		hp = 0.0
		alive = false
		_sprite.play("death")
		died.emit(self)


func heal(amount: float) -> void:
	hp = minf(hp + amount, max_hp)
	game.fx.heal_text(position + Vector2(0, -30), amount)


# ---------------------------------------------------------------- 갱신 (Game 이 호출)

func tick(delta: float) -> void:
	if not alive:
		return
	_hurt_sfx_cd -= delta
	move_dir = _bot_input(delta) if autoplay else Input.get_vector("move_left", "move_right", "move_up", "move_down")
	if move_dir.length_squared() > 0.01:
		facing = move_dir.normalized()
	position += move_dir * speed() * delta
	if ult_t > 0.0:
		ult_t -= delta
	elif ult_charge >= 100.0 and (Input.is_action_just_pressed("ult") or (autoplay and _bot_t < 0.1)):
		_cast_ult()
	for w in weapons:
		w.update(delta)
	_animate(delta)


func _cast_ult() -> void:
	ult_charge = 0.0
	ult_t = ULT_TIME
	game.fx.level_up_burst(position)
	game.fx.shake(4.0)
	game.hud.toast("룬 폭주! 재사용 대기 절반, 투사체 +2")
	print("[player] ult cast t=%.0f" % game.time)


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
	elif ult_t > 0.0:
		var p := 1.2 + 0.4 * sin(Time.get_ticks_msec() * 0.02)
		_sprite.self_modulate = Color(p * 0.8, p * 1.2, p * 1.5)
	else:
		_sprite.self_modulate = Color.WHITE
	queue_redraw()


func _draw() -> void:
	if not alive:
		return
	# 발밑 체력 바
	var w := 20.0
	draw_rect(Rect2(-w * 0.5, 3, w, 2.5), Color(0.1, 0.05, 0.1, 0.9))
	draw_rect(Rect2(-w * 0.5, 3, w * hp / max_hp, 2.5), Color(1.8, 0.3, 0.35))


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
		return (away.normalized() + away.normalized().orthogonal() * 0.6 + _bot_dir * 0.2).limit_length(1.0)
	var gem: Variant = game.pickups.nearest_gem(position, 300.0)
	if gem != null:
		return (gem - position).normalized()
	return _bot_dir
