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
	var speed := 0.0
	var sprite: Sprite2D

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
	p.pos = pos
	p.pulled = false
	p.speed = 0.0
	p.sprite.texture = _gem_tex(value) if kind == "xp" else _tex[kind]
	p.sprite.scale = Vector2.ONE * (0.42 if kind == "xp" else 0.55)
	p.sprite.self_modulate = Color(1.7, 1.7, 1.7) if kind == "xp" else Color(1.3, 1.3, 1.3)
	p.sprite.position = pos
	p.sprite.show()
	active.append(p)


func pull_all_xp() -> void:
	for p: Pickup in active:
		if p.alive and p.kind == "xp":
			p.pulled = true


func update(delta: float) -> void:
	_clock += delta
	var i := 0
	while i < active.size():
		var p: Pickup = active[i]
		if not p.alive:
			active[i] = active[active.size() - 1]
			active.pop_back()
			p.sprite.hide()
			_pool.append(p)
			continue
		i += 1
		var pl: Node2D = game.nearest_player(p.pos)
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


func _collect(p: Pickup, pl: Node2D) -> void:
	p.alive = false
	match p.kind:
		"xp":
			game.give_party_xp(p.value)
			game.fx.sfx(p.pos, "gem")
		"potion":
			pl.heal(pl.max_hp * 0.3)
		"magnet":
			pull_all_xp()
			game.hud.toast("자석! 모든 보석을 끌어옵니다")
		"chest":
			game.open_chest(pl)
		"coin":
			game.gold += p.value
			game.fx.play("cel_coin", p.pos, 1.0, Color(1.4, 1.3, 1.0), 14.0, true, 0.0, 6.0)


func nearest_gem(pos: Vector2, max_r: float) -> Variant:
	var best: Variant = null
	var bd := max_r * max_r
	for p: Pickup in active:
		if p.alive:
			var d := p.pos.distance_squared_to(pos)
			if d < bd:
				bd = d
				best = p.pos
	return best
