class_name StageDefs
extends RefCounted
## 맵(스테이지) 정의. 맵 하나 = 바닥 타일 + 시간대별 적 구성 + 엘리트/보스 + 장식.
## 새 맵은 여기에 항목 하나를 더하고 바닥 이미지를 assets/sprites/ 에 넣으면 된다.
## M2 에서 data/stages/*.tres Resource 로 옮기고, 장식(기둥, 묘비, 횃불)과 장애물을 붙인다.

const PROP := "res://assets/sprites/props/"
const STAGES := {
	"ruins": {
		"name": "저주받은 폐허",
		"floor": "res://assets/sprites/floor_placeholder.png",
		"floor_alt": "res://assets/sprites/floor_ruins.png", # 있으면 이쪽을 쓴다
		"floor_tint": Color(0.5, 0.48, 0.62),
		# 맵 장식 (art/3. 폐허 맵 장식). 크기는 그림 자체에 맞춰 두어 scale 1.
		"prop_density": 0.16,
		"props": [
			{"tex": PROP + "pillar_broken.png", "weight": 1.2},
			{"tex": PROP + "pillar_rune.png", "weight": 0.6},
			{"tex": PROP + "graves.png", "weight": 1.2},
			{"tex": PROP + "skull_pile.png", "weight": 1.6},
			{"tex": PROP + "dead_bush.png", "weight": 1.4},
			{"tex": PROP + "mushrooms.png", "weight": 1.4},
			{"tex": PROP + "brazier.png", "weight": 0.5},
			# art/.../10. 폐허 맵 장식 5종 다시 (tools/art/slice_props10.py)
			{"tex": PROP + "gravestone.png", "weight": 1.0},
			{"tex": PROP + "statue_head.png", "weight": 0.6},
			{"tex": PROP + "rubble.png", "weight": 1.2},
			{"tex": PROP + "obelisk.png", "weight": 0.5},
			{"tex": PROP + "root_block.png", "weight": 0.8},
		],
		# 20:00 에 최종 보스. 쓰러뜨리면 승리, fail_at 까지 못 잡으면 패배.
		"fail_at": 1500.0,
		# [시작 초, 끝 초, 적 종류, 가중치]
		# 0~5분 그림자+박쥐, 5~10분 슬라임+해골, 10~15분 유령+가고일, 15~20분 암흑 기사 분대.
		# 구간 경계는 1분쯤 겹쳐 자연스럽게 바뀌게 한다. 어느 시각이든 후보가 하나는 있어야 한다 (박쥐가 끝까지).
		"spawns": [
			[0.0, 99999.0, "bat", 1.5],
			[0.0, 330.0, "shadow", 3.5],
			[150.0, 660.0, "slime", 2.0],
			[270.0, 690.0, "skeleton", 3.0],
			[570.0, 960.0, "ghost", 2.5],
			[690.0, 960.0, "gargoyle", 1.5],
			[870.0, 99999.0, "dark_knight", 1.5],
			[900.0, 99999.0, "knight_squad", 0.15],
			[900.0, 99999.0, "skeleton", 1.5],
			[900.0, 99999.0, "shadow", 2.0],
		],
		# 1분마다 플레이어를 둘러싸는 무리
		"ring_every": 60.0,
		"ring_kind": "bat",
		# 시간 이벤트: t 초에 kind 를 count 마리 (dist: 화면 둘레 대비 거리). 시간 순서로 정렬해 둘 것.
		# chest 미니 엘리트는 처치하면 보물 상자를 떨군다.
		"events": [
			# 중간보스: 약 1분 30초마다 (사용자 요청으로 더 자주)
			{"t": 150.0, "kind": "skeleton_brute", "toast": "거대 해골이 나타났습니다!"},
			{"t": 240.0, "kind": "gargoyle_alpha", "toast": "가고일 우두머리가 내려옵니다!"},
			{"t": 330.0, "kind": "skeleton_brute", "count": 2, "toast": "거대 해골 둘이 다가옵니다!"},
			{"t": 420.0, "kind": "gargoyle_alpha", "toast": "가고일 우두머리가 내려옵니다!"},
			{"t": 510.0, "kind": "skeleton_brute", "count": 2, "toast": "거대 해골 둘이 다가옵니다!"},
			{"t": 600.0, "kind": "knight_elite", "toast": "암흑 기사 대장이 나타났습니다!"},
			{"t": 720.0, "kind": "gargoyle_alpha", "count": 2, "toast": "가고일 우두머리 둘이 내려옵니다!"},
			{"t": 810.0, "kind": "skeleton_brute", "count": 2, "toast": "거대 해골들이 깨어났습니다!"},
			{"t": 900.0, "kind": "knight_elite", "toast": "암흑 기사 대장이 다시 나타났습니다!"},
			{"t": 990.0, "kind": "gargoyle_alpha", "count": 2, "toast": "가고일 우두머리 둘이 내려옵니다!"},
			{"t": 1080.0, "kind": "skeleton_brute", "count": 3, "toast": "거대 해골 무리가 깨어났습니다!"},
			{"t": 1140.0, "kind": "gargoyle_alpha", "count": 2, "toast": "가고일 우두머리들이 마지막으로 덮칩니다!"},
			{"t": 1200.0, "kind": "boss_treant", "dist": 0.6, "toast": "타락한 고목 골렘이 깨어났습니다!"},
		],
	},
}
