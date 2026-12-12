extends Weapon
## 회전 낫 (그림자 사냥꾼 시작 스킬): 몸 주위를 크게 도는 낫. 레벨마다 치명타 +1%.

const TEX := preload("res://assets/sprites/items/scythe.png")

var _blades: Array[Sprite2D] = []
var _angle := 0.0
var _cool := {}
var _clock := 0.0
var _tmp: Array = []


## 2026-12-12 (사용자: "성광 원반, 서리 고리 같이 빙글빙글 도는 것도 좀 줄이고 데미지를 쎄게 하자"):
## 개수는 절반(올림), 한 번 피해는 원래 개수 / 줄인 개수 배, 닿는 범위·그림은 조금 크게
const DIV := 2.0


func raw_count() -> float:
	return float(1 + level / 4 + amount() + aw(0, 2))


func count() -> int:
	return pack_n(raw_count(), DIV)


## 줄어든 개수만큼 적을 덜 자주 스치므로(같은 적 재타격 대기 때문) 25% 더 (측정: 보루 기사 처치 221 -> 181 이라서)
func shot_mult() -> float:
	return pack_mult(raw_count(), 1.0, DIV) * 1.25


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
		s.scale = Vector2.ONE * 0.55 * pack_scale(shot_mult())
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
		_blades[k].show()
		_blades[k].rotation = a + PI * 0.5
		game.enemies.in_radius(p, 12.0, _tmp)
		for e: EnemyManager.Enemy in _tmp:
			if _cool.get(e.id, 0.0) > _clock:
				continue
			_cool[e.id] = _clock + 0.4
			hit(e, (9.0 + level * 3.5) * shot_mult(), center, 60.0)
	for k in range(n, _blades.size()):
		_blades[k].hide()
	if _cool.size() > 2000:
		_cool.clear()


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(9.0 + level * 3.5) * shot_mult(), ""],
		[Loc.t("치명타"), 0.01 * level, "%"],
		[Loc.t("반경"), (30.0 + level * 2.0) * area(), "px"],
		[Loc.t("낫"), count(), Loc.t("개")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("몸 주위를 크게 도는 낫. 레벨마다 치명타 +1%.")
	return Loc.t("피해 증가, 회전 속도·치명타 증가") + (Loc.t(", 낫 +½") if (level + 1) % 4 == 0 else "")
