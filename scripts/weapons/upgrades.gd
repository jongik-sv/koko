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


## 카드 수치 줄: "피해 21 → 26" (지금 레벨이 없으면 다음 값만). w.level = 지금 레벨 (새 무기면 0)
static func stat_text(w: Weapon) -> String:
	var nxt: Array = w.stats_at(w.level + 1)
	var cur: Array = w.stats_at(w.level) if w.level >= 1 else []
	var old := {}
	for s: Array in cur:
		old[s[0]] = s
	var lines: PackedStringArray = []
	for s: Array in nxt:
		var t := "%s %s" % [s[0], _fmt_stat(float(s[1]), str(s[2]))]
		if old.has(s[0]):
			var a := _fmt_stat(float(old[s[0]][1]), str(s[2]))
			var b := _fmt_stat(float(s[1]), str(s[2]))
			if a != b:
				t = "%s %s → %s" % [s[0], a, b]
		lines.append(t)
	return "\n".join(lines)


static func _fmt_stat(v: float, unit: String) -> String:
	match unit:
		"%":
			return "%d%%" % int(round(v * 100.0))
		"초":
			return ("%.2f초" if v < 2.0 else "%.1f초") % v
		"/초":
			return ("%.1f/초" if v < 10.0 else "%d/초") % (v if v < 10.0 else int(round(v)))
		"px":
			return "%d" % int(round(v))
		"배":
			return "%.2f배" % v
		_:
			if absf(v - round(v)) < 0.05 or absf(v) >= 10.0:
				return "%d%s" % [int(round(v)), unit]
			return "%.1f%s" % [v, unit]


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
				out.append({"kind": "weapon", "id": id, "name": def.name, "desc": w.next_desc(), "stats": stat_text(w),
					"color": "gold", "icon": def.icon, "level": w.level + 1, "weight": 3.0})
		elif player.weapons.size() < MAX_WEAPONS:
			var tmp := make_weapon(id)
			tmp.setup(player, player.game)
			tmp.level = 0
			out.append({"kind": "weapon", "id": id, "name": def.name, "desc": tmp.next_desc(), "stats": stat_text(tmp),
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


## 시작 스킬 지정 (Game._auto_preset): order = [시작 무기, 지정한 무기...] 순서.
## 1) 아직 없는 지정 무기를 순서대로 얻고 2) 지정 무기 레벨을 고르게 (낮은 것부터, 같으면 앞 순서) 올리고
## 3) 다 찼으면 지정 밖 새 무기는 빼고(가진 무기 강화·패시브) 가중치로 하나
static func pick_preset(player: Node2D, order: Array, rng: RandomNumberGenerator) -> Dictionary:
	var pool := pool_for(player)
	var by := {}
	for o: Dictionary in pool:
		by[o.id] = o
	for id: Variant in order:
		if by.has(id) and by[id].kind == "weapon" and int(by[id].level) == 1:
			return by[id]
	var best: Dictionary = {}
	for id: Variant in order:
		if by.has(id) and by[id].kind == "weapon" and (best.is_empty() or int(by[id].level) < int(best.level)):
			best = by[id]
	if not best.is_empty():
		return best
	var rest: Array = pool.filter(func(o: Dictionary) -> bool: return not (o.kind == "weapon" and int(o.level) == 1))
	if rest.is_empty():
		return roll(player, 1, rng)[0]
	var total := 0.0
	for o: Dictionary in rest:
		total += o.weight
	var r := rng.randf() * total
	for o: Dictionary in rest:
		r -= o.weight
		if r <= 0.0:
			return o
	return rest[rest.size() - 1]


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


## 게임 중 "내 스킬" 화면 (2026-12-09, 사용자: "스킬설명과 효과를 보여줄 수 있어야"). 방장·혼자가 계산한다.
## [{icon, name, level, max, desc, stats}, ...] : 궁극기 → 무기(지금 효과 수치) → 패시브(레벨만큼 합한 효과)
static func skill_sheet(player: Node2D) -> Array:
	var out: Array = []
	var cd: Dictionary = player.cdef
	if cd.has("ult_name"):
		out.append({"icon": "", "name": "궁극기 · " + str(cd.ult_name), "level": 0, "max": 0,
			"desc": ClassTip.ULT_LINE.get(cd.get("ult", ""), ""), "stats": "궁극기 게이지가 차면 Q / 오른쪽 클릭"})
	for w: Weapon in player.weapons:
		var def: Dictionary = WEAPONS.get(w.id, {})
		var tmp := make_weapon(w.id)
		tmp.setup(player, player.game)
		tmp.level = 0
		var desc: String = tmp.next_desc()
		var name: String = def.get("name", w.id)
		var icon: String = def.get("icon", "")
		if w.awakened and AWAKEN.has(w.id):
			name = "%s (각성: %s)" % [name, AWAKEN[w.id].name]
			desc += "  각성: " + str(AWAKEN[w.id].desc)
			icon = awaken_icon(w.id)
		var parts: PackedStringArray = []
		for st: Array in w.stats():
			parts.append("%s %s" % [st[0], _fmt_stat(float(st[1]), str(st[2]))])
		out.append({"icon": icon, "name": name, "level": w.level, "max": Weapon.MAX_LEVEL,
			"desc": desc, "stats": " · ".join(parts)})
	for id: String in player.passives:
		var def: Dictionary = PASSIVES.get(id, {})
		var lv: int = player.passives[id]
		out.append({"icon": def.get("icon", ""), "name": def.get("name", id), "level": lv,
			"max": def.get("max", PASSIVE_MAX), "desc": "레벨마다 " + str(def.get("desc", "")), "stats": _passive_total(str(def.get("desc", "")), lv)})
	return out


## "피해량 +8%" 와 레벨 3 → "지금 피해량 +24%" (숫자 하나짜리 설명만, 아니면 빈 글)
static func _passive_total(desc: String, lv: int) -> String:
	var re := RegEx.create_from_string("([+-]?)(\\d+(?:\\.\\d+)?)")
	var ms := re.search_all(desc)
	if ms.size() != 1:
		return ""
	var m := ms[0]
	var v := float(m.get_string(2)) * lv
	var num := ("%d" % int(round(v))) if absf(v - round(v)) < 0.01 else ("%.1f" % v)
	return "지금 " + desc.substr(0, m.get_start()) + m.get_string(1) + num + desc.substr(m.get_end())
