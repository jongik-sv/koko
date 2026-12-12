extends Weapon
## 서리 고리 (공용, 냉기): 얼음 조각들이 몸 주위를 돌며 닿는 적을 냉각시킨다. 3번 냉각된 적은 빙결.

const FX2 := "res://assets/sprites/fx2/"

var _shards: Array[Sprite2D] = []
var _shard_tex: Array[Texture2D] = []
var _angle := 0.0
var _anim := 0.0
var _cool := {} # 적 id -> 다음 타격 가능 시각
var _clock := 0.0
var _tmp: Array = []


func setup(p: Node2D, g: Node) -> void:
	super.setup(p, g)
	for i in 4:
		_shard_tex.append(load(FX2 + "wp_ice_shard_%d.png" % i))


func count() -> int:
	return 3 + level / 3 + int(amount())


func radius() -> float:
	return (52.0 + level * 2.5) * area()


func update(delta: float) -> void:
	_clock += delta
	_anim += delta * 6.0
	var n := count()
	while _shards.size() < n:
		var s := Sprite2D.new()
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		s.material = m
		s.self_modulate = Color(1.4, 1.6, 2.0)
		player.fx_parent(game.projectiles).add_child(s)
		_shards.append(s)
	var r := radius()
	var center: Vector2 = player.position + Vector2(0, -8)
	_angle -= delta * (2.0 + level * 0.12)
	for k in n:
		var s := _shards[k]
		var a := _angle + TAU * k / n
		var p := center + Vector2.RIGHT.rotated(a) * r
		s.position = p
		s.rotation = a + PI * 0.5
		s.texture = _shard_tex[int(_anim + k) % _shard_tex.size()]
		s.scale = Vector2.ONE * 1.3
		game.enemies.in_radius(p, 8.0, _tmp)
		for e: EnemyManager.Enemy in _tmp:
			if _cool.get(e.id, 0.0) > _clock:
				continue
			_cool[e.id] = _clock + 0.45
			hit(e, 5.0 + level * 2.0, center, 30.0)
	for k in range(n, _shards.size()):
		_shards[k].hide()
	if _cool.size() > 2000:
		_cool.clear()


func cleanup() -> void:
	for s in _shards:
		if is_instance_valid(s):
			s.queue_free()
	_shards.clear()


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(5.0 + level * 2.0), ""],
		[Loc.t("반경"), radius(), "px"],
		[Loc.t("조각"), count(), Loc.t("개")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("얼음 조각 3개가 몸 주위를 돌며 닿는 적을 냉각시킵니다. 냉각이 쌓이면 빙결.")
	return Loc.t("피해 +2, 회전 속도 증가") + (Loc.t(", 얼음 조각 +1") if (level + 1) % 3 == 0 else "")
