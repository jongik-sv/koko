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


## 단련 카드 (2026-12-10, 사용자: "캐릭터 레벨로 도전해야 육성을 할 맛이 나지"): 캐릭터가 판이 끝나도 남으므로
## 무기·패시브를 다 채운 뒤에도 레벨업이 힘이 되게 한다. 고를 카드가 모자라면 회복·금화 대신 나온다.
## 한 장마다 mod 에 v 만큼 영구히 더한다 (Player.train → 성장 효과와 함께 합침). 상한 없음
const TRAIN := {
	"t_might": {"name": "단련: 힘", "desc": "피해 +3%", "mod": "might", "v": 0.03, "color": "gold", "icon": ICON + "fx/explosion_2.png"},
	"t_vigor": {"name": "단련: 체력", "desc": "최대 체력 +4%", "mod": "hp", "v": 0.04, "color": "cyan", "icon": ICON + "items/potion.png"},
	"t_haste": {"name": "단련: 손놀림", "desc": "공격 속도 +2%", "mod": "haste", "v": 0.02, "color": "gold", "icon": ICON + "fx/magic_missile_2.png"},
	"t_area": {"name": "단련: 넓이", "desc": "공격 범위 +3%", "mod": "area", "v": 0.03, "color": "magenta", "icon": ICON + "items/void_orb.png"},
	"t_guard": {"name": "단련: 굳건함", "desc": "받는 피해 -1%", "mod": "armor", "v": 0.01, "color": "cyan", "icon": ICON + "items/gauntlet.png"},
}


static func train_option(player: Node2D, id: String) -> Dictionary:
	var def: Dictionary = TRAIN[id]
	return {"kind": "train", "id": id, "name": def.name, "desc": def.desc, "color": def.color, "icon": def.icon,
		"level": int(player.train.get(id, 0)) + 1, "weight": 1.0}


## 단련 몫을 성장 효과 키로: {"t_might": 2} -> {"might": 0.06}
static func train_mods(train: Dictionary) -> Dictionary:
	var out := {}
	for id: String in train:
		if TRAIN.has(id):
			var def: Dictionary = TRAIN[id]
			out[def.mod] = float(out.get(def.mod, 0.0)) + float(def.v) * int(train[id])
	return out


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
		if w.awakened or w.lv < Weapon.MAX_LEVEL or not AWAKEN.has(w.id):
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
	var nxt: Array = w.stats_at(w.lv + 1)
	var cur: Array = w.stats_at(w.lv) if w.lv >= 1 else []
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
	# 무기 stats() 의 단위 글도 번역되어 오므로 한국어 단위로 되돌려 고른다
	if Loc.en():
		unit = {Loc.t("초"): "초", Loc.t("/초"): "/초", Loc.t("배"): "배"}.get(unit, unit)
	match unit:
		"%":
			return "%d%%" % int(round(v * 100.0))
		"초":
			return (Loc.t("%.2f초") if v < 2.0 else Loc.t("%.1f초")) % v
		"/초":
			return (Loc.t("%.1f/초") if v < 10.0 else Loc.t("%d/초")) % (v if v < 10.0 else int(round(v)))
		"px":
			return "%d" % int(round(v))
		"배":
			return Loc.f("%.2f배", v)
		_:
			if absf(v - round(v)) < 0.05 or absf(v) >= 10.0:
				return "%d%s" % [int(round(v)), unit]
			return "%.1f%s" % [v, unit]


