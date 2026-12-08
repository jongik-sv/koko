class_name Meta
extends RefCounted
## 판 밖 성장 (기획서 '성장' 절): 직업 스킬트리 + 성소 트리.
## 데이터와 계산만 여기 둔다. 저장은 Save, 적용은 Player.set_meta_mods.
##
## 노드 효과(mods) 키:
##   might hp speed area haste magnet duration status crit armor  : 비율(0.1 = +10%) 또는 절대값(crit, armor)
##   amount minion ult_charge ult_time                              : 투사체 수, 하수인 수, 궁극기 충전·지속 비율
##   start:<무기>  dmg:<무기>  area:<무기>  amt:<무기>  cd:<무기>   : 시작 무기, 무기별 피해·범위·발 수·재사용 속도
##   cap = "blast:<속성>" | "storm:<속성>" | "freeze:<속성>"          : 궁극 노드 (궁극기 강화)

## 노드 비용 (갈래 안 순서대로). 갈래 하나 = 9포인트
const COST := [1, 1, 2, 2, 3]
## 2026-12-08 (사용자: "스킬 트리를 더 확대하자. 체력 또는 공격력에 영향을 주는 패시브 스킬까지 찍도록"):
## 직업마다 네 번째 갈래 '단련'(체력·피해 능력치, 궁극 없음)을 더하고 최대 레벨 20 → 30.
## 다 찍으려면 직업 갈래 셋(궁극 하나만이라 9+9+9-6=21) + 단련 9 = 30
const MAX_CLASS_LEVEL := 30

