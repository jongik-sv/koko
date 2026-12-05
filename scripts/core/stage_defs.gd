class_name StageDefs
extends RefCounted
## 맵(스테이지) 정의. 맵 하나 = 바닥 타일 + 시간대별 적 구성 + 엘리트/보스 + 장식.
## 새 맵은 여기에 항목 하나를 더하고 바닥 이미지를 assets/sprites/ 에 넣으면 된다.
## M2 에서 data/stages/*.tres Resource 로 옮기고, 장식(기둥, 묘비, 횃불)과 장애물을 붙인다.

const STAGES := {
	"ruins": {
		"name": "저주받은 폐허",
		"floor": "res://assets/sprites/floor_placeholder.png",
		"floor_alt": "res://assets/sprites/floor_ruins.png", # 있으면 이쪽을 쓴다
		"floor_tint": Color(0.5, 0.48, 0.62),
		"length": 1200.0,
		# [시작 초, 끝 초, 적 종류, 가중치]
		"spawns": [
			[0.0, 99999.0, "bat", 3.0],
			[75.0, 99999.0, "slime", 2.0],
			[210.0, 99999.0, "skeleton", 3.0],
			[480.0, 99999.0, "bat", 2.0],
		],
		# 1분마다 플레이어를 둘러싸는 무리
		"ring_every": 60.0,
		"ring_kind": "bat",
		"elite_at": 600.0,
		"elite": "knight_elite",
	},
}
