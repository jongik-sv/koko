extends Weapon
## 성광 원반 (공용 무기): 금빛 원반이 몸 주위를 공전하며 닿는 적을 벤다.

const FRAMES := [
	preload("res://assets/sprites/fx/holy_blade_0.png"),
	preload("res://assets/sprites/fx/holy_blade_1.png"),
	preload("res://assets/sprites/fx/holy_blade_2.png"),
]

var _discs: Array[Sprite2D] = []
var _angle := 0.0
var _anim := 0.0
var _cool := {} # 적 id -> 다음 타격 가능 시각
var _clock := 0.0
var _tmp: Array = []


func count() -> int:
	return 2 + level / 3 + amount() + aw(0, 2)


func update(delta: float) -> void:
	_clock += delta
	var n := count()
	while _discs.size() < n:
		var s := Sprite2D.new()
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		s.material = m
		s.scale = Vector2.ONE * 0.45
		s.self_modulate = Color(2.0, 1.7, 0.9)
		player.fx_parent(game.projectiles).add_child(s)
		_discs.append(s)
	_angle += delta * (2.6 + level * 0.15)
	_anim += delta * 12.0
	var r: float = (38.0 + level * 2.0) * area() * aw(1.0, 1.3)
	var center: Vector2 = player.position + Vector2(0, -10)
	for k in n:
		var s := _discs[k]
		var p := center + Vector2.RIGHT.rotated(_angle + TAU * k / n) * r
		s.position = p
		s.texture = FRAMES[int(_anim + k) % FRAMES.size()]
		game.enemies.in_radius(p, 9.0, _tmp)
		for e: EnemyManager.Enemy in _tmp:
			if _cool.get(e.id, 0.0) > _clock:
				continue
			_cool[e.id] = _clock + 0.5
			hit(e, 7.0 + level * 2.5, center, 70.0)
	if _cool.size() > 2000:
		_cool.clear()


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(7.0 + level * 2.5), ""],
		[Loc.t("반경"), (38.0 + level * 2.0) * area() * aw(1.0, 1.3), "px"],
		[Loc.t("원반"), count(), Loc.t("개")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("금빛 원반 2개가 몸 주위를 돌며 닿는 적을 벱니다.")
	return Loc.t("피해 +2.5, 회전 속도 증가") + (Loc.t(", 원반 +1") if (level + 1) % 3 == 0 else "")