# ---------------------------------------------------------------- 스킬 트리 (디아블로식)
## 2026-12-10 (사용자: "스킬 시스템도 아예 디아블로 처럼", 고름: "스킬 포인트 직접 배분", "자동 발동 유지"):
## 레벨업마다 스킬 포인트 1 (Player.pending_levels). 무작위 카드 없이 직업별 스킬 트리에 직접 찍는다.
## 디아블로 4 처럼 (사용자: "스킬을 찍고 찍은 스킬에서 스킬 레벨을 더 투자", "디아블로4 형태가 그런식"):
## 칸을 처음 찍으면 배우고, 같은 칸에 더 찍으면 레벨이 오른다. 아래 단은 '트리에 찍은 포인트 수'로 열린다.
## 칸마다 [필요한 찍은 포인트 수, 먼저 찍어야 할 칸]. 레벨업마다 1포인트라 찍은 수 ≈ 레벨 - 1.
## 무기 6개·패시브 6개 상한은 그대로라 무엇을 찍을지 골라야 한다. 무기 최대 8레벨(장비로 +5), 패시브 5(다중 3).
## 단련은 Lv 20 부터 끝없이 찍는 포인트 자리 (빌드가 다 찬 뒤)
const CLASS_REQ := [0, 2, 7, 14]
const COMMON_REQ := {
	"holy_disc": [1, ""], "flail": [1, ""],
	"grimoire": [5, "holy_disc"], "plague_cloud": [5, "flail"],
	"frost_ring": [11, "grimoire"], "ember_lantern": [11, "plague_cloud"],
	"thunder_cloud": [19, "frost_ring"],
}
## 순서 = 트리 화면 배치 (2칸씩 줄로 채운다). 선행 칸 바로 아래에 다음 칸이 오게 해서 선이 엇갈리지 않게
## (2026-12-10, 사용자: "왜 꼬여 있어?", "선이 꼬여 있다는 말이야").
## 왼쪽 열: 강인함, 힘 → 지혜, 범위 → 다중 / 오른쪽 열: 방어, 신속, 자력, 지속 → 저주
const PASSIVE_REQ := {
	"vigor": [0, ""], "armor": [0, ""],
	"might": [0, ""], "swift": [0, ""],
	"wisdom": [4, "might"], "attract": [0, ""],
	"area": [4, ""], "duration": [4, ""],
	"multi": [11, "area"], "hex": [7, "duration"],
}
const TRAIN_REQ := 19


## 트리에 찍은 포인트 수 (시작 스킬 1레벨은 빼고): 무기 레벨 + 패시브 레벨 + 단련
static func spent_points(player: Node2D) -> int:
	var n := 0
	for w: Weapon in player.weapons:
		n += w.lv
	for id: String in player.passives:
		n += int(player.passives[id])
	for id: String in player.train:
		n += int(player.train[id])
	n += Meta.spent(player.class_id, player.talents)
	return maxi(n - 1, 0)


## 성장 트리(특성) 칸을 찍을 수 없는 까닭 ("" 이면 가능). 포인트 비용은 노드마다 1·1·2·2·3
static func talent_lock(player: Node2D, nid: String) -> String:
	var f := Meta.find_node(player.class_id, nid)
	if f.is_empty():
		return Loc.t("없는 칸")
	if player.talents.has(nid):
		return Loc.t("배움")
	var i: int = f[1]
	if i > 0 and not player.talents.has(Meta.node_id(f[0].id, i - 1)):
		return Loc.f("먼저 「%s」", str(f[0].nodes[i - 1][0]))
	if Meta.is_cap(f[0], i):
		for t: String in player.talents:
			var g := Meta.find_node(player.class_id, t)
			if not g.is_empty() and Meta.is_cap(g[0], g[1]):
				return Loc.t("궁극은 하나만 (메뉴 성장 화면에서 바꾸기)")
	if player.pending_levels < int(Meta.COST[i]):
		return Loc.f("스킬 포인트 %d 필요", int(Meta.COST[i]))
	return ""


## 칸의 [필요 레벨, 먼저 찍을 칸] (트리에 없는 칸은 [999, ""])
static func node_req(player: Node2D, kind: String, id: String) -> Array:
	match kind:
		"weapon":
			var sk: Array = ClassDefs.DEFS.get(player.class_id, {}).get("skills", [])
			var i := sk.find(id)
			if i >= 0:
				return [CLASS_REQ[mini(i, CLASS_REQ.size() - 1)], "" if i == 0 else str(sk[i - 1])]
			return COMMON_REQ.get(id, [999, ""])
		"passive":
			return PASSIVE_REQ.get(id, [999, ""])
		"train":
			return [TRAIN_REQ, ""]
	return [999, ""]


