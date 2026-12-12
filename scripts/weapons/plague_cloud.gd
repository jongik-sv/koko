extends Weapon
## 역병 안개 (공용): 지나간 자리에 독구름을 남긴다.

const FRAMES := [
	preload("res://assets/sprites/fx/poison_cloud_0.png"),
	preload("res://assets/sprites/fx/poison_cloud_1.png"),
]

var _clouds: Array = [] # [sprite, pos, 남은 시간, 반지름, 틱]
var _pool: Array[Sprite2D] = []
var _tmp: Array = []


## 2026-12-11 사용자: "화염장판이랑 독구름은 효율이 많이 낮네". 측정: 역병 안개 38k/분 (+중독 14k), 철퇴 59k → 피해 ×1.4 (2.5 + 1.25×레벨 → 3.5 + 1.75×레벨)
func base_cooldown() -> float:
	return 1.3 - level * 0.05


func fire() -> void:
	var s: Sprite2D = _pool.pop_back() if not _pool.is_empty() else null
	if s == null:
		s = Sprite2D.new()
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		s.material = m
		player.fx_parent(game.pickups).add_child(s)
	var r: float = (22.0 + level * 2.0) * area() * aw(1.0, 1.3) # 각성 크기 1.6 → 1.3 (2026-12-07)
	s.texture = FRAMES[GameRng.rng.randi() % FRAMES.size()]
	s.scale = Vector2.ONE * r / 22.0
	# 2026-12-08 불씨 등잔 불자국과 함께 어둡게 (사용자: 바닥 효과가 너무 밝아 다른 것이 안 보인다). 가산 블렌딩이라 겹치면 하얗게 탄다
	s.self_modulate = aw(Color(0.45, 0.7, 0.35, 0.32), Color(0.6, 0.25, 0.8, 0.36))
	s.z_index = -1 # 적·탄 아래 바닥에
	s.position = player.position
	s.show()
	_clouds.append([s, player.position, (3.0 + level * 0.2) * player.duration(), r, 0.0])


func update(delta: float) -> void:
	super.update(delta)
	var i := 0
	while i < _clouds.size():
		var c: Array = _clouds[i]
		c[2] -= delta
		c[4] -= delta
		var s: Sprite2D = c[0]
		s.modulate.a = clampf(c[2] / 0.5, 0.0, 1.0)
		if c[2] <= 0.0:
			s.hide()
			_pool.append(s)
			_clouds.remove_at(i)
			continue
		i += 1
		if c[4] <= 0.0:
			c[4] = 0.5
			game.enemies.in_radius(c[1], c[3], _tmp)
			for e: EnemyManager.Enemy in _tmp.duplicate():
				game.enemies.damage(e, dmg(3.5 + level * 1.75), Vector2.INF, 0.0, false, true, player, Elem.POISON)


func stats() -> Array:
	return [
		[Loc.t("중독"), dmg(3.5 + level * 1.75) / 0.5, Loc.t("/초")],
		[Loc.t("반경"), (22.0 + level * 2.0) * area() * aw(1.0, 1.3), "px"],
		[Loc.t("지속"), (3.0 + level * 0.2) * player.duration(), Loc.t("초")],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("지나간 자리에 적을 중독시키는 독구름을 남깁니다.")
	return Loc.t("독 피해 증가, 구름이 더 크고 오래 남습니다")
