class_name Elem
extends RefCounted
## 속성 6종 + 물리. 스킬마다 속성 하나, 속성마다 상태이상 하나 (기획서 '속성' 절).
## 상태이상과 반응 계산은 EnemyManager.damage 가 한다 (방장만).

const FIRE := "fire"
const COLD := "cold"
const LIGHT := "light"
const POISON := "poison"
const DARK := "dark"
const HOLY := "holy"
const PHYS := "phys"
## 칼날: 물리 + 출혈
const BLADE := "blade"
## 네트워크로 보낼 때 쓰는 번호 순서
const CODE: Array[String] = [FIRE, COLD, LIGHT, POISON, DARK, HOLY, PHYS, BLADE]

## 스킬 id -> 속성. 적을 때리지 않는 지원 스킬은 없음.
const WEAPON := {
	"fireball": FIRE, "corpse_blast": FIRE, "ember_lantern": FIRE,
	"frost_lance": COLD, "frost_ring": COLD,
	"chain_lightning": LIGHT, "arcane_bolt": LIGHT, "thunder_cloud": LIGHT,
	"plague_cloud": POISON, "death_shroud": POISON,
	"death_mark": DARK, "curse_bell": DARK, "spin_scythe": DARK, "shadow_clones": DARK, "grimoire": DARK,
	"holy_disc": HOLY, "light_barrier": HOLY, "purify": HOLY, "heal_pulse": HOLY, "life_chain": HOLY,
	"chain_anchor": PHYS, "shield_rush": PHYS, "taunt_shout": PHYS, "thorn_mail": PHYS, "bone_spear": PHYS,
	"echo_bell": PHYS, "flail": PHYS, "battle_bell": PHYS, "raise_dead": PHYS,
	"return_blade": BLADE,
}

const NAME := {
	FIRE: "화염", COLD: "냉기", LIGHT: "번개", POISON: "독", DARK: "암흑", HOLY: "신성", PHYS: "물리", BLADE: "물리",
}

## 피해 숫자·카드 표시 색
const COLOR := {
	FIRE: Color(1.0, 0.55, 0.25), COLD: Color(0.55, 0.85, 1.0), LIGHT: Color(1.0, 0.95, 0.45),
	POISON: Color(0.55, 1.0, 0.4), DARK: Color(0.8, 0.5, 1.0), HOLY: Color(1.0, 0.85, 0.5),
	PHYS: Color(1, 1, 1), BLADE: Color(1.0, 0.75, 0.75),
}

## 상태 아이콘 (art 8. 상태 아이콘을 자른 것)
const ICON_DIR := "res://assets/sprites/icons/"
const ICON := {
	FIRE: "status_fire", COLD: "status_chill", LIGHT: "status_shock", POISON: "status_poison",
	DARK: "status_vulnerable", HOLY: "status_blind", PHYS: "status_physical", BLADE: "status_bleed",
}


static func of(weapon_id: String) -> String:
	return WEAPON.get(weapon_id, "")


## 반응·상태이상 판정용: 칼날은 물리로 본다
static func base(e: String) -> String:
	return PHYS if e == BLADE else e


static func icon(e: String, small := true) -> String:
	if not ICON.has(e):
		return ""
	var p: String = ICON_DIR + ICON[e] + ("_s.png" if small else ".png")
	return p if ResourceLoader.exists(p) else ""
