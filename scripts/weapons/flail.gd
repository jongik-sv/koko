extends Weapon
## 철퇴 사슬 (공용): 무거운 철퇴가 몸 주위를 크게 돌며 적을 튕겨 낸다.

const TEX := preload("res://assets/sprites/items/flail.png")

var _balls: Array[Sprite2D] = []
var _angle := 0.0
var _cool := {}
var _clock := 0.0
var _tmp: Array = []


func count() -> int:
	return 1 + level / 4 + amount() + aw(0, 2)


func update(delta: float) -> void:
	_clock += delta
	var n := count()
	while _balls.size() < n:
		var s := Sprite2D.new()
		s.texture = TEX
		s.scale = Vector2.ONE * 0.5
		s.self_modulate = aw(Color(1.5, 1.2, 1.1), Color(2.4, 1.2, 0.6))
		player.fx_parent(game.projectiles).add_child(s)
		_balls.append(s)
	_angle += delta * (1.8 + level * 0.1)
	var r: float = (52.0 + level * 2.0) * area()
	var center: Vector2 = player.position + Vector2(0, -8)
	for k in n:
		var p: Vector2 = center + Vector2.RIGHT.rotated(_angle + TAU * k / n) * r
		_balls[k].position = p
		_balls[k].rotation += delta * 6.0
		game.enemies.in_radius(p, 12.0, _tmp)
		for e: EnemyManager.Enemy in _tmp:
			if _cool.get(e.id, 0.0) > _clock:
				continue
			_cool[e.id] = _clock + 0.6
			hit(e, 16.0 + level * 5.0, center, 160.0)
	if _cool.size() > 2000:
		_cool.clear()


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(16.0 + level * 5.0), ""],
		[Loc.t("반경"), (52.0 + level * 2.0) * area(), "px"],
		[Loc.t("철퇴"), count(), Loc.t("개")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("무거운 철퇴가 몸 주위를 돌며 적을 튕겨 냅니다.")
	return Loc.t("피해 +5, 범위 +2") + (Loc.t(", 철퇴 +1") if (level + 1) % 4 == 0 else "")
