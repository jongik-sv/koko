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


## 2026-12-12 (사용자: "성광 원반, 서리 고리 같이 빙글빙글 도는 것도 좀 줄이고 데미지를 쎄게 하자"):
## 개수는 절반(올림), 한 번 피해는 원래 개수 / 줄인 개수 배, 닿는 범위·그림은 조금 크게
const DIV := 2.0


func raw_count() -> float:
	return float(3 + level / 3 + int(amount()))


func count() -> int:
	return pack_n(raw_count(), DIV)


## 줄어든 개수만큼 적을 덜 자주 스치므로(같은 적 재타격 대기 때문) 25% 더 (측정: 보루 기사 처치 221 -> 181 이라서)
func shot_mult() -> float:
	return pack_mult(raw_count(), 1.0, DIV) * 1.25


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
		s.scale = Vector2.ONE * 1.3 * pack_scale(shot_mult())
		s.show()
		game.enemies.in_radius(p, 10.0, _tmp)
		for e: EnemyManager.Enemy in _tmp:
			if _cool.get(e.id, 0.0) > _clock:
				continue
			_cool[e.id] = _clock + 0.45
			hit(e, (5.0 + level * 2.0) * shot_mult(), center, 30.0)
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
		[Loc.t("피해"), dmg(5.0 + level * 2.0) * shot_mult(), ""],
		[Loc.t("반경"), radius(), "px"],
		[Loc.t("조각"), count(), Loc.t("개")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("얼음 조각 3개가 몸 주위를 돌며 닿는 적을 냉각시킵니다. 냉각이 쌓이면 빙결.")
	return Loc.t("피해 증가, 회전 속도 증가") + (Loc.t(", 얼음 조각 +½") if (level + 1) % 3 == 0 else "")
