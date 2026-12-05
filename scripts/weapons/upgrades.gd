class_name Upgrades
extends RefCounted
## 레벨업 카드에 나오는 스킬과 패시브 목록.
## 카드 색: cyan 방어·생존, gold 공격, magenta 유틸 (기획서 규칙)

const ICON := "res://assets/sprites/"
const MAX_WEAPONS := 6
const MAX_PASSIVES := 6
const PASSIVE_MAX := 5

const WEAPONS := {
	"arcane_bolt": {"name": "비전 화살", "script": "res://scripts/weapons/arcane_bolt.gd", "icon": ICON + "fx/magic_missile_0.png", "classes": ["mage"]},
	"fireball": {"name": "화염구", "script": "res://scripts/weapons/fireball.gd", "icon": ICON + "fx/fireball.png", "classes": ["mage"]},
	"chain_lightning": {"name": "연쇄 번개", "script": "res://scripts/weapons/chain_lightning.gd", "icon": ICON + "fx/lightning_0.png", "classes": ["mage"]},
	"frost_lance": {"name": "서리 창", "script": "res://scripts/weapons/frost_lance.gd", "icon": ICON + "fx/ice_shard_0.png", "classes": ["mage"]},
	"holy_disc": {"name": "성광 원반", "script": "res://scripts/weapons/holy_disc.gd", "icon": ICON + "fx/holy_blade_1.png", "classes": []},
}

const PASSIVES := {
	"vigor": {"name": "강인함", "desc": "최대 체력 +10%", "color": "cyan", "icon": ICON + "items/potion.png"},
	"armor": {"name": "갑주", "desc": "받는 피해 -4%", "color": "cyan", "icon": ICON + "items/gauntlet.png"},
	"might": {"name": "힘", "desc": "피해량 +8%", "color": "gold", "icon": ICON + "items/flail.png"},
	"wisdom": {"name": "지혜", "desc": "재사용 대기시간 -6%", "color": "gold", "icon": ICON + "items/grimoire.png"},
	"multi": {"name": "다중", "desc": "투사체 +1 (최대 3레벨)", "color": "gold", "icon": ICON + "items/boomerang.png", "max": 3},
	"area": {"name": "범위", "desc": "공격 범위 +10%", "color": "magenta", "icon": ICON + "items/void_orb.png"},
	"swift": {"name": "신속", "desc": "이동 속도 +7%", "color": "magenta", "icon": ICON + "items/gem_green.png"},
	"attract": {"name": "인력", "desc": "보석 흡수 범위 +25%", "color": "magenta", "icon": ICON + "items/magnet.png"},
	"duration": {"name": "지속", "desc": "효과 지속시간 +10%", "color": "magenta", "icon": ICON + "items/bell.png"},
}


static func make_weapon(id: String) -> Weapon:
	var w: Weapon = load(WEAPONS[id].script).new()
	w.id = id
	return w


## 플레이어가 지금 고를 수 있는 선택지 전체. 각 항목: {kind, id, name, desc, color, icon, level}
static func pool_for(player: Node2D) -> Array:
	var out: Array = []
	var owned := {}
	for w: Weapon in player.weapons:
		owned[w.id] = w
	for id: String in WEAPONS:
		var def: Dictionary = WEAPONS[id]
		var cls: Array = def.classes
		if not cls.is_empty() and not cls.has(player.class_id):
			continue
		if owned.has(id):
			var w: Weapon = owned[id]
			if w.level < Weapon.MAX_LEVEL:
				out.append({"kind": "weapon", "id": id, "name": def.name, "desc": w.next_desc(),
					"color": "gold", "icon": def.icon, "level": w.level + 1, "weight": 3.0})
		elif player.weapons.size() < MAX_WEAPONS:
			var tmp := make_weapon(id)
			tmp.level = 0
			out.append({"kind": "weapon", "id": id, "name": def.name, "desc": tmp.next_desc(),
				"color": "gold", "icon": def.icon, "level": 1, "weight": 4.0 if player.weapons.size() < 3 else 2.0})
	for id: String in PASSIVES:
		var def: Dictionary = PASSIVES[id]
		var lv: int = player.passives.get(id, 0)
		var mx: int = def.get("max", PASSIVE_MAX)
		if lv >= mx:
			continue
		if lv == 0 and player.passives.size() >= MAX_PASSIVES:
			continue
		out.append({"kind": "passive", "id": id, "name": def.name, "desc": def.desc,
			"color": def.color, "icon": def.icon, "level": lv + 1, "weight": 1.6})
	return out


## 가중치에 따라 서로 다른 n 개를 뽑는다. 다 떨어지면 회복/금화 카드로 채운다.
static func roll(player: Node2D, n: int, rng: RandomNumberGenerator) -> Array:
	var pool := pool_for(player)
	var picks: Array = []
	while picks.size() < n and not pool.is_empty():
		var total := 0.0
		for o: Dictionary in pool:
			total += o.weight
		var r := rng.randf() * total
		for k in pool.size():
			r -= pool[k].weight
			if r <= 0.0 or k == pool.size() - 1:
				picks.append(pool[k])
				pool.remove_at(k)
				break
	var fillers := [
		{"kind": "heal", "id": "heal", "name": "회복", "desc": "체력 30% 회복", "color": "cyan", "icon": ICON + "items/potion.png", "level": 0},
		{"kind": "gold", "id": "gold", "name": "해골 금화", "desc": "금화 +25", "color": "magenta", "icon": ICON + "items/coin.png", "level": 0},
	]
	var f := 0
	while picks.size() < n:
		picks.append(fillers[f % fillers.size()])
		f += 1
	return picks