## 직업 -> 갈래 3개. 갈래: {id, name, color, nodes: [[이름, 설명, mods] x5]}. 노드 id = 갈래 id + 번호 (예: mage_fire_3)
const TREES := {
	"mage": [
		{"id": "mage_fire", "name": "화염", "color": Color(1.0, 0.55, 0.25), "nodes": [
			["불씨", "화염구 폭발 범위 +15%", {"area:fireball": 0.15}],
			["잔불", "화염구 피해 +20%", {"dmg:fireball": 0.2}],
			["연소", "상태이상 위력·지속 +15% (화상 전파도 강해짐)", {"status": 0.15}],
			["이중 화염구", "화염구를 들고 시작, 화염구 +1발", {"start:fireball": 1, "amt:fireball": 1}],
			["궁극 · 태양 낙하", "룬 폭주를 쓰면 주변에 거대한 화염 폭발", {"cap": "blast:fire", "ult_time": 0.2}],
		]},
		{"id": "mage_light", "name": "번개", "color": Color(1.0, 0.95, 0.45), "nodes": [
			["전도체", "연쇄 번개 튕김 +2", {"amt:chain_lightning": 2}],
			["과충전", "치명타 확률 +5%", {"crit": 0.05}],
			["폭풍의 눈", "비전 화살 +1발, 피해 +15%", {"amt:arcane_bolt": 1, "dmg:arcane_bolt": 0.15}],
			["정전기장", "뇌운을 들고 시작", {"start:thunder_cloud": 1}],
			["궁극 · 뇌운", "룬 폭주 동안 주변 적에게 낙뢰가 계속 떨어짐", {"cap": "storm:light", "ult_time": 0.2}],
		]},
		{"id": "mage_cold", "name": "서리", "color": Color(0.55, 0.85, 1.0), "nodes": [
			["한기", "서리 창 피해 +20%", {"dmg:frost_lance": 0.2}],
			["빙결", "상태이상 위력·지속 +15% (냉각이 더 빨리 빙결)", {"status": 0.15}],
			["얼음 갑옷", "받는 피해 -6%", {"armor": 0.06}],
			["산산조각", "서리 고리를 들고 시작", {"start:frost_ring": 1}],
			["궁극 · 영구 동토", "룬 폭주가 주변 적을 2초 얼림 (큰 적은 무력화 게이지)", {"cap": "freeze:cold", "ult_time": 0.2}],
		]},
		{"id": "mage_core", "name": "단련", "color": Color(0.92, 0.9, 0.98), "nodes": [
			["단단한 몸", "최대 체력 +6%", {"hp": 0.06}],
			["날 선 공격", "피해량 +6%", {"might": 0.06}],
			["강철 심장", "최대 체력 +10%", {"hp": 0.1}],
			["필살의 힘", "피해량 +10%", {"might": 0.1}],
			["영웅의 기백", "최대 체력 +8%, 피해량 +8%", {"hp": 0.08, "might": 0.08}],
		]},
	],
	"knight": [
		{"id": "knight_guard", "name": "수호", "color": Color(0.56, 0.7, 1.0), "nodes": [
			["단련", "최대 체력 +10%", {"hp": 0.1}],
			["두꺼운 갑주", "받는 피해 -5%", {"armor": 0.05}],
			["외침", "도발의 함성을 들고 시작", {"start:taunt_shout": 1}],
			["굳건함", "효과 지속시간 +15%", {"duration": 0.15}],
			["궁극 · 빛의 성채", "철의 성채를 쓰면 주변에 신성 폭발, 지속 +30%", {"cap": "blast:holy", "ult_time": 0.3}],
		]},
		{"id": "knight_thorn", "name": "반격", "color": Color(1.0, 0.55, 0.45), "nodes": [
			["가시", "가시 갑주를 들고 시작", {"start:thorn_mail": 1}],
			["넓은 휘두름", "사슬 닻 범위 +15%", {"area:chain_anchor": 0.15}],
			["무거운 닻", "사슬 닻 피해 +25%", {"dmg:chain_anchor": 0.25}],
			["분노", "피해량 +8%", {"might": 0.08}],
			["궁극 · 심판의 닻", "철의 성채 동안 주변 적에게 충격이 계속 떨어짐", {"cap": "storm:phys", "ult_time": 0.2}],
		]},
		{"id": "knight_rush", "name": "돌진", "color": Color(1.0, 0.79, 0.29), "nodes": [
			["행군", "이동 속도 +6%", {"speed": 0.06}],
			["돌격", "방패 돌진을 들고 시작", {"start:shield_rush": 1}],
			["연속 돌진", "방패 돌진 재사용 25% 빠르게", {"cd:shield_rush": 0.25}],
			["충각", "방패 돌진 피해 +30%", {"dmg:shield_rush": 0.3}],
			["궁극 · 돌격 명령", "궁극기 충전 +25%, 성채가 주변 적을 2초 얼어붙게 함", {"cap": "freeze:phys", "ult_charge": 0.25}],
		]},
		{"id": "knight_core", "name": "단련", "color": Color(0.92, 0.9, 0.98), "nodes": [
			["단단한 몸", "최대 체력 +6%", {"hp": 0.06}],
			["날 선 공격", "피해량 +6%", {"might": 0.06}],
			["강철 심장", "최대 체력 +10%", {"hp": 0.1}],
			["필살의 힘", "피해량 +10%", {"might": 0.1}],
			["영웅의 기백", "최대 체력 +8%, 피해량 +8%", {"hp": 0.08, "might": 0.08}],
		]},
	],
	"hunter": [
		{"id": "hunter_exec", "name": "처형", "color": Color(1.0, 0.31, 0.72), "nodes": [
			["급소", "치명타 확률 +4%", {"crit": 0.04}],
			["표식", "죽음의 표식을 들고 시작", {"start:death_mark": 1}],
			["사냥 본능", "피해량 +8%", {"might": 0.08}],
			["필살", "치명타 확률 +6%", {"crit": 0.06}],
			["궁극 · 피의 처형", "처형의 춤을 쓰면 주변에 칼날 폭발", {"cap": "blast:blade", "ult_charge": 0.15}],
		]},
		{"id": "hunter_blade", "name": "칼날", "color": Color(1.0, 0.75, 0.75), "nodes": [
			["날 세우기", "귀환 칼날 피해 +20%", {"dmg:return_blade": 0.2}],
			["칼날 꺼내기", "귀환 칼날을 들고 시작", {"start:return_blade": 1}],
			["쌍칼", "귀환 칼날 +1개", {"amt:return_blade": 1}],
			["큰 낫", "회전 낫 범위 +15%", {"area:spin_scythe": 0.15}],
			["궁극 · 칼날 폭풍", "처형의 춤 동안과 뒤에 주변 적에게 칼날이 계속 떨어짐, 지속 +60%", {"cap": "storm:blade", "ult_time": 0.6}],
		]},
		{"id": "hunter_clone", "name": "분신", "color": Color(0.8, 0.5, 1.0), "nodes": [
			["잔상", "효과 지속시간 +10%", {"duration": 0.1}],
			["분신술", "그림자 분신을 들고 시작", {"start:shadow_clones": 1}],
			["세 번째 그림자", "그림자 분신 +1", {"amt:shadow_clones": 1}],
			["그림자 칼", "그림자 분신 피해 +25%", {"dmg:shadow_clones": 0.25}],
			["궁극 · 그림자 군무", "궁극기 충전 +30%, 처형의 춤이 주변 적을 2초 묶음", {"cap": "freeze:dark", "ult_charge": 0.3}],
		]},
		{"id": "hunter_core", "name": "단련", "color": Color(0.92, 0.9, 0.98), "nodes": [
			["단단한 몸", "최대 체력 +6%", {"hp": 0.06}],
			["날 선 공격", "피해량 +6%", {"might": 0.06}],
			["강철 심장", "최대 체력 +10%", {"hp": 0.1}],
			["필살의 힘", "피해량 +10%", {"might": 0.1}],
			["영웅의 기백", "최대 체력 +8%, 피해량 +8%", {"hp": 0.08, "might": 0.08}],
		]},
	],
	"bell": [
		{"id": "bell_battle", "name": "전투", "color": Color(1.0, 0.79, 0.29), "nodes": [
			["큰 종", "전투의 종 피해 +20%", {"dmg:battle_bell": 0.2}],
			["울림 범위", "전투의 종 범위 +15%", {"area:battle_bell": 0.15}],
			["전투 찬송", "피해량 +8%", {"might": 0.08}],
			["빠른 타종", "전투의 종 재사용 20% 빠르게", {"cd:battle_bell": 0.2}],
			["궁극 · 천둥 종", "종말의 종소리를 쓰면 주변에 거대한 충격파, 종 1번 더", {"cap": "blast:phys", "ult_time": 0.2}],
		]},
		{"id": "bell_hymn", "name": "찬가", "color": Color(0.49, 1.0, 0.77), "nodes": [
			["가벼운 발", "이동 속도 +6%", {"speed": 0.06}],
			["끌어당김", "보석 흡수 범위 +30%", {"magnet": 0.3}],
			["찬가", "질주의 찬가를 들고 시작", {"start:swift_hymn": 1}],
			["긴 여운", "효과 지속시간 +15%", {"duration": 0.15}],
			["궁극 · 끝없는 찬가", "종말의 종소리가 3번 더 울리고 그동안 빛이 떨어짐, 궁극기 충전 +25%", {"cap": "storm:holy", "ult_time": 0.6, "ult_charge": 0.25}],
		]},
		{"id": "bell_curse", "name": "저주", "color": Color(0.8, 0.5, 1.0), "nodes": [
			["저주의 종", "약화의 종을 들고 시작", {"start:curse_bell": 1}],
			["깊은 저주", "상태이상 위력·지속 +20%", {"status": 0.2}],
			["넓은 저주", "약화의 종 범위 +20%", {"area:curse_bell": 0.2}],
			["저주의 무게", "약화의 종 피해 +30%", {"dmg:curse_bell": 0.3}],
			["궁극 · 파멸의 종", "종말의 종소리를 쓰면 주변 적을 2초 묶음, 종 1번 더", {"cap": "freeze:dark", "ult_time": 0.2}],
		]},
		{"id": "bell_core", "name": "단련", "color": Color(0.92, 0.9, 0.98), "nodes": [
			["단단한 몸", "최대 체력 +6%", {"hp": 0.06}],
			["날 선 공격", "피해량 +6%", {"might": 0.06}],
			["강철 심장", "최대 체력 +10%", {"hp": 0.1}],
			["필살의 힘", "피해량 +10%", {"might": 0.1}],
			["영웅의 기백", "최대 체력 +8%, 피해량 +8%", {"hp": 0.08, "might": 0.08}],
		]},
	],
	"priest": [
		{"id": "priest_heal", "name": "치유", "color": Color(0.49, 1.0, 0.77), "nodes": [
			["강인한 믿음", "최대 체력 +10%", {"hp": 0.1}],
			["넓은 고동", "치유의 고동 범위 +15%", {"area:heal_pulse": 0.15}],
			["생명의 사슬", "생명의 사슬을 들고 시작", {"start:life_chain": 1}],
			["빠른 고동", "치유의 고동 재사용 20% 빠르게", {"cd:heal_pulse": 0.2}],
			["궁극 · 생명의 성가", "광휘 강림 지속 +50%, 궁극기 충전 +25%", {"cap": "blast:holy", "ult_time": 0.5, "ult_charge": 0.25}],
		]},
		{"id": "priest_ward", "name": "방벽", "color": Color(1.0, 0.85, 0.5), "nodes": [
			["가호", "받는 피해 -4%", {"armor": 0.04}],
			["빛의 방벽", "빛의 방벽을 들고 시작", {"start:light_barrier": 1}],
			["오랜 가호", "효과 지속시간 +15%", {"duration": 0.15}],
			["정화", "정화를 들고 시작", {"start:purify": 1}],
			["궁극 · 빛의 요새", "광휘 강림이 주변 적을 2초 눈멀게 해 묶음", {"cap": "freeze:holy", "ult_time": 0.2}],
		]},
		{"id": "priest_judge", "name": "심판", "color": Color(1.0, 0.95, 0.6), "nodes": [
			["빛의 매", "치유의 고동 피해 +25%", {"dmg:heal_pulse": 0.25}],
			["신성 낙인", "상태이상 위력·지속 +20%", {"status": 0.2}],
			["심판관", "피해량 +8%", {"might": 0.08}],
			["성광", "성광 원반을 들고 시작", {"start:holy_disc": 1}],
			["궁극 · 심판의 빛", "광휘 강림 동안 주변 적에게 빛기둥이 더 떨어짐", {"cap": "storm:holy", "ult_time": 0.3}],
		]},
		{"id": "priest_core", "name": "단련", "color": Color(0.92, 0.9, 0.98), "nodes": [
			["단단한 몸", "최대 체력 +6%", {"hp": 0.06}],
			["날 선 공격", "피해량 +6%", {"might": 0.06}],
			["강철 심장", "최대 체력 +10%", {"hp": 0.1}],
			["필살의 힘", "피해량 +10%", {"might": 0.1}],
			["영웅의 기백", "최대 체력 +8%, 피해량 +8%", {"hp": 0.08, "might": 0.08}],
		]},
	],
	"necro": [
		{"id": "necro_legion", "name": "군단", "color": Color(0.62, 1.0, 0.35), "nodes": [
			["부름", "하수인 최대 수 +1", {"minion": 1}],
			["질긴 뼈", "효과 지속시간 +15%", {"duration": 0.15}],
			["군단장", "하수인 최대 수 +1", {"minion": 1}],
			["빠른 소환", "망자 일으키기 재사용 20% 빠르게", {"cd:raise_dead": 0.2}],
			["궁극 · 망자의 행진", "망자의 군단 지속 +50%, 궁극기 충전 +25%", {"cap": "freeze:dark", "ult_time": 0.5, "ult_charge": 0.25}],
		]},
		{"id": "necro_bone", "name": "뼈", "color": Color(0.9, 0.9, 0.8), "nodes": [
			["뼈 창", "뼈 창을 들고 시작", {"start:bone_spear": 1}],
			["날카로운 뼈", "뼈 창 피해 +20%", {"dmg:bone_spear": 0.2}],
			["뼈 다발", "뼈 창 +1개", {"amt:bone_spear": 1}],
			["골절", "치명타 확률 +5%", {"crit": 0.05}],
			["궁극 · 뼈의 폭풍", "망자의 군단 동안 주변 적에게 뼈가 계속 떨어짐", {"cap": "storm:phys", "ult_time": 0.2}],
		]},
		{"id": "necro_plague", "name": "역병", "color": Color(0.55, 1.0, 0.4), "nodes": [
			["장막", "죽음의 장막을 들고 시작", {"start:death_shroud": 1}],
			["독한 역병", "상태이상 위력·지속 +20%", {"status": 0.2}],
			["넓은 장막", "죽음의 장막 범위 +20%", {"area:death_shroud": 0.2}],
			["시체 폭발", "시체 폭발을 들고 시작", {"start:corpse_blast": 1}],
			["궁극 · 역병 폭발", "망자의 군단을 부르면 주변에 독 폭발", {"cap": "blast:poison", "ult_time": 0.2}],
		]},
		{"id": "necro_core", "name": "단련", "color": Color(0.92, 0.9, 0.98), "nodes": [
			["단단한 몸", "최대 체력 +6%", {"hp": 0.06}],
			["날 선 공격", "피해량 +6%", {"might": 0.06}],
			["강철 심장", "최대 체력 +10%", {"hp": 0.1}],
			["필살의 힘", "피해량 +10%", {"might": 0.1}],
			["영웅의 기백", "최대 체력 +8%, 피해량 +8%", {"hp": 0.08, "might": 0.08}],
		]},
	],
}

