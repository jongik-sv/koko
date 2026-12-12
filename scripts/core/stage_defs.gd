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
		# 판은 3분 스테이지 10개 (Game.STAGE_LEN, Game.MAX_STAGE). 아래 초는 예전 5분 스테이지 초 (Game.PACE 로 줄여 흐른다). 엘리트·보스 시각은 Game.ELITES.
		# 아래 spawns 는 예전 20분 표: 1~4스테이지가 5분씩 따라가고, 5스테이지부터는 15~20분 구성 (Game._pick_kind).
		# [시작 초, 끝 초, 적 종류, 가중치]
		# 0~5분 그림자+박쥐, 5~10분 슬라임+해골, 10~15분 유령+가고일, 15~20분 암흑 기사 분대.
		# 구간 경계는 1분쯤 겹쳐 자연스럽게 바뀌게 한다. 어느 시각이든 후보가 하나는 있어야 한다 (박쥐가 끝까지).
		"spawns": [
			[0.0, 99999.0, "bat", 1.5],
			[0.0, 330.0, "shadow", 3.5],
			[90.0, 99999.0, "skel_archer", 0.5],
			[330.0, 99999.0, "shade_caster", 0.6],
			[200.0, 99999.0, "ember_shaman", 0.45], # 바닥 공격 원거리 (2026-12-08)
			[150.0, 660.0, "slime", 2.0],
			[240.0, 99999.0, "bloater", 0.5], # 죽으면 터진다 (2026-12-08)
			[150.0, 99999.0, "wolf", 0.6], # 빠르게 달려와 덮친다 (2026-12-09)
			[270.0, 690.0, "skeleton", 3.0],
			[570.0, 960.0, "ghost", 2.5],
			[690.0, 960.0, "gargoyle", 1.5],
			[870.0, 99999.0, "dark_knight", 1.5],
			[900.0, 99999.0, "knight_squad", 0.15],
			[900.0, 99999.0, "skeleton", 1.5],
			[900.0, 99999.0, "shadow", 2.0],
		],
		# 반 분마다 플레이어를 둘러싸는 무리 (Game._director)
		"ring_every": 60.0,
		"ring_kind": "bat",
	},
}