## 포인트 1 돌려받기 (메뉴 스킬 트리 오른쪽 클릭, 2026-12-10 사용자: "오른쪽 버튼 누르면 스킬 - 해줘").
## 무기·패시브·단련은 1레벨 내리고(0 이 되면 빠진다), 특성은 그 칸을 내려놓는다.
## 다른 칸이 이 칸을 필요로 하거나 찍은 포인트 조건이 깨지면 막는다. 시작 스킬은 1레벨 아래로 못 내린다.
## 되면 "" 를, 안 되면 까닭을 돌려준다
static func unspend(player: Node2D, id: String) -> String:
	var before := _tree_broken(player)
	var refund := 1
	var undo: Callable
	var f := Meta.find_node(player.class_id, id)
	if not f.is_empty():
		if not player.talents.has(id):
			return Loc.t("배우지 않은 칸")
		if f[1] < 4 and player.talents.has(Meta.node_id(f[0].id, f[1] + 1)):
			return Loc.f("아래 「%s」부터 내려놓으세요", str(f[0].nodes[f[1] + 1][0]))
		player.talents.erase(id)
		refund = int(Meta.COST[f[1]])
		undo = func() -> void: player.talents.append(id)
	elif PASSIVES.has(id) and player.passives.has(id):
		var lv := int(player.passives[id])
		if lv <= 1:
			player.passives.erase(id)
		else:
			player.passives[id] = lv - 1
		undo = func() -> void: player.passives[id] = lv
	elif TRAIN.has(id) and int(player.train.get(id, 0)) > 0:
		var lv := int(player.train[id])
		if lv <= 1:
			player.train.erase(id)
		else:
			player.train[id] = lv - 1
		undo = func() -> void: player.train[id] = lv
	else:
		var at := -1
		for k in player.weapons.size():
			if player.weapons[k].id == id:
				at = k
		if at < 0:
			return Loc.t("배우지 않은 칸")
		var w: Weapon = player.weapons[at]
		if w.awakened:
			return Loc.t("각성한 스킬은 내릴 수 없음 (각성이 사라짐)")
		var sk: Array = ClassDefs.DEFS.get(player.class_id, {}).get("skills", [])
		if w.lv <= 1 and (not sk.is_empty() and id == str(sk[0]) or player.weapons.size() <= 1):
			return Loc.t("시작 스킬은 1레벨 아래로 내릴 수 없음")
		var aw: bool = w.awakened
		w.lv -= 1
		if w.lv < Weapon.MAX_LEVEL:
			w.awakened = false
		if w.lv <= 0:
			player.weapons.remove_at(at)
		undo = func() -> void:
			if w.lv <= 0:
				player.weapons.insert(at, w)
			w.lv += 1
			w.awakened = aw
	# 이미 깨져 있던 것(예전 저장)은 빼고, 이번에 새로 깨지는 것만 막는다
	for bad: String in _tree_broken(player):
		if not before.has(bad):
			undo.call()
			return bad
	player.pending_levels += refund
	return ""


## 지금 가진 칸들이 여전히 조건을 지키는지 (선행 칸, 찍은 포인트 수). 깨지면 그 까닭
static func _tree_broken(player: Node2D) -> Array:
	var sp := spent_points(player)
	var owned: Array = []
	for w: Weapon in player.weapons:
		owned.append(["weapon", w.id, w.lv])
	for id: String in player.passives:
		owned.append(["passive", id, int(player.passives[id])])
	for id: String in player.train:
		owned.append(["train", id, int(player.train[id])])
	var sk: Array = ClassDefs.DEFS.get(player.class_id, {}).get("skills", [])
	var out: Array = []
	for o: Array in owned:
		if o[0] == "weapon" and not sk.is_empty() and o[1] == str(sk[0]):
			continue
		var rq: Array = node_req(player, o[0], o[1])
		if str(rq[1]) != "" and not _has_node(player, str(rq[1])):
			out.append(Loc.f("「%s」 칸이 이 칸을 필요로 함 (그것부터 내리세요)", _node_name(o[1])))
		elif sp - int(o[2]) < int(rq[0]):
			out.append(Loc.f("「%s」 칸의 조건(트리 %d포인트)이 깨져서 못 내림", [_node_name(o[1]), int(rq[0])]))
	return out