## 성소 트리 (모든 직업 공용, 해골 금화로 산다). 체력·피해는 각 +25% 상한 (기획서 협동 균형 규칙)
const SANCT := [
	{"id": "s_hp", "name": "생명의 제단", "desc": "최대 체력 +5%", "max": 5, "cost": 60, "mods": {"hp": 0.05}},
	{"id": "s_might", "name": "힘의 제단", "desc": "피해량 +5%", "max": 5, "cost": 60, "mods": {"might": 0.05}},
	{"id": "s_gold", "name": "탐욕의 제단", "desc": "판이 끝날 때 받는 해골 금화 +10%", "max": 5, "cost": 50, "mods": {}},
	{"id": "s_reroll", "name": "운명의 주사위", "desc": "판마다 레벨업 카드 다시 뽑기 +1번", "max": 3, "cost": 150, "mods": {"reroll": 1}},
	{"id": "s_banish", "name": "망각의 촛불", "desc": "판마다 카드 지우기 +1번 (지운 카드는 그 판에 다시 안 나옴)", "max": 3, "cost": 150, "mods": {"banish": 1}},
	{"id": "s_pick", "name": "준비된 출발", "desc": "판을 시작할 때 레벨업 카드를 한 번 더 고름", "max": 1, "cost": 400, "mods": {"start_pick": 1}},
	{"id": "s_revive", "name": "두 번째 숨", "desc": "판마다 한 번, 쓰러지면 10초 뒤 체력 50%로 일어남", "max": 1, "cost": 600, "mods": {"revive": 1}},
]


