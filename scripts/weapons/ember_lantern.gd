extends Weapon
## 불씨 등잔 (공용, 화염): 어깨 위에 떠 있는 등잔이 지나간 자리에 불길을 남긴다. 불길에 닿은 적은 화상.

const FX2 := "res://assets/sprites/fx2/"

var _lamp: Sprite2D
var _lamp_tex: Array[Texture2D] = []
var _patch_tex: Array[Texture2D] = []
var _patches: Array = [] # [sprite, pos, 남은 시간, 반지름, 틱]
var _pool: Array[Sprite2D] = []
var _tmp: Array = []
var _anim := 0.0


func setup(p: Node2D, g: Node) -> void:
	super.setup(p, g)
	for i in 4:
		_lamp_tex.append(load(FX2 + "wp_lantern_%d.png" % i))
		_patch_tex.append(load(FX2 + "wp_fire_patch_%d.png" % i))


## 2026-12-11 사용자: "화염장판이랑 독구름은 효율이 많이 낮네". 측정(보통 10, 봇 8판): 불씨 등잔 28k/분 (화상 5k 더해도 33k), 철퇴 59k, 비전 화살 80k → 피해 ×1.6 (3 + 1.4×레벨 → 5 + 2.2×레벨)
func base_cooldown() -> float:
	return 0.9 - level * 0.04


func fire() -> void:
	var s: Sprite2D = _pool.pop_back() if not _pool.is_empty() else null
	if s == null:
		s = Sprite2D.new()
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		s.material = m
		player.fx_parent(game.pickups).add_child(s)
	var r: float = (16.0 + level * 1.6) * area()
	s.scale = Vector2.ONE * r / 22.0
	# 2026-12-08 (사용자: "바닥에 불자국이 너무 밝아. 다른 것이 안보인다"): 가산 블렌딩이라 겹치면 하얗게 타서 많이 어둡게
	s.self_modulate = Color(0.7, 0.45, 0.3, 0.3)
	s.z_index = -1 # 적·탄 아래 바닥에
	s.position = player.position
	s.show()
	_patches.append([s, player.position, (2.2 + level * 0.15) * player.duration(), r, 0.0])


func update(delta: float) -> void:
	super.update(delta)
	_anim += delta * 8.0
	if _lamp == null:
		_lamp = Sprite2D.new()
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		_lamp.material = m
		player.fx_parent(game.projectiles).add_child(_lamp)
	_lamp.texture = _lamp_tex[int(_anim) % _lamp_tex.size()]
	_lamp.position = player.position + Vector2(-12, -26 + sin(_anim * 0.4) * 2.0)
	_lamp.self_modulate = Color(1.4, 1.2, 1.0)
	var i := 0
	while i < _patches.size():
		var c: Array = _patches[i]
		c[2] -= delta
		c[4] -= delta
		var s: Sprite2D = c[0]
		s.texture = _patch_tex[(int(_anim) + i) % _patch_tex.size()]
		s.modulate.a = clampf(c[2] / 0.4, 0.0, 1.0)
		if c[2] <= 0.0:
			s.hide()
			_pool.append(s)
			_patches.remove_at(i)
			continue
		i += 1
		if c[4] <= 0.0:
			c[4] = 0.5
			game.enemies.in_radius(c[1], c[3], _tmp)
			for e: EnemyManager.Enemy in _tmp.duplicate():
				game.enemies.damage(e, dmg(5.0 + level * 2.2), Vector2.INF, 0.0, false, true, player, Elem.FIRE)


func cleanup() -> void:
	for c: Array in _patches:
		if is_instance_valid(c[0]):
			c[0].queue_free()
	_patches.clear()
	for s in _pool:
		if is_instance_valid(s):
			s.queue_free()
	_pool.clear()
	if is_instance_valid(_lamp):
		_lamp.queue_free()


func stats() -> Array:
	return [
		[Loc.t("화상"), dmg(5.0 + level * 2.2) / 0.5, Loc.t("/초")],
		[Loc.t("반경"), (16.0 + level * 1.6) * area(), "px"],
		[Loc.t("지속"), (2.2 + level * 0.15) * player.duration(), Loc.t("초")],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("떠 있는 등잔이 지나간 자리에 불길을 남깁니다. 닿은 적은 화상.")
	return Loc.t("불길 피해 증가, 더 크고 오래 남습니다")