static func _has_node(player: Node2D, id: String) -> bool:
	return player.passives.has(id) or player.weapons.any(func(w: Weapon) -> bool: return w.id == id)


static func _node_name(id: String) -> String:
	if WEAPONS.has(id):
		return WEAPONS[id].name
	if PASSIVES.has(id):
		return PASSIVES[id].name
	return id


## 이 칸에 포인트를 찍을 수 없는 까닭 ("" 이면 찍을 수 있음). 포인트 수는 따로 본다
static func lock_reason(player: Node2D, kind: String, id: String) -> String:
	# 이미 가진 칸은 레벨·선행 조건을 다시 보지 않는다 (예전 무작위 카드로 얻은 스킬도 계속 올릴 수 있게)
	var rq := node_req(player, kind, id)
	var has := kind != "train" and _has_node(player, id)
	if not has and spent_points(player) < int(rq[0]):
		return Loc.f("트리에 %d포인트 더 찍어야 열림", (int(rq[0]) - spent_points(player)))
	if not has and str(rq[1]) != "" and not _has_node(player, str(rq[1])):
		return Loc.f("먼저 「%s」", _node_name(str(rq[1])))
	match kind:
		"weapon":
			var w: Weapon = null
			for x: Weapon in player.weapons:
				if x.id == id:
					w = x
			if w == null:
				return Loc.t("스킬 칸 6개 가득") if player.weapons.size() >= MAX_WEAPONS else ""
			return Loc.t("최고 레벨") if w.lv >= Weapon.MAX_LEVEL else ""
		"passive":
			var lv: int = player.passives.get(id, 0)
			if lv >= int(PASSIVES[id].get("max", PASSIVE_MAX)):
				return Loc.t("최고 레벨")
			return Loc.t("패시브 칸 6개 가득") if lv == 0 and player.passives.size() >= MAX_PASSIVES else ""
	return ""


## 패시브 자세한 설명 (사용자: "각 스킬에 설명도", "상세한 효과까지"): [하는 일, 레벨당 값, 단위 글]
const PASSIVE_LONG := {
	"vigor": ["최대 체력이 늘어납니다. 늘어난 만큼 바로 채워집니다.", 10.0, "최대 체력 +%s%%"],
	"armor": ["적에게 받는 모든 피해가 줄어듭니다 (몸통 박치기·투사체·보스 기술 모두).", 4.0, "받는 피해 -%s%%"],
	"might": ["모든 스킬의 피해가 늘어납니다 (화상·독 같은 지속 피해 포함).", 8.0, "피해 +%s%%"],
	"wisdom": ["모든 스킬의 재사용 대기시간이 짧아져 더 자주 나갑니다.", 6.0, "재사용 대기시간 -%s%%"],
	"multi": ["투사체를 쏘는 스킬이 한 발씩 더 쏩니다. 하수인 스킬은 하수인 상한이 2 늘어납니다. 최대 3레벨.", 1.0, "투사체 +%s"],
	"area": ["모든 스킬의 공격 범위(폭발 반경·장판·회전 반경)가 넓어집니다.", 10.0, "공격 범위 +%s%%"],
	"swift": ["이동 속도가 빨라집니다. 적에게서 벗어나기와 보석 줍기가 쉬워집니다.", 7.0, "이동 속도 +%s%%"],
	"attract": ["보석·금화를 끌어오는 거리가 늘어납니다.", 25.0, "획득 범위 +%s%%"],
	"duration": ["장판·구름·방벽·버프처럼 오래 남는 효과의 지속시간이 늘어납니다.", 10.0, "지속시간 +%s%%"],
	"hex": ["화상·독·빙결·약화 같은 상태이상의 위력과 지속시간이 늘어납니다.", 12.0, "상태이상 위력·지속 +%s%%"],
}


