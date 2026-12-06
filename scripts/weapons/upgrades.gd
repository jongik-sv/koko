class_name Upgrades
extends RefCounted
## 레벨업 카드에 나오는 스킬과 패시브 목록.
## 카드 색: cyan 방어·생존, gold 공격, magenta 유틸 (기획서 규칙)

const ICON := "res://assets/sprites/"
const MAX_WEAPONS := 6
const MAX_PASSIVES := 6
const PASSIVE_MAX := 5

const WEAPONS := {
	# 마법사
	"arcane_bolt": {"name": "비전 화살", "icon": ICON + "fx/magic_missile_0.png", "classes": ["mage"]},
	"fireball": {"name": "화염구", "icon": ICON + "fx/fireball.png", "classes": ["mage"]},
	"chain_lightning": {"name": "연쇄 번개", "icon": ICON + "fx/lightning_0.png", "classes": ["mage"]},
	"frost_lance": {"name": "서리 창", "icon": ICON + "fx/ice_shard_0.png", "classes": ["mage"]},
	# 보루 기사
	"chain_anchor": {"name": "사슬 닻", "icon": ICON + "items/chain_anchor.png", "classes": ["knight"]},
	"taunt_shout": {"name": "도발의 함성", "icon": ICON + "fx/hit_spark_2.png", "classes": ["knight"]},
	"thorn_mail": {"name": "가시 갑주", "icon": ICON + "items/gauntlet.png", "classes": ["knight"]},
	"shield_rush": {"name": "방패 돌진", "icon": ICON + "knight/knight_walk_right_0.png", "classes": ["knight"]},
	# 그림자 사냥꾼
	"spin_scythe": {"name": "회전 낫", "icon": ICON + "items/scythe.png", "classes": ["hunter"]},
	"return_blade": {"name": "귀환 칼날", "icon": ICON + "items/boomerang.png", "classes": ["hunter"]},
	"shadow_clones": {"name": "그림자 분신", "icon": ICON + "hunter/hunter_idle_0.png", "classes": ["hunter"]},
	"death_mark": {"name": "죽음의 표식", "icon": ICON + "fx/hit_spark_3.png", "classes": ["hunter"]},
	# 종지기
	"battle_bell": {"name": "전투의 종", "icon": ICON + "items/bell.png", "classes": ["bell"]},
	"swift_hymn": {"name": "질주의 찬가", "icon": ICON + "bell/bell_walk_right_0.png", "classes": ["bell"]},
	"curse_bell": {"name": "약화의 종", "icon": ICON + "items/void_orb.png", "classes": ["bell"]},
	"echo_bell": {"name": "메아리", "icon": ICON + "bell/bell_idle_0.png", "classes": ["bell"]},
	# 등불 사제
	"heal_pulse": {"name": "치유의 고동", "icon": ICON + "items/lantern.png", "classes": ["priest"]},
	"life_chain": {"name": "생명의 사슬", "icon": ICON + "items/potion.png", "classes": ["priest"]},
	"light_barrier": {"name": "빛의 방벽", "icon": ICON + "fx/holy_blade_0.png", "classes": ["priest"]},
	"purify": {"name": "정화", "icon": ICON + "fx/level_up_burst.png", "classes": ["priest"]},
	# 강령술사
	"raise_dead": {"name": "망자 일으키기", "icon": ICON + "enemies/skeleton.png", "classes": ["necro"]},
	"bone_spear": {"name": "뼈 창", "icon": ICON + "fx/ice_shard_1.png", "classes": ["necro"]},
	"corpse_blast": {"name": "시체 폭발", "icon": ICON + "fx/explosion_2.png", "classes": ["necro"]},
	"death_shroud": {"name": "죽음의 장막", "icon": ICON + "fx/poison_cloud_1.png", "classes": ["necro"]},
	# 공용
	"holy_disc": {"name": "성광 원반", "icon": ICON + "fx/holy_blade_1.png", "classes": []},
	"flail": {"name": "철퇴 사슬", "icon": ICON + "items/flail.png", "classes": []},
	"grimoire": {"name": "금서", "icon": ICON + "items/grimoire.png", "classes": []},
	"plague_cloud": {"name": "역병 안개", "icon": ICON + "fx/poison_cloud_0.png", "classes": []},
	"ember_lantern": {"name": "불씨 등잔", "icon": ICON + "fx2/wp_lantern_1.png", "classes": []},
	"frost_ring": {"name": "서리 고리", "icon": ICON + "fx2/wp_frost_ring_1.png", "classes": []},
	"thunder_cloud": {"name": "뇌운", "icon": ICON + "fx2/wp_cloud_1.png", "classes": []},
}

