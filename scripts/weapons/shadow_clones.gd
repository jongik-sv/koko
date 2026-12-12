extends Weapon
## 그림자 분신: 잠시 내 곁에 분신이 생겨 귀환 칼날을 함께 던진다.

const BLADE := preload("res://assets/sprites/items/boomerang.png")

var _clones: Array[Sprite2D] = []
var _life := 0.0
var _throw := 0.0
var _spin := 0.0


func base_cooldown() -> float:
	return 9.0 - level * 0.3


func count() -> int:
	return 2 + (1 if level >= 5 else 0)


func fire() -> void:
	_life = (3.0 + level * 0.3) * player.duration()
	_throw = 0.2
	while _clones.size() < count():
		var s := Sprite2D.new()
		s.texture = load("res://assets/sprites/hunter/hunter_idle_0.png")
		s.offset = Vector2(0, -24)
		s.scale = Vector2.ONE * 0.8
		s.self_modulate = Color(1.6, 0.4, 1.3, 0.55)
		player.fx_parent(game.projectiles).add_child(s)
		_clones.append(s)
	game.fx.ring(player.position, 30.0, player.cdef.color, 0.3)


func update(delta: float) -> void:
	super.update(delta)
	var on := _life > 0.0
	for s in _clones:
		s.visible = on
	if not on:
		return
	_life -= delta
	_spin += delta * 1.5
	var n := _clones.size()
	for k in n:
		_clones[k].position = player.position + Vector2.RIGHT.rotated(_spin + TAU * k / n) * 26.0
	_throw -= delta
	if _throw <= 0.0:
		_throw = 0.7
		for s in _clones:
			var from: Vector2 = s.position + Vector2(0, -10)
			var t: EnemyManager.Enemy = game.enemies.nearest(from, 200.0)
			if t == null:
				continue
			game.projectiles.fire(BLADE, from, (t.pos - from).normalized() * 210.0, popts({
				"dmg": dmg(7.0 + level * 3.0), "radius": 7.0, "pierce": 99, "life": 1.2,
				"returning": true, "spin": 16.0, "scale": 0.36, "color": Color(1.4, 0.5, 1.4), "knock": 30.0,
			}))


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(7.0 + level * 3.0), ""],
		[Loc.t("분신"), count(), Loc.t("명")],
		[Loc.t("지속"), (3.0 + level * 0.3) * player.duration(), Loc.t("초")],
		[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("3초 동안 분신 2개가 곁에서 칼날을 던집니다.")
	return Loc.t("분신 지속시간 +0.3초, 피해 +3") + (Loc.t(", 분신 +1") if level + 1 == 5 else "")