static func _num(v: float) -> String:
	return ("%d" % int(round(v))) if absf(v - round(v)) < 0.01 else ("%.1f" % v)


## 이 패시브를 짝으로 각성하는 스킬들 이름
static func _awaken_pairs(pid: String) -> Array:
	var out: Array = []
	for wid: String in AWAKEN:
		if str(AWAKEN[wid].passive) == pid:
			out.append("%s → %s" % [WEAPONS[wid].name, AWAKEN[wid].name])
	return out


## 트리 칸 자세히: {about, now, next, note}
static func node_detail(player: Node2D, kind: String, id: String, w: Weapon) -> Dictionary:
	match kind:
		"weapon":
			var tmp := make_weapon(id)
			tmp.setup(player, player.game)
			tmp.level = 0
			var about := tmp.next_desc_base()
			var now := ""
			if w != null:
				var parts: PackedStringArray = []
				for st: Array in w.stats():
					parts.append("%s %s" % [st[0], _fmt_stat(float(st[1]), str(st[2]))])
				now = "\n".join(parts)
			var nxt := ""
			if w == null:
				nxt = stat_text(tmp)
			elif w.lv < Weapon.MAX_LEVEL:
				nxt = w.next_desc_base() + "\n" + stat_text(w)
			var note := ""
			if AWAKEN.has(id):
				var a: Dictionary = AWAKEN[id]
				note = Loc.f("각성 「%s」: %s · 조건: 8레벨 + 패시브 「%s」 1 이상에서 보물 상자", [a.name, a.desc, PASSIVES[a.passive].name])
				if w != null and w.awakened:
					note = Loc.f("각성함 「%s」: %s", [a.name, a.desc])
			return {"about": about, "now": now, "next": nxt, "note": note}
		"passive":
			var d: Array = PASSIVE_LONG.get(id, ["", 0.0, ""])
			var lv: int = int(player.passives.get(id, 0))
			var mx := int(PASSIVES[id].get("max", PASSIVE_MAX))
			var per: float = d[1]
			var fmt := str(d[2])
			var now := (Loc.t("지금: ") + fmt % _num(per * lv)) if lv > 0 else Loc.t("아직 배우지 않음")
			var nxt := ("Lv %d: " % (lv + 1) + fmt % _num(per * (lv + 1))) if lv < mx else Loc.t("최고 레벨")
			var pairs := _awaken_pairs(id)
			var note := (Loc.t("각성 짝: ") + ", ".join(pairs)) if not pairs.is_empty() else ""
			return {"about": Loc.f("%s 레벨마다 %s.", [d[0], fmt % _num(per)]), "now": now, "next": nxt, "note": note}
		"train":
			var def: Dictionary = TRAIN[id]
			var n := int(player.train.get(id, 0))
			var v := float(def.v) * 100.0
			var label := str(def.desc).substr(0, str(def.desc).rfind(" "))
			var sign := "-" if def.mod == "armor" else "+"
			return {"about": Loc.f("빌드가 다 찬 뒤 포인트를 쓰는 자리. 한 번 찍을 때마다 %s 이 영구히 %s%s%% (끝없이 찍을 수 있음).", [label, sign, _num(v)]),
				"now": Loc.f("지금: %s %s%s%% (%d번)", [label, sign, _num(v * n), n]),
				"next": Loc.f("다음: %s %s%s%%", [label, sign, _num(v * (n + 1))]),
				# 받는 피해 감소는 직업·갑주·장비·단련·버프를 다 합쳐 80% 까지만 (Player.armor). 넘친 몫은 버려지므로 알려 준다
				"note": _armor_note(player) if def.mod == "armor" else ""}
	return {}


