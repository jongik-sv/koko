class_name Grounds
extends RefCounted
## 사냥터 (2026-12-12 사용자: "사냥터 자체를 다르게 하는게 낫겠네 … 사냥터를 고르는 화면이 있어야겠어",
## "사냥터 고르는 화면 추가하고 더 고레벨 사냥터는 자물쇠로 채워놔").
## 사냥터 하나 = 스테이지·난이도 사다리 한 벌. 지금은 저주받은 폐허(쉬움~매우 어려움 1~10, 적정 Lv 1~115) 하나만 열려 있고,
## 그 위 사냥터는 자물쇠로 자리만 잡아 둔다 (ready = false: 레벨이 되어도 '준비 중').
## 그림: assets/sprites/grounds/<id>.png (384×216, art/이미지 프롬프트 (M15 사냥터)). 없으면 바닥 타일을 물들여 대신 깐다.
##   id      : 저장·그림 이름
##   name    : 사냥터 이름
##   lv      : 적정 레벨 글 (카드에 보임)
##   req     : 들어가는 데 필요한 캐릭터 레벨
##   ready   : 만들어졌는지 (false 면 늘 잠김)
##   note    : 한 줄 설명
##   tint    : 그림이 없을 때 바닥 타일에 입힐 색

const ART := "res://assets/sprites/grounds/"
const LIST := [
	{"id": "ruins", "name": "저주받은 폐허", "lv": "Lv 1~115", "req": 1, "ready": true,
		"note": "쉬움 · 보통 · 어려움 · 매우 어려움 1~10스테이지", "tint": Color(0.55, 0.5, 0.7)},
	{"id": "ashlands", "name": "잿빛 황무지", "lv": "Lv 120~", "req": 120, "ready": false,
		"note": "재가 비처럼 내리는 불탄 들판", "tint": Color(0.75, 0.45, 0.3)},
	{"id": "frost_abyss", "name": "얼어붙은 심연", "lv": "Lv 135~", "req": 135, "ready": false,
		"note": "얼음 속에 잠든 옛 군대", "tint": Color(0.4, 0.65, 0.9)},
	{"id": "burning_spire", "name": "불타는 첨탑", "lv": "Lv 150~", "req": 150, "ready": false,
		"note": "하늘까지 솟은 용암 탑", "tint": Color(0.95, 0.4, 0.2)},
	{"id": "void_rim", "name": "공허의 경계", "lv": "Lv 170~", "req": 170, "ready": false,
		"note": "세상이 끝나는 곳", "tint": Color(0.6, 0.35, 0.9)},
	{"id": "primal_sea", "name": "태초의 바다", "lv": "Lv 190~", "req": 190, "ready": false,
		"note": "초월 장비가 잠든 바다", "tint": Color(0.3, 0.85, 0.8)},
]


static func get_def(id: String) -> Dictionary:
	for g: Dictionary in LIST:
		if g.id == id:
			return g
	return LIST[0]


## 들어갈 수 있는지와 까닭 ("" = 들어갈 수 있음)
static func lock_reason(g: Dictionary, lv: int) -> String:
	if not bool(g.ready):
		return Loc.f("%s: 준비 중입니다 (Lv %d 부터 열 예정)", [Loc.t(str(g.name)), int(g.req)])
	if lv < int(g.req):
		return Loc.f("%s: 캐릭터 Lv %d 필요 (지금 Lv %d)", [Loc.t(str(g.name)), int(g.req), lv])
	return ""


static func art(g: Dictionary) -> Texture2D:
	var p: String = ART + str(g.id) + ".png"
	return load(p) if ResourceLoader.exists(p) else null