## 궁극 노드인가 (갈래의 다섯 번째라도 '단련'처럼 cap 이 없으면 궁극이 아니다)
static func is_cap(branch: Dictionary, i: int) -> bool:
	return i >= 0 and i < branch.nodes.size() and (branch.nodes[i][2] as Dictionary).has("cap")


static func node_id(branch_id: String, i: int) -> String:
	return "%s_%d" % [branch_id, i]


static func sanct_def(id: String) -> Dictionary:
	for s: Dictionary in SANCT:
		if s.id == id:
			return s
	return {}


## 다음 등급 가격 (등급이 오를수록 비싸진다)
static func sanct_cost(id: String, rank: int) -> int:
	var d := sanct_def(id)
	return int(d.get("cost", 0)) * (rank + 1)


## 직업 레벨 lv -> lv+1 에 필요한 숙련 경험치
static func class_xp_need(lv: int) -> int:
	return 120 + 40 * lv


## 직업 레벨 = 쓸 수 있는 포인트
static func class_points(lv: int) -> int:
	return clampi(lv, 0, MAX_CLASS_LEVEL)


## 노드 id -> [갈래 dict, 번호]. 없으면 []
static func find_node(cls: String, nid: String) -> Array:
	for b: Dictionary in TREES.get(cls, []):
		for i in 5:
			if node_id(b.id, i) == nid:
				return [b, i]
	return []