## 굳건함 설명 밑줄: 받는 피해 감소가 어디서 얼마나 오는지와 상한 (2026-12-12 사용자: 굳건함 0번인데 "실제 -80%" 가 "이게 몇%란 말이야?")
static func _armor_note(player: Node2D) -> String:
	var pa: Dictionary = player.armor_parts()
	var pc := func(k: String) -> int: return roundi(float(pa[k]) * 100.0)
	var raw: int = pc.call("raw")
	var cap := roundi(Player.ARMOR_CAP * 100.0)
	var head := Loc.f("받는 피해 감소 합계 -%d%%", raw) + (Loc.f(" → 상한 %d%%만 적용 (굳건함을 더 찍어도 그대로)", cap) if raw >= cap else Loc.f(" (상한 %d%%)", cap))
	return head + "\n" + Loc.f("= 직업 %d + 갑주 패시브 %d + 장비·특성 %d + 굳건함 %d + 버프 %d", [pc.call("class"), pc.call("passive"), pc.call("gear"), pc.call("train"), pc.call("buff")])


## 트리 화면 전체 (방장·혼자가 계산해 참가자에게 보낸다). 순서: 직업 스킬 4 → 공용 스킬 7 → 패시브 10 → 단련 5.
## 각 칸: {kind, id, group, name, desc, stats, color, icon, cur, max, req, lock}
static func tree_nodes(player: Node2D) -> Array:
	var out: Array = []
	var owned := {}
	for w: Weapon in player.weapons:
		owned[w.id] = w
	var sk: Array = ClassDefs.DEFS.get(player.class_id, {}).get("skills", [])
	var ids: Array = sk.duplicate()
	for id: String in COMMON_REQ:
		ids.append(id)
	for id: String in ids:
		if not WEAPONS.has(id):
			continue
		var def: Dictionary = WEAPONS[id]
		var w: Weapon = owned.get(id)
		var tmp := w if w != null else make_weapon(id)
		if w == null:
			tmp.setup(player, player.game)
			tmp.level = 0
		out.append({"kind": "weapon", "id": id, "group": "class" if sk.has(id) else "common", "name": def.name,
			"desc": tmp.next_desc_base(), "stats": stat_text(tmp), "color": "gold", "icon": def.icon,
			"cur": tmp.lv, "bonus": w.bonus_level() if w != null else 0, "max": Weapon.MAX_LEVEL,
			"req": node_req(player, "weapon", id), "lock": lock_reason(player, "weapon", id), "elem": Elem.of(id),
			"detail": node_detail(player, "weapon", id, w)})
	for id: String in PASSIVE_REQ:
		var def: Dictionary = PASSIVES[id]
		out.append({"kind": "passive", "id": id, "group": "passive", "name": def.name, "desc": def.desc, "stats": "",
			"color": def.color, "icon": def.icon, "cur": int(player.passives.get(id, 0)), "bonus": 0,
			"max": int(def.get("max", PASSIVE_MAX)), "req": node_req(player, "passive", id), "lock": lock_reason(player, "passive", id), "elem": "",
			"detail": node_detail(player, "passive", id, null)})
	for id: String in TRAIN:
		var def: Dictionary = TRAIN[id]
		var tdesc: String = def.desc + Loc.t(" (끝없이 찍을 수 있음)")
		if def.mod == "armor":
			# 굳건함: 받는 피해 감소는 다 합쳐 상한까지만 (넘친 포인트는 버려진다)
			var ar: float = player.armor()
			tdesc = def.desc + Loc.f(" · 받는 피해 감소 합계 -%d%% (상한 %d%%)", [roundi(ar * 100.0), roundi(Player.ARMOR_CAP * 100.0)]) + \
				(Loc.t(" (상한 도달: 더 찍어도 그대로)") if ar >= Player.ARMOR_CAP - 0.0001 else "")
		out.append({"kind": "train", "id": id, "group": "train", "name": def.name, "desc": tdesc, "stats": "",
			"color": def.color, "icon": def.icon, "cur": int(player.train.get(id, 0)), "bonus": 0, "max": 0,
			"req": [TRAIN_REQ, ""], "lock": lock_reason(player, "train", id), "elem": "",
			"detail": node_detail(player, "train", id, null)})
	# 특성 (예전 성장 트리): 직업마다 갈래 4개 × 노드 5개. 앞 노드부터, 궁극은 하나만
	var br: Array = Meta.TREES.get(player.class_id, [])
	for b in br.size():
		var bd: Dictionary = br[b]
		for i in 5:
			var nd: Array = bd.nodes[i]
			var nid := Meta.node_id(bd.id, i)
			var has: bool = player.talents.has(nid)
			out.append({"kind": "talent", "id": nid, "group": "talent%d" % b, "gname": str(bd.name), "gcol": bd.color,
				"name": str(nd[0]), "desc": str(nd[1]), "stats": "", "color": "gold", "icon": "", "mods": nd[2],
				"cur": 1 if has else 0, "bonus": 0, "max": 1, "cost": int(Meta.COST[i]), "cap": Meta.is_cap(bd, i),
				"req": [0, Meta.node_id(bd.id, i - 1) if i > 0 else ""], "lock": "" if not has and talent_lock(player, nid) == "" else talent_lock(player, nid),
				"elem": "", "detail": {"about": str(nd[1]), "now": Loc.t("배움") if has else "", "next": "",
				"note": (Loc.f("비용 %d포인트", int(Meta.COST[i]))) + (Loc.t(" · 궁극 노드는 하나만 배울 수 있음") if Meta.is_cap(bd, i) else "")}})
	return out


