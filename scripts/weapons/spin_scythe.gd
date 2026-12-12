extends Weapon
## 회전 낫 (그림자 사냥꾼 시작 스킬): 몸 주위를 크게 도는 낫. 레벨마다 치명타 +1%.

const TEX := preload("res://assets/sprites/items/scythe.png")

var _blades: Array[Sprite2D] = []
var _angle := 0.0
var _cool := {}
var _clock := 0.0
var _tmp: Array = []


func count() -> int:
	return 1 + level / 4 + amount() + aw(0, 2)


func update(delta: float) -> void:
	_clock += delta
	player.apply_buff("scythe", 0.5, {"crit": 0.01 * level})
	var n := count()
	while _blades.size() < n:
		var s := Sprite2D.new()
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		s.material = m
		s.texture = TEX
		s.scale = Vector2.ONE * 0.55
		s.self_modulate = Color(2.0, 0.8, 1.6)
		player.fx_parent(game.projectiles).add_child(s)
		_blades.append(s)
	_angle += delta * (4.2 + level * 0.2)
	var r: float = (30.0 + level * 2.0) * area()
	var center: Vector2 = player.position + Vector2(0, -10)
	for k in n:
		var a: float = _angle + TAU * k / n
		var p: Vector2 = center + Vector2.RIGHT.rotated(a) * r
		_blades[k].position = p
		_blades[k].rotation = a + PI * 0.5
		game.enemies.in_radius(p, 10.0, _tmp)
		for e: EnemyManager.Enemy in _tmp:
			if _cool.get(e.id, 0.0) > _clock:
				continue
			_cool[e.id] = _clock + 0.4
			hit(e, 9.0 + level * 3.5, center, 60.0)
	if _cool.size() > 2000:
		_cool.clear()


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(9.0 + level * 3.5), ""],
		[Loc.t("치명타"), 0.01 * level, "%"],
		[Loc.t("반경"), (30.0 + level * 2.0) * area(), "px"],
		[Loc.t("낫"), count(), Loc.t("개")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("몸 주위를 크게 도는 낫. 레벨마다 치명타 +1%.")
	return Loc.t("피해 +3.5, 회전 속도·치명타 증가") + (Loc.t(", 낫 +1") if (level + 1) % 4 == 0 else "")