static func spent(cls: String, nodes: Array) -> int:
	var s := 0
	for nid: String in nodes:
		var f := find_node(cls, nid)
		if not f.is_empty():
			s += COST[f[1]]
	return s


## 노드 목록이 규칙에 맞는지 (앞 노드부터, 포인트 안, 궁극 노드 하나). 참가자가 보낸 값 검사용
static func valid_nodes(cls: String, nodes: Array, points := MAX_CLASS_LEVEL) -> bool:
	var caps := 0
	for nid in nodes:
		if not nid is String:
			return false
		var f := find_node(cls, nid)
		if f.is_empty():
			return false
		var i: int = f[1]
		if i > 0 and not nodes.has(node_id(f[0].id, i - 1)):
			return false
		if is_cap(f[0], i):
			caps += 1
	return caps <= 1 and spent(cls, nodes) <= points


static func valid_sanct(sanct: Dictionary) -> bool:
	for id in sanct:
		var d := sanct_def(str(id))
		if d.is_empty() or not (sanct[id] is int or sanct[id] is float) or int(sanct[id]) < 0 or int(sanct[id]) > int(d.max):
			return false
	return true


## 판에 들고 가는 것: {"nodes": [...], "sanct": {id: 등급}} -> 합친 mods
static func mods_for(cls: String, loadout: Dictionary) -> Dictionary:
	var m := {}
	for nid: String in loadout.get("nodes", []):
		var f := find_node(cls, nid)
		if f.is_empty():
			continue
		_add(m, f[0].nodes[f[1]][2], 1)
	var sanct: Dictionary = loadout.get("sanct", {})
	for id in sanct:
		_add(m, sanct_def(str(id)).get("mods", {}), int(sanct[id]))
	return m