## 포인트 하나를 이 칸에 쓸 때 apply_upgrade 에 넘길 선택지. 찍을 수 없으면 {}
static func spend_option(player: Node2D, id: String) -> Dictionary:
	var kind := "weapon" if WEAPONS.has(id) else ("passive" if PASSIVES.has(id) else ("train" if TRAIN.has(id) else ""))
	if kind == "" or lock_reason(player, kind, id) != "":
		return {}
	if kind == "weapon":
		var cls: Array = WEAPONS[id].classes
		if not cls.is_empty() and not cls.has(player.class_id):
			return {}
		return {"kind": "weapon", "id": id, "name": WEAPONS[id].name}
	if kind == "passive":
		return {"kind": "passive", "id": id, "name": PASSIVES[id].name}
	return train_option(player, id)


## 플레이어가 지금 고를 수 있는 선택지 전체. 각 항목: {kind, id, name, desc, color, icon, level}
## 스킬 트리 잠금(레벨·먼저 찍을 칸)을 따른다: 자동 배분(봇·AI 동료)·보물 상자도 트리 규칙 안에서만
static func pool_for(player: Node2D, exclude := {}) -> Array:
	var out: Array = []
	var owned := {}
	for w: Weapon in player.weapons:
		owned[w.id] = w
	for id: String in WEAPONS:
		if exclude.has(id):
			continue
		var def: Dictionary = WEAPONS[id]
		var cls: Array = def.classes
		if not cls.is_empty() and not cls.has(player.class_id):
			continue
		var rq := node_req(player, "weapon", id)
		if not owned.has(id) and (spent_points(player) < int(rq[0]) or (str(rq[1]) != "" and not _has_node(player, str(rq[1])))):
			continue
		if owned.has(id):
			var w: Weapon = owned[id]
			if w.lv < Weapon.MAX_LEVEL:
				out.append({"kind": "weapon", "id": id, "name": def.name, "desc": w.next_desc_base(), "stats": stat_text(w),
					"color": "gold", "icon": def.icon, "level": w.lv + 1, "weight": 3.0})
		elif player.weapons.size() < MAX_WEAPONS:
			var tmp := make_weapon(id)
			tmp.setup(player, player.game)
			tmp.level = 0
			out.append({"kind": "weapon", "id": id, "name": def.name, "desc": tmp.next_desc_base(), "stats": stat_text(tmp),
				"color": "gold", "icon": def.icon, "level": 1, "weight": 4.0 if player.weapons.size() < 3 else 2.0})
	for id: String in PASSIVES:
		if exclude.has(id):
			continue
		var def: Dictionary = PASSIVES[id]
		var lv: int = player.passives.get(id, 0)
		var mx: int = def.get("max", PASSIVE_MAX)
		if lv >= mx:
			continue
		if lv == 0 and player.passives.size() >= MAX_PASSIVES:
			continue
		var prq := node_req(player, "passive", id)
		if lv == 0 and (spent_points(player) < int(prq[0]) or (str(prq[1]) != "" and not _has_node(player, str(prq[1])))):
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
## train: 단련 카드로 채울지 (레벨업 카드만. 보물 상자는 금화로 — 상자마다 단련이 쏟아지지 않게)
static func roll(player: Node2D, n: int, rng: RandomNumberGenerator, exclude := {}, train := true) -> Array:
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
	# 고를 카드가 모자라면 단련 카드부터 (서로 다른 것), 그다음 회복·금화
	var tids: Array = TRAIN.keys().filter(func(t: String) -> bool: return not exclude.has(t)) if train else []
	while picks.size() < n and not tids.is_empty():
		var t: String = tids.pop_at(rng.randi() % tids.size())
		picks.append(train_option(player, t))
	var fillers := [
		{"kind": "heal", "id": "heal", "name": Loc.t("회복"), "desc": Loc.t("체력 30% 회복"), "color": "cyan", "icon": ICON + "items/potion.png", "level": 0},
		{"kind": "gold", "id": "gold", "name": Loc.t("해골 금화"), "desc": Loc.t("금화 +25"), "color": "magenta", "icon": ICON + "items/coin.png", "level": 0},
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
		out.append({"icon": "", "name": Loc.t("궁극기 · ") + str(cd.ult_name), "level": 0, "max": 0,
			"desc": ClassTip.ULT_LINE.get(cd.get("ult", ""), ""), "stats": Loc.t("궁극기 게이지가 차면 Q / 오른쪽 클릭")})
	for w: Weapon in player.weapons:
		var def: Dictionary = WEAPONS.get(w.id, {})
		var tmp := make_weapon(w.id)
		tmp.setup(player, player.game)
		tmp.level = 0
		var desc: String = tmp.next_desc_base()
		var name: String = def.get("name", w.id)
		var icon: String = def.get("icon", "")
		if w.awakened and AWAKEN.has(w.id):
			name = Loc.f("%s (각성: %s)", [name, AWAKEN[w.id].name])
			desc += Loc.t("  각성: ") + str(AWAKEN[w.id].desc)
			icon = awaken_icon(w.id)
		var parts: PackedStringArray = []
		for st: Array in w.stats():
			parts.append("%s %s" % [st[0], _fmt_stat(float(st[1]), str(st[2]))])
		out.append({"icon": icon, "name": name, "level": w.lv, "bonus": w.bonus_level(), "max": Weapon.MAX_LEVEL,
			"desc": desc, "stats": " · ".join(parts)})
	for id: String in player.passives:
		var def: Dictionary = PASSIVES.get(id, {})
		var lv: int = player.passives[id]
		out.append({"icon": def.get("icon", ""), "name": def.get("name", id), "level": lv,
			"max": def.get("max", PASSIVE_MAX), "desc": Loc.t("레벨마다 ") + str(def.get("desc", "")), "stats": _passive_total(str(def.get("desc", "")), lv)})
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
	return Loc.t("지금 ") + desc.substr(0, m.get_start()) + m.get_string(1) + num + desc.substr(m.get_end())
