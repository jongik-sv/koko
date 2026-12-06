extends Node
## 저장 (autoload Save). user://koko_save.json 에 해골 금화, 직업 숙련, 스킬트리, 성소 등급을 둔다.
## 시험 실행(--autoplay, --smoke, --meta=, 화면 없는 실행)은 진짜 저장을 읽지도 쓰지도 않는다.
##   --meta=none : 성장 없이 (기본)   --meta=max : 모두 채운 상태로 시험

const PATH := "user://koko_save.json"
const VERSION := 1

var disabled := false
var test_meta := "none"
var data := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a in ["--autoplay", "--smoke"]:
			disabled = true
		elif a.begins_with("--meta="):
			disabled = true
			test_meta = a.get_slice("=", 1)
	if DisplayServer.get_name() == "headless":
		disabled = true
	_load()


func _blank() -> Dictionary:
	return {"version": VERSION, "coins": 0, "classes": {}, "sanct": {}, "last_class": "mage",
		"stats": {"runs": 0, "wins": 0, "best_time": 0.0}}


func _load() -> void:
	data = _blank()
	if disabled or not FileAccess.file_exists(PATH):
		return
	var f := FileAccess.open(PATH, FileAccess.READ)
	if f == null:
		return
	var v: Variant = JSON.parse_string(f.get_as_text())
	if v is Dictionary:
		for k in v:
			data[k] = v[k]
	data.version = VERSION
	# JSON 은 숫자를 실수로 읽으므로 정수로 되돌린다
	data.coins = int(data.coins)
	for id in data.sanct:
		data.sanct[id] = int(data.sanct[id])
	for cls in data.classes:
		var c: Dictionary = data.classes[cls]
		c.xp = int(c.get("xp", 0))
		c.level = int(c.get("level", 1))
		c.nodes = Array(c.get("nodes", []))


func save() -> void:
	if disabled:
		return
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f == null:
		push_warning("저장 실패: %s" % FileAccess.get_open_error())
		return
	f.store_string(JSON.stringify(data, "\t"))
	f.close()


# ---------------------------------------------------------------- 직업 숙련과 스킬트리

func cls(id: String) -> Dictionary:
	if not data.classes.has(id):
		data.classes[id] = {"xp": 0, "level": 1, "nodes": []}
	return data.classes[id]


func points_left(id: String) -> int:
	var c := cls(id)
	return Meta.class_points(c.level) - Meta.spent(id, c.nodes)


## 노드 배우기. 궁극 노드는 하나만: 다른 궁극 노드가 있으면 그것을 내려놓고 바꾼다.
func learn(id: String, nid: String) -> String:
	var c := cls(id)
	var f := Meta.find_node(id, nid)
	if f.is_empty() or c.nodes.has(nid):
		return ""
	var i: int = f[1]
	if i > 0 and not c.nodes.has(Meta.node_id(f[0].id, i - 1)):
		return "앞 노드를 먼저 배우세요"
	var old_cap := ""
	if i == 4:
		for n: String in c.nodes:
			var g := Meta.find_node(id, n)
			if not g.is_empty() and g[1] == 4:
				old_cap = n
	var refund: int = Meta.COST[4] if old_cap != "" else 0
	if points_left(id) + refund < Meta.COST[i]:
		return "포인트가 모자랍니다 (직업 레벨을 올리세요)"
	if old_cap != "":
		c.nodes.erase(old_cap)
	c.nodes.append(nid)
	save()
	return "궁극 노드를 바꿨습니다" if old_cap != "" else "배웠습니다"


## 갈래 뒤쪽 노드부터만 내려놓을 수 있다 (앞 노드가 빠지면 규칙이 깨지므로)
func unlearn(id: String, nid: String) -> bool:
	var c := cls(id)
	var f := Meta.find_node(id, nid)
	if f.is_empty() or not c.nodes.has(nid):
		return false
	if f[1] < 4 and c.nodes.has(Meta.node_id(f[0].id, f[1] + 1)):
		return false
	c.nodes.erase(nid)
	save()
	return true


func reset_tree(id: String) -> void:
	cls(id).nodes = []
	save()


# ---------------------------------------------------------------- 성소

func sanct_rank(id: String) -> int:
	return int(data.sanct.get(id, 0))


func buy_sanct(id: String) -> String:
	var d := Meta.sanct_def(id)
	if d.is_empty():
		return ""
	var r := sanct_rank(id)
	if r >= int(d.max):
		return "최대 등급입니다"
	var cost := Meta.sanct_cost(id, r)
	if data.coins < cost:
		return "해골 금화가 모자랍니다"
	data.coins -= cost
	data.sanct[id] = r + 1
	save()
	return "%s %d등급" % [d.name, r + 1]


# ---------------------------------------------------------------- 판에 들고 가기 / 보상

## 이 직업으로 판에 들고 갈 것 (협동에서는 방장에게 보낸다)
func loadout(id: String) -> Dictionary:
	if test_meta.begins_with("max"):
		return Meta.max_loadout(id, 1 if test_meta == "max1" else 0)
	if disabled:
		return {"nodes": [], "sanct": {}}
	return {"nodes": cls(id).nodes.duplicate(), "sanct": data.sanct.duplicate()}


## 판이 끝났을 때 한 번. 돌려주는 값: 결과 화면에 붙일 한 줄
func grant(id: String, time: float, kills: int, gold: int, win: bool) -> String:
	var r := Meta.rewards(time, kills, gold, win, sanct_rank("s_gold"))
	if disabled:
		print("[meta] reward (test, not saved) class=%s coins=%d xp=%d" % [id, r[0], r[1]])
		return ""
	data.coins += r[0]
	var c := cls(id)
	var lv0: int = c.level
	c.xp += r[1]
	while c.level < Meta.MAX_CLASS_LEVEL and c.xp >= Meta.class_xp_need(c.level):
		c.xp -= Meta.class_xp_need(c.level)
		c.level += 1
	data.stats.runs = int(data.stats.runs) + 1
	if win:
		data.stats.wins = int(data.stats.wins) + 1
	data.stats.best_time = maxf(float(data.stats.best_time), time)
	data.last_class = id
	save()
	var name: String = ClassDefs.DEFS[id].name
	var line := "해골 금화 +%d (보유 %d)   %s 숙련 +%d" % [r[0], data.coins, name, r[1]]
	if c.level > lv0:
		line += "   직업 레벨 %d → %d! 메뉴의 '성장'에서 스킬트리를 올리세요" % [lv0, c.level]
	return line
