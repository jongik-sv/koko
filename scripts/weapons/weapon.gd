class_name Weapon
extends RefCounted
## 자동 발동 스킬의 기본 클래스. 레벨 1~8.
## 하위 클래스는 base_cooldown() 과 fire() 를 채운다. 항상 켜져 있는 스킬은 update() 를 덮어쓴다.

const MAX_LEVEL := 8
const AWAKEN_DMG := 1.3
## 장비 스킬 레벨 상한 (최대 13레벨: 재사용 공식 "기본 - 레벨×n" 이 0 아래로 가지 않게)
const BONUS_MAX := 5

var id := ""
## 레벨업 카드로 올린 기본 레벨 (1~8)
var lv := 1
## 실제로 쓰는 레벨 = 기본 레벨 + 장비 스킬 레벨 (2026-12-10, 사용자: "아이템에서 스킬 레벨도 올리도록").
## 장비 옵션 "lvl:<무기>"·"lvl_all" 만큼 8 을 넘을 수 있다. 무기 공식은 모두 level 을 읽으므로 그대로 세진다
var level: int:
	get:
		return lv + bonus_level()
	set(v):
		lv = maxi(v, 0)
var player: Node2D
var game: Node
var _t := 0.3
## 각성: 최대 레벨 + 짝 패시브 상태에서 보물 상자를 열면 켜진다. 피해 1.3배(2026-12-07 1.5 → 1.3: 각성 무기가 뒤 스테이지 피해의 20~55%), 무기마다 고유 변화.
var awakened := false


func setup(p: Node2D, g: Node) -> void:
	player = p
	game = g


## 무기가 만든 장식 스프라이트를 치운다 (나간 플레이어를 지울 때)
func cleanup() -> void:
	for k in ["_balls", "_discs", "_pool", "_clones", "_blades"]:
		var arr: Variant = get(k)
		if arr is Array:
			for s in arr:
				if is_instance_valid(s):
					s.queue_free()
			arr.clear()


func base_cooldown() -> float:
	return 1.0


func update(delta: float) -> void:
	_t -= delta
	if _t <= 0.0:
		_t = base_cooldown() * cd_mult()
		fire()
		player.on_cast(id)


func fire() -> void:
	pass


## 다음 레벨에서 무엇이 좋아지는지 (레벨업 카드 설명)
func next_desc() -> String:
	return ""


## 카드에 보일 자세한 수치 (2026-12-08, 사용자: "스킬설명에 효과를 자세히 적어줘").
## [[이름, 값, 단위], ...]. 지금 level·각성·플레이어 능력치 기준으로 실제 쓰는 식 그대로 계산한다.
## 단위: "" (정수로), "초", "%" (값 0.25 -> 25%), "/초", "px". 무기마다 덮어쓴다
func stats() -> Array:
	return [[Loc.t("재사용"), base_cooldown() * cd_mult(), Loc.t("초")]]


var _no_bonus := false


## 레벨업 카드 설명: 다음 기본 레벨 기준 (장비 스킬 레벨을 빼고 본다)
func next_desc_base() -> String:
	_no_bonus = true
	var d := next_desc()
	_no_bonus = false
	return d


## 장비가 올려 주는 스킬 레벨
func bonus_level() -> int:
	if _no_bonus or player == null or not player.has_method("m"):
		return 0
	return mini(int(player.call("m", "lvl:" + id) + player.call("m", "lvl_all")), BONUS_MAX)


## 기본 레벨 at 의 stats (기본 레벨을 잠깐 바꿔 부른다. 장비 스킬 레벨은 그대로 더해진다)
func stats_at(at: int) -> Array:
	var keep := lv
	lv = at
	var s := stats()
	lv = keep
	return s


func dmg(base: float) -> float:
	return base * player.might() * (AWAKEN_DMG if awakened else 1.0) * (1.0 + player.m("dmg:" + id))


## 성장(스킬트리)의 무기별 범위·발 수를 더한 값. 무기 스크립트는 player.area() 대신 이것을 쓴다
func area() -> float:
	return player.area() * (1.0 + player.m("area:" + id))


## 재사용 배율 (성장의 무기별 재사용 속도 포함)
func cd_mult() -> float:
	return player.cooldown_mult() / (1.0 + player.m("cd:" + id))


func amount() -> int:
	return player.amount() + int(player.m("amt:" + id))


## 투사체 묶기 (2026-12-12 사용자: "금서랑 비전화살도 엄청 많아", 폰 22fps · 투사체 188):
## 원래 발 수 raw 를 old_div 로 나눠 쏘던 것을 new_div 로 더 묶는다. 쏘는 수는 ceil(raw / new_div),
## 총 피해(= ceil(raw / old_div) * old_div 발 몫)는 그대로 두고 한 발 피해 배율로 옮긴다
func pack_n(raw: float, new_div: float) -> int:
	return maxi(1, ceili(raw / new_div))


func pack_mult(raw: float, old_div: float, new_div: float) -> float:
	return float(ceili(raw / old_div)) * old_div / float(pack_n(raw, new_div))


## 묶여 세진 한 발은 조금 크게 보이게 (배율 2 -> x1.1, 6 -> x1.3, 최대 x1.4)
func pack_scale(mult: float) -> float:
	return minf(1.0 + 0.05 * maxf(mult - 1.0, 0.0), 1.4)


## 각성 전이면 a, 후면 b
func aw(a: Variant, b: Variant) -> Variant:
	return b if awakened else a


## 직접 타격: 치명타 판정과 직업 패시브를 함께 처리한다.
func hit(e: EnemyManager.Enemy, base: float, from_pos := Vector2.INF, knock := 0.0) -> void:
	var crit: bool = GameRng.rng.randf() < player.crit_chance()
	game.enemies.damage(e, dmg(base) * (2.0 if crit else 1.0), from_pos, knock, crit, false, player, Elem.of(id))


## 투사체 공통 옵션 (주인, 치명타 확률)을 덧붙인다.
func popts(opts: Dictionary) -> Dictionary:
	opts["owner"] = player
	opts["crit"] = player.crit_chance()
	if not opts.has("elem"):
		opts["elem"] = Elem.of(id)
	return opts


func solo() -> bool:
	# 메뉴 스킬 트리(게임 밖 캐릭터)는 game 이 없다 -> 혼자로 본다
	return game == null or game.players.size() <= 1
