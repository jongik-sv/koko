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


## 2026-12-12 (사용자: "성광 원반, 서리 고리 같이 빙글빙글 도는 것도 좀 줄이고 데미지를 쎄게 하자"):
## 개수는 절반(올림), 한 번 피해는 원래 개수 / 줄인 개수 배, 닿는 범위·그림은 조금 크게
const DIV := 2.0


func raw_count() -> float:
	return float(2 + level / 3 + amount() + aw(0, 2))


func count() -> int:
	return pack_n(raw_count(), DIV)


## 줄어든 개수만큼 적을 덜 자주 스치므로(같은 적 재타격 대기 때문) 25% 더 (측정: 보루 기사 처치 221 -> 181 이라서)
func shot_mult() -> float:
	return pack_mult(raw_count(), 1.0, DIV) * 1.25


func update(delta: float) -> void:
	_clock += delta
	var n := count()
	while _discs.size() < n:
		var s := Sprite2D.new()
		var m := CanvasItemMaterial.new()
		m.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		s.material = m
		s.scale = Vector2.ONE * 0.45 * pack_scale(shot_mult())
		s.self_modulate = Color(2.0, 1.7, 0.9)
		player.fx_parent(game.projectiles).add_child(s)
		_discs.append(s)
	_angle += delta * (2.6 + level * 0.15)
	_anim += delta * 12.0
	var r: float = (38.0 + level * 2.0) * area() * aw(1.0, 1.3)
	var center: Vector2 = player.position + Vector2(0, -10)
	for k in n:
		var s := _discs[k]
		s.show()
		var p := center + Vector2.RIGHT.rotated(_angle + TAU * k / n) * r
		s.position = p
		s.texture = FRAMES[int(_anim + k) % FRAMES.size()]
		game.enemies.in_radius(p, 11.0, _tmp)
		for e: EnemyManager.Enemy in _tmp:
			if _cool.get(e.id, 0.0) > _clock:
				continue
			_cool[e.id] = _clock + 0.5
			hit(e, (7.0 + level * 2.5) * shot_mult(), center, 70.0)
	for k in range(n, _discs.size()):
		_discs[k].hide()
	if _cool.size() > 2000:
		_cool.clear()


func stats() -> Array:
	return [
		[Loc.t("피해"), dmg(7.0 + level * 2.5) * shot_mult(), ""],
		[Loc.t("반경"), (38.0 + level * 2.0) * area() * aw(1.0, 1.3), "px"],
		[Loc.t("원반"), count(), Loc.t("개")],
	]


func next_desc() -> String:
	if level == 0:
		return Loc.t("금빛 원반이 몸 주위를 돌며 닿는 적을 벱니다.")
	return Loc.t("피해 증가, 회전 속도 증가") + (Loc.t(", 원반 +½") if (level + 1) % 3 == 0 else "")