static func _add(m: Dictionary, mods: Dictionary, times: int) -> void:
	if times <= 0:
		return
	for k: String in mods:
		var v: Variant = mods[k]
		if v is String:
			m[k] = v
		else:
			m[k] = float(m.get(k, 0.0)) + float(v) * times


## 시험용 --meta=max: 갈래 1·2를 다 채우고 갈래 3 두 칸, 성소 전부 최대
static func max_loadout(cls: String, cap_branch := 0) -> Dictionary:
	var nodes: Array = []
	var br: Array = TREES.get(cls, [])
	for b in 2:
		for i in 5:
			if i == 4 and b != cap_branch:
				continue # 궁극 노드는 하나만
			nodes.append(node_id(br[b].id, i))
	nodes.append(node_id(br[2].id, 0))
	var sanct := {}
	for s: Dictionary in SANCT:
		sanct[s.id] = s.max
	return {"nodes": nodes, "sanct": sanct}


## 판 보상: [해골 금화, 숙련 경험치]. 진 판도 생존 시간에 비례, 이기면 1.5배
static func rewards(time: float, kills: int, gold: int, win: bool, gold_rank: int) -> Array:
	var w := 1.5 if win else 1.0
	var coins := int(round((gold + time / 10.0) * w * (1.0 + 0.1 * gold_rank)))
	var xp := int(round((time / 2.0 + kills / 30.0) * w))
	return [coins, xp]