const PASSIVES := {
	"vigor": {"name": "강인함", "desc": "최대 체력 +10%", "color": "cyan", "icon": ICON + "items/potion.png"},
	"armor": {"name": "갑주", "desc": "받는 피해 -4%", "color": "cyan", "icon": ICON + "items/gauntlet.png"},
	"might": {"name": "힘", "desc": "피해량 +8%", "color": "gold", "icon": ICON + "fx/explosion_2.png"},
	"wisdom": {"name": "지혜", "desc": "재사용 대기시간 -6%", "color": "gold", "icon": ICON + "fx/magic_missile_2.png"},
	"multi": {"name": "다중", "desc": "투사체 +1 (최대 3레벨)", "color": "gold", "icon": ICON + "items/boomerang.png", "max": 3},
	"area": {"name": "범위", "desc": "공격 범위 +10%", "color": "magenta", "icon": ICON + "items/void_orb.png"},
	"swift": {"name": "신속", "desc": "이동 속도 +7%", "color": "magenta", "icon": ICON + "items/gem_green.png"},
	"attract": {"name": "인력", "desc": "보석 흡수 범위 +25%", "color": "magenta", "icon": ICON + "items/magnet.png"},
	"duration": {"name": "지속", "desc": "효과 지속시간 +10%", "color": "magenta", "icon": ICON + "items/bell.png"},
	"hex": {"name": "주술", "desc": "상태이상 위력·지속 +12%", "color": "magenta", "icon": ICON + "icons/status_vulnerable.png"},
}


## 각성 짝: 스킬 id -> 짝 패시브, 각성 이름, 설명. 아이콘은 items/awaken_<id>.png (art/4. 각성 무기 아이콘)
const AWAKEN := {
	"flail": {"passive": "vigor", "name": "별똥 철퇴", "desc": "철퇴 +2, 피해 1.3배"},
	"grimoire": {"passive": "wisdom", "name": "끝없는 장서", "desc": "페이지 2배, 무한 관통"},
	"holy_disc": {"passive": "area", "name": "태양 고리", "desc": "원반 +2, 궤도 확대"},
	"plague_cloud": {"passive": "duration", "name": "검은 역병", "desc": "구름 크기 1.3배, 피해 1.3배"},
	"arcane_bolt": {"passive": "multi", "name": "룬 폭풍", "desc": "화살 2배, 3명 관통"},
	"chain_anchor": {"passive": "armor", "name": "심연의 닻", "desc": "앞뒤를 모두 휩쓸고 범위 확대"},
	"spin_scythe": {"passive": "might", "name": "피의 초승달", "desc": "낫 +2, 피해 1.3배"},
	"battle_bell": {"passive": "area", "name": "대성당의 종", "desc": "종이 2배 빠르게 울려 충격파도 2배"},
	"heal_pulse": {"passive": "vigor", "name": "생명의 성가", "desc": "고동 2배 빠르게 (회복도 2배), 피해 1.3배"},
	"raise_dead": {"passive": "duration", "name": "해골 기사단", "desc": "하수인 +3, 더 크고 강하게, 소환 빠르게"},
}


## 보물 상자에서 각성할 스킬. 없으면 null.
static func awaken_icon(id: String) -> String:
	var p := ICON + "items/awaken_%s.png" % id
	return p if ResourceLoader.exists(p) else ""


static func awaken_candidate(player: Node2D) -> Weapon:
	for w: Weapon in player.weapons:
		if w.awakened or w.level < Weapon.MAX_LEVEL or not AWAKEN.has(w.id):
			continue
		if player.passives.get(AWAKEN[w.id].passive, 0) >= 1:
			return w
	return null


static func make_weapon(id: String) -> Weapon:
	var w: Weapon = load("res://scripts/weapons/%s.gd" % id).new()
	w.id = id
	return w


## 플레이어가 지금 고를 수 있는 선택지 전체. 각 항목: {kind, id, name, desc, color, icon, level}
static func pool_for(player: Node2D, exclude := {}) -> Array:
	var out: Array = []
	var owned := {}
	for w: Weapon in player.weapons:
		owned[w.id] = w
	var banned: Dictionary = player.banned
	for id: String in WEAPONS:
		if banned.has(id) or exclude.has(id):
			continue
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
		if banned.has(id) or exclude.has(id):
			continue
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
static func roll(player: Node2D, n: int, rng: RandomNumberGenerator, exclude := {}) -> Array:
	var pool := pool_for(player, exclude)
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
