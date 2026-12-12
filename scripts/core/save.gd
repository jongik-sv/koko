extends Node
## 저장 (autoload Save). user://koko_save.json 에 해골 금화, 직업 숙련, 스킬트리, 성소 등급, 가방(장비)을 둔다.
## 시험 실행(--autoplay, --smoke, --meta=, 화면 없는 실행)은 진짜 저장을 읽지도 쓰지도 않는다.
##   --meta=none : 성장 없이 (기본)   --meta=max : 모두 채운 상태로 시험
##   --save-test=<경로> : 시험이어도 이 파일로 진짜처럼 읽고 쓴다 (저장 시험용)

const PATH := "user://koko_save.json"
const VERSION := 1

var disabled := false
var read_only := false
var path := PATH
var test_meta := "none"
var data := {}
## 마지막 grant 로 받은 [해골 금화, 직업 숙련] (판 전체 합계를 보여 주려고 game 이 더한다)
var last_grant := [0, 0]


func _ready() -> void:
	# 웹: 정수 배율이면 브라우저 창이 1280x720 보다 조금만 작아도 1배로 떨어져 화면이 작아진다.
	# 웹에서는 창 크기에 맞춰 소수 배율로 꽉 채운다 (데스크톱·휴대폰은 또렷한 정수 배율 그대로)
	if OS.has_feature("web"):
		get_tree().root.content_scale_stretch = Window.CONTENT_SCALE_STRETCH_FRACTIONAL
	for a in OS.get_cmdline_user_args():
		if a in ["--autoplay", "--smoke"]:
			disabled = true
		elif a.begins_with("--meta="):
			disabled = true
			test_meta = a.get_slice("=", 1)
	if DisplayServer.get_name() == "headless":
		disabled = true
	for a in OS.get_cmdline_user_args():
		if a == "--nosave":
			read_only = true # 시험: 진짜 저장을 읽기만 하고 쓰지 않는다
		elif a.begins_with("--save-test="):
			path = a.get_slice("=", 1)
			disabled = false
			test_meta = "none"
	_load()
	Loc.apply(str(data.get("lang", "")))


## 언어를 바꾸고 저장한다 (부르는 쪽이 화면을 다시 불러온다)
func _exit_tree() -> void:
	Loc.shutdown()


func set_lang(l: String) -> void:
	data["lang"] = l
	save()
	Loc.apply(l)


func _blank() -> Dictionary:
	return {"version": VERSION, "coins": 0, "classes": {}, "sanct": {}, "last_class": "mage",
		"stats": {"runs": 0, "wins": 0, "best_time": 0.0},
		"bag": [], "equipped": {}, "stock": [], "stock_rerolls": 0, "mail": []}


func _load() -> void:
	data = _blank()
	if disabled or not FileAccess.file_exists(path):
		return
	var f := FileAccess.open(path, FileAccess.READ)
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
	_merge_trees()
	_drop_old_altars()
	data.erase("presets") # 시작 스킬 지정은 없앴다 (2026-12-10)
	# 장비는 기반+등급에서 다시 만든다 (JSON 숫자 흐트러짐 막기)
	var bag: Array = []
	for it: Variant in Array(data.get("bag", [])):
		var r := Equipment.rebuild(it)
		if not r.is_empty():
			bag.append(r)
	data.bag = bag
	var mail: Array = []
	for it: Variant in Array(data.get("mail", [])):
		var r := Equipment.rebuild(it) if it is Dictionary else {}
		if not r.is_empty():
			mail.append(r)
	data.mail = mail
	var stock: Array = []
	for it: Variant in Array(data.get("stock", [])):
		var r := Equipment.rebuild(it) if it is Dictionary and not it.get("sold", false) else {"sold": true}
		stock.append(r if not r.is_empty() else {"sold": true})
	data.stock = stock
	data.stock_rerolls = int(data.get("stock_rerolls", 0))
	_fix_stage_diff()
	var eq: Dictionary = data.get("equipped", {}) if data.get("equipped", {}) is Dictionary else {}
	data.equipped = {}
	# 예전 저장의 'trinket' 칸은 새 칸(목걸이·반지)으로 옮긴다
	for slot: String in Equipment.SLOTS + ["trinket"]:
		var id := str(eq.get(slot, ""))
		var it := bag_item(id)
		if it.is_empty() or is_equipped(id):
			continue
		var to := slot if Equipment.fits(it, slot) else Equipment.target_slot(equipped_items(), it)
		if to != "" and not data.equipped.has(to):
			data.equipped[to] = id


func save() -> void:
	if disabled or read_only:
		return
	var f := FileAccess.open(path, FileAccess.WRITE)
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


## 직업의 캐릭터 (Player.to_hero 꼴). 시험 실행(disabled)은 늘 빈 캐릭터
func hero(id: String) -> Dictionary:
	if disabled:
		return {}
	var h: Variant = cls(id).get("hero", {})
	return h if h is Dictionary else {}


func hero_level(id: String) -> int:
	return int(hero(id).get("level", 1))


func put_hero(id: String, h: Dictionary) -> void:
	if disabled or h.is_empty():
		return
	cls(id).hero = h
	# 판 안에서 찍은 성장 트리 노드 (스킬 포인트로 산 것)
	if h.get("talents") is Array and Meta.valid_nodes(id, h.talents, 999):
		cls(id).nodes = Array(h.talents).duplicate()
	save()


## 판 중 레벨업 숙련 (2026-12-10, 사용자: "게임 중에 레벨이 오르면 찍은 스킬이 성장 트리에 반영"): 직업 레벨이 오르면 그 수
func add_class_xp(id: String, v: int) -> int:
	if disabled or v <= 0:
		return 0
	var c := cls(id)
	var lv0: int = c.level
	c.xp += v
	while c.level < Meta.MAX_CLASS_LEVEL and c.xp >= Meta.class_xp_need(c.level):
		c.xp -= Meta.class_xp_need(c.level)
		c.level += 1
	return c.level - lv0


## 성장 트리 + 스킬 트리 합치기 (2026-12-10, 사용자 고름: "스킬 트리 하나로 합치기"): 성장 트리 노드도
## 캐릭터 레벨업 스킬 포인트(hero.pending)로 산다. 예전에 직업 숙련 포인트로 찍어 둔 노드는 한 번 내려놓고
## 그만큼 스킬 포인트로 돌려준다 (캐릭터가 없으면 레벨 1·시작 스킬 캐릭터를 만들어 담는다)
func _merge_trees() -> void:
	if data.get("tree_v2", false):
		return
	data.tree_v2 = true
	for id: String in data.classes:
		var c: Dictionary = data.classes[id]
		var n := Meta.spent(id, c.nodes)
		if n <= 0:
			continue
		var h: Variant = c.get("hero", {})
		if not h is Dictionary or (h as Dictionary).is_empty() or Array(h.get("weapons", [])).is_empty():
			var sk: Array = ClassDefs.DEFS.get(id, {}).get("skills", [])
			h = {"level": 1, "xp": 0, "pending": 0, "weapons": [[sk[0], 1, false]] if not sk.is_empty() else [], "passives": {}, "train": {}}
		h.pending = int(h.get("pending", 0)) + n
		c.hero = h
		c.nodes = []
		print("[save] tree merge class=%s refund=%d -> pending=%d" % [id, n, int(h.pending)])


## 없앤 성소 제단(카드 다시 뽑기·지우기·시작 카드)에 쓴 해골 금화를 돌려준다 (2026-12-10)
func _drop_old_altars() -> void:
	var back := 0
	for id: String in ["s_reroll", "s_banish", "s_pick"]:
		if data.sanct.has(id):
			var cost := {"s_reroll": 150, "s_banish": 150, "s_pick": 400}[id] as int
			for r in int(data.sanct[id]):
				back += cost * (r + 1)
			data.sanct.erase(id)
	if back > 0:
		data.coins = int(data.coins) + back
		print("[save] old altars removed, refund coins=%d -> %d" % [back, int(data.coins)])


## 캐릭터 레벨업 스킬 포인트 (판 안 스킬 트리와 메뉴 성장 트리가 같이 쓴다)
func points_left(id: String) -> int:
	var h: Variant = cls(id).get("hero", {})
	return int(h.get("pending", 0)) if h is Dictionary else 0


func _add_points(id: String, n: int) -> void:
	var c := cls(id)
	var h: Variant = c.get("hero", {})
	if not h is Dictionary or (h as Dictionary).is_empty():
		var sk: Array = ClassDefs.DEFS.get(id, {}).get("skills", [])
		h = {"level": 1, "xp": 0, "pending": 0, "weapons": [[sk[0], 1, false]] if not sk.is_empty() else [], "passives": {}, "train": {}}
		c.hero = h
	h.pending = maxi(int(h.get("pending", 0)) + n, 0)


## 노드 배우기. 궁극 노드는 하나만: 다른 궁극 노드가 있으면 그것을 내려놓고 바꾼다.
func learn(id: String, nid: String) -> String:
	var c := cls(id)
	var f := Meta.find_node(id, nid)
	if f.is_empty() or c.nodes.has(nid):
		return ""
	var i: int = f[1]
	if i > 0 and not c.nodes.has(Meta.node_id(f[0].id, i - 1)):
		return Loc.t("앞 노드를 먼저 배우세요")
	var old_cap := ""
	if Meta.is_cap(f[0], i):
		for n: String in c.nodes:
			var g := Meta.find_node(id, n)
			if not g.is_empty() and Meta.is_cap(g[0], g[1]):
				old_cap = n
	var refund: int = Meta.COST[4] if old_cap != "" else 0
	if points_left(id) + refund < Meta.COST[i]:
		return Loc.t("스킬 포인트가 모자랍니다 (캐릭터 레벨업마다 1)")
	if old_cap != "":
		c.nodes.erase(old_cap)
	c.nodes.append(nid)
	_add_points(id, refund - int(Meta.COST[i]))
	save()
	return Loc.t("궁극 노드를 바꿨습니다") if old_cap != "" else Loc.t("배웠습니다")


## 갈래 뒤쪽 노드부터만 내려놓을 수 있다 (앞 노드가 빠지면 규칙이 깨지므로)
func unlearn(id: String, nid: String) -> bool:
	var c := cls(id)
	var f := Meta.find_node(id, nid)
	if f.is_empty() or not c.nodes.has(nid):
		return false
	if f[1] < 4 and c.nodes.has(Meta.node_id(f[0].id, f[1] + 1)):
		return false
	c.nodes.erase(nid)
	_add_points(id, int(Meta.COST[f[1]]))
	save()
	return true


func reset_tree(id: String) -> void:
	_add_points(id, Meta.spent(id, cls(id).nodes))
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
		return Loc.t("최대 등급입니다")
	var cost := Meta.sanct_cost(id, r)
	if data.coins < cost:
		return Loc.t("해골 금화가 모자랍니다")
	data.coins -= cost
	data.sanct[id] = r + 1
	save()
	return Loc.f("%s %d등급", [d.name, r + 1])


# ---------------------------------------------------------------- 판에 들고 가기 / 보상

## 이 직업으로 판에 들고 갈 것 (협동에서는 방장에게 보낸다)
func loadout(id: String) -> Dictionary:
	if test_meta.begins_with("max"):
		return Meta.max_loadout(id, 1 if test_meta == "max1" else 0)
	if disabled:
		return {"nodes": [], "sanct": {}, "equip": {}}
	return {"nodes": cls(id).nodes.duplicate(), "sanct": data.sanct.duplicate(), "equip": equipped_items(), "pending": points_left(id)}


## 판이 끝났을 때 한 번. 돌려주는 값: 결과 화면에 붙일 한 줄
## 판은 10 스테이지라 보상을 스테이지마다 나눠 준다: run_end=false 는 스테이지 클리어 몫 (판 수에 안 셈).
## time/kills/gold 는 이번 몫, total_time·stage 는 기록용.
func grant(id: String, time: float, kills: int, gold: int, win: bool, run_end := true, total_time := -1.0, stage := 0, xp_mult := 1.0) -> String:
	var r := Meta.rewards(time, kills, gold, win, sanct_rank("s_gold"))
	r[1] = int(round(r[1] * xp_mult)) # 난이도별 숙련 배율
	if disabled:
		print("[meta] reward (test, not saved) class=%s coins=%d xp=%d stage=%d end=%s" % [id, r[0], r[1], stage, run_end])
		return ""
	data.coins += r[0]
	last_grant = [r[0], r[1]]
	var c := cls(id)
	var lv0: int = c.level
	c.xp += r[1]
	while c.level < Meta.MAX_CLASS_LEVEL and c.xp >= Meta.class_xp_need(c.level):
		c.xp -= Meta.class_xp_need(c.level)
		c.level += 1
	if run_end:
		data.stats.runs = int(data.stats.runs) + 1
		if win:
			data.stats.wins = int(data.stats.wins) + 1
	data.stats.best_time = maxf(float(data.stats.best_time), total_time if total_time >= 0.0 else time)
	data.stats.best_stage = maxi(int(data.stats.get("best_stage", 0)), stage)
	data.last_class = id
	if run_end:
		data.stock = [] # 판이 끝나면 메뉴 상점 물건이 바뀐다
		data.stock_rerolls = 0
	save()
	# 직업 숙련은 이제 보이지 않는다 (2026-12-10 트리 합치기: 포인트는 캐릭터 레벨업)
	return Loc.f("해골 금화 +%d (보유 %d)", [r[0], data.coins])


# ---------------------------------------------------------------- 가방 (장비는 판이 끝나도 남는다)
## 아이템 id 는 가방 안에서 유일하다. 판 안 상점에서 산 것은 방장이 판마다 다른 꼬리표를 붙여 보낸다.

func bag_items() -> Array:
	return data.bag


func bag_item(id: String) -> Dictionary:
	for it: Dictionary in data.bag:
		if str(it.id) == id:
			return it
	return {}


func bag_full() -> bool:
	return data.bag.size() >= Equipment.BAG_MAX


## 칸 -> 아이템 (장착한 것)
func equipped_items() -> Dictionary:
	var out := {}
	for slot: String in data.equipped:
		var it := bag_item(str(data.equipped[slot]))
		if not it.is_empty():
			out[slot] = it.duplicate(true)
	return out


func is_equipped(id: String) -> bool:
	return data.equipped.values().has(id)


## 가방에 넣는다 (이미 있으면 그대로). equip 이면 그 칸에 장착 (전에 있던 것은 가방에 남는다)
func add_to_bag(item: Dictionary, equip := false) -> bool:
	var it := Equipment.rebuild(item)
	if it.is_empty():
		return false
	if bag_item(str(it.id)).is_empty():
		if bag_full():
			return false
		data.bag.append(it)
	if equip:
		_wear_id(it)
	save()
	return true


## 보스 전리품: 가방에 넣고, 가방이 가득 찼으면 우편함으로 보낸다
## (2026-12-09, 사용자: "더 이상 받을 수 없으면 우편함으로 받도록 해줘"). last_loot_mailed 로 어디로 갔는지 알린다
var last_loot_mailed := false


func add_loot(item: Dictionary) -> Dictionary:
	last_loot_mailed = false
	var it := Equipment.rebuild(item)
	if it.is_empty() or disabled:
		return it
	if bag_item(str(it.id)).is_empty() and mail_index(str(it.id)) < 0:
		if bag_full():
			data.mail.append(it)
			last_loot_mailed = true
		else:
			data.bag.append(it)
		save()
	return it


# ---------------------------------------------------------------- 우편함 (가방이 가득 찼을 때 받은 장비)

func mail_items() -> Array:
	return data.mail


func mail_index(id: String) -> int:
	for i in data.mail.size():
		if str(data.mail[i].get("id", "")) == id:
			return i
	return -1


## 우편함 i 번째를 가방으로. 빈 장착 칸이 있으면 바로 입는다. 돌려주는 글은 화면 안내
func take_mail(i: int) -> String:
	if i < 0 or i >= data.mail.size():
		return ""
	if bag_full():
		return Loc.t("가방이 가득 찼습니다 (팔아서 비운 뒤 받으세요)")
	var it: Dictionary = data.mail[i]
	data.mail.remove_at(i)
	data.bag.append(it)
	var free := Equipment.slots_for(it).filter(func(sl: String) -> bool: return not data.equipped.has(sl))
	var worn := ""
	if not free.is_empty():
		data.equipped[free[0]] = str(it.id)
		worn = Loc.f(" · 빈 %s 칸에 장착", Equipment.slot_name(free[0]))
	save()
	return Loc.f("%s 가방으로 받았습니다%s", [str(it.get("name", "")), worn])


## 장착 기록 (칸 -> id). prefer 칸이 맞으면 그 칸, 아니면 빈 칸·낮은 등급 반지 칸. 같은 id 가 다른 칸에 있으면 뺀다
func _wear_id(it: Dictionary, prefer := "") -> String:
	var to := Equipment.target_slot(equipped_items(), it, prefer)
	if to == "":
		return ""
	for s: String in data.equipped.keys():
		if s != to and str(data.equipped[s]) == str(it.id):
			data.equipped.erase(s)
	data.equipped[to] = str(it.id)
	return to


func remove_from_bag(id: String) -> void:
	for i in data.bag.size():
		if str(data.bag[i].id) == id:
			data.bag.remove_at(i)
			break
	for slot: String in data.equipped.keys():
		if str(data.equipped[slot]) == id:
			data.equipped.erase(slot)
	save()


func equip(id: String, prefer := "") -> String:
	var it := bag_item(id)
	if it.is_empty():
		return ""
	if _wear_id(it, prefer) == "":
		return ""
	save()
	return Loc.f("%s 장착", it.name)


func unequip(slot: String) -> String:
	if not data.equipped.has(slot):
		return ""
	var it := bag_item(str(data.equipped[slot]))
	data.equipped.erase(slot)
	save()
	return Loc.f("%s 벗음", it.get("name", ""))


## 한꺼번에 팔기 (2026-12-08, 사용자: "상점에서 가방에서 안쓰는 아이템 팔기 편하게"):
## 입지 않은 장비 중 등급이 max_tier 이하인 것. bulk_sell_preview -> [개수, 해골 금화]
func bulk_sell_preview(max_tier: int) -> Array:
	var n := 0
	var v := 0
	for it: Dictionary in bag_items():
		if not is_equipped(str(it.id)) and int(it.get("tier", 0)) <= max_tier:
			n += 1
			v += Equipment.coin_sell(it)
	return [n, v]


func bulk_sell(max_tier: int) -> String:
	var n := 0
	var v := 0
	var i: int = data.bag.size() - 1
	while i >= 0:
		var it: Dictionary = data.bag[i]
		if not is_equipped(str(it.id)) and int(it.get("tier", 0)) <= max_tier:
			v += Equipment.coin_sell(it)
			n += 1
			data.bag.remove_at(i)
		i -= 1
	if n == 0:
		return ""
	data.coins += v
	save()
	return Loc.f("%d개 판매 +%d 해골 금화", [n, v])


## 가방에서 팔기 (해골 금화)
func sell_bag(id: String) -> String:
	var it := bag_item(id)
	if it.is_empty():
		return ""
	var v := Equipment.coin_sell(it)
	data.coins += v
	remove_from_bag(id)
	return Loc.f("%s 판매 +%d 해골 금화", [it.name, v])


## 판 안 정비 화면 결과를 내 가방에 맞춘다 (같은 상태를 여러 번 받아도 결과가 같다)
## bought: 이번 판에 산 아이템들, sold: 이번 판에 판 id 들, equip: 지금 장착 (칸 -> 아이템)
func sync_run(bought: Array, sold: Array, equip: Dictionary) -> void:
	if disabled:
		return
	var changed := false
	for it: Variant in bought:
		# 판 안에서 산 것은 가방이 가득 차도 넣는다 (산 장비가 말없이 사라지지 않게. 메뉴에서 빨간 숫자로 알려 준다)
		if it is Dictionary and not sold.has(str(it.get("id", ""))) and bag_item(str(it.get("id", ""))).is_empty():
			var r := Equipment.rebuild(it)
			if not r.is_empty():
				data.bag.append(r)
				changed = true
	for id: Variant in sold:
		if not bag_item(str(id)).is_empty():
			for i in data.bag.size():
				if str(data.bag[i].id) == str(id):
					data.bag.remove_at(i)
					break
			changed = true
	var want := {}
	for slot: String in Equipment.SLOTS:
		var it: Variant = equip.get(slot)
		if it is Dictionary and not bag_item(str(it.get("id", ""))).is_empty():
			want[slot] = str(it.id)
	if want != data.equipped:
		data.equipped = want
		changed = true
	if changed:
		save()


# ---------------------------------------------------------------- 메뉴 상점 (해골 금화)

# ---------------------------------------------------------------- 시작 스테이지

## 가장 높이 깬 스테이지 (0 = 아직 없음)
func best_stage() -> int:
	return int(data.stats.get("best_stage", 0))


## 고를 수 있는 시작 스테이지의 끝: 깬 스테이지 모두와 그다음 하나 (마지막 스테이지까지)
func max_start_stage() -> int:
	return clampi(best_stage() + 1, 1, Game.MAX_STAGE)


## 마지막으로 고른 시작 스테이지 (고를 수 있는 범위로 맞춘다)
func start_stage() -> int:
	return clampi(int(data.get("start_stage", 1)), 1, max_start_stage())


func set_start_stage(n: int) -> void:
	n = clampi(n, 1, max_start_stage())
	if int(data.get("start_stage", 1)) == n:
		return
	data.start_stage = n
	save()


# ---------------------------------------------------------------- 스테이지 별 (2026-12-09)
## 사용자: "레벨을 깨면 별이 붙는데 별 하나면 쉬움, 2개면 보통, 순서대로 어려움, 매우 어려움으로 표시하자.
## 처음에는 쉬움/보통으로 먼저 깨고 그 다음은 어려움으로 도전 할 수가 있고 어려움을 깨면 매우 어려움을 깰 수 있도록 하자"
## stats.stage_diff = {"스테이지": 깬 가장 높은 난이도 번호(0 쉬움 ~ 3 매우 어려움)}. 별 = 번호 + 1.
## 별이 생기기 전의 저장: 깬 스테이지(best_stage 까지)는 기본 난이도였던 '보통'으로 깬 것으로 본다.
func _fix_stage_diff() -> void:
	var sd: Variant = data.stats.get("stage_diff")
	var out := {}
	if sd is Dictionary:
		for k: Variant in sd:
			var n := int(str(k))
			if n >= 1 and n <= Game.MAX_STAGE:
				out[str(n)] = clampi(int(sd[k]), 0, Game.DIFFS.size() - 1)
	else:
		for n in range(1, mini(best_stage(), Game.MAX_STAGE) + 1):
			out[str(n)] = 1
	data.stats.stage_diff = out


## 깬 별 수 (0 = 아직 못 깸, 1 쉬움 · 2 보통 · 3 어려움 · 4 매우 어려움)
func stage_stars(n: int) -> int:
	var sd: Variant = data.stats.get("stage_diff", {})
	if not sd is Dictionary or not (sd as Dictionary).has(str(n)):
		return 0
	return int(sd[str(n)]) + 1


## 1~10 스테이지의 별 (협동 로비로 보낸다)
func all_stars() -> Array:
	var out: Array = []
	for n in range(1, Game.MAX_STAGE + 1):
		out.append(stage_stars(n))
	return out


## 사다리 잠금 (2026-12-10, 사용자: "보통 10단계보다 어려움 1 단계가 더 어렵게 … 앞 단계를 깨야 다음").
## 쉬움·보통 1~10 은 나란히 (같은 칸), 어려움 = 11~20, 매우 어려움 = 21~30.
## 어려움 n 은 n=1 이면 보통 10 을(별 2 이상), 아니면 어려움 n-1 을(별 3 이상) 깨야 열린다. 매우 어려움도 같은 식.
## stars: 1~10 스테이지 별 배열 (협동은 방장 것). 돌려주는 값: 이 스테이지에서 고를 수 있는 가장 높은 난이도 번호
static func max_diff_in(stars: Array, n: int) -> int:
	var st := func(k: int) -> int: return int(stars[k - 1]) if k >= 1 and k <= stars.size() else 0
	var mx := 1
	for d in [2, 3]:
		var ok: bool = (int(st.call(Game.MAX_STAGE)) >= d) if n <= 1 else (int(st.call(n - 1)) >= d + 1)
		if not ok:
			break
		mx = d
	return mini(mx, Game.DIFFS.size() - 1)


## 잠긴 난이도 d 를 n 스테이지에서 여는 법. 그 등급의 입구(앞 등급 10스테이지)를 아직 못 깼으면 그것부터 알려 준다
static func lock_reason(d: int, n: int, stars: Array = []) -> String:
	var prev: String = Game.DIFFS[d - 1].name if d >= 3 else Loc.t("보통")
	var gate := stars.size() >= Game.MAX_STAGE and int(stars[Game.MAX_STAGE - 1]) >= d
	if n <= 1 or (not stars.is_empty() and not gate):
		return Loc.f("%s 10스테이지를 깨면 열림", prev)
	return Loc.f("%s %d스테이지를 깨면 열림", [Game.DIFFS[d].name, n - 1])


func max_diff(n: int) -> int:
	return max_diff_in(all_stars(), n)


## 등급별 캐릭터 레벨 제한 (2026-12-10, 사용자: "각 판마다 레벨제한이 있어야 할 것 같아. 7레벨로는 깨기 어렵다",
## "판마다라기 보다 등급마다", "보통 10 끝나면 어려움 1 을 시작할 수 있을 정도"). 새 경험치 곡선에서 무적 봇(기사·마법사·사제)
## 보통 10 끝 Lv 60~64, 어려움 10 끝 Lv 94, 매우 어려움 10 끝 Lv 115 (마법사). 사람은 봇보다 덜 모으므로
## 끝 레벨의 약 9할: 어려움 55, 매우 어려움 85.
## 협동은 방장 캐릭터 레벨로 본다 (쩔: 참가자는 낮아도 됨)
## 2026-12-12 사용자: "매우 어려움 70 레벨에도 열리도록 전체 열리는 레벨을 조정" → 어려움 45, 매우 어려움 70
const REQ_LEVEL := [0, 0, 45, 70]


static func req_level(d: int) -> int:
	return REQ_LEVEL[clampi(d, 0, REQ_LEVEL.size() - 1)]


## 사다리 잠금 + 레벨 제한을 함께 본 가장 높은 난이도
static func max_diff_lv(stars: Array, n: int, lv: int) -> int:
	var mx := max_diff_in(stars, n)
	while mx >= 2 and lv < req_level(mx):
		mx -= 1
	return mx


## 난이도 d 가 왜 잠겼는지 (사다리 먼저, 그다음 레벨)
static func diff_reason(stars: Array, d: int, n: int, lv: int) -> String:
	if d > max_diff_in(stars, n):
		return lock_reason(d, n, stars)
	if lv < req_level(d):
		return Loc.f("캐릭터 Lv %d 필요 (지금 Lv %d)", [req_level(d), lv])
	return ""


func record_stage_clear(n: int, diff: int) -> void:
	if disabled or n < 1 or n > Game.MAX_STAGE:
		return
	if not data.stats.get("stage_diff") is Dictionary:
		data.stats.stage_diff = {}
	diff = clampi(diff, 0, Game.DIFFS.size() - 1)
	if stage_stars(n) >= diff + 1:
		return
	data.stats.stage_diff[str(n)] = diff
	save()


## 스테이지 최고 기록 (클리어까지 걸린 초, 보스 포함). 없으면 0
func stage_best_time(n: int) -> float:
	var sb: Variant = data.stats.get("stage_best", {})
	return float(sb.get(str(n), 0.0)) if sb is Dictionary else 0.0


func record_stage_time(n: int, t: float) -> void:
	if disabled or n < 1 or t <= 0.0:
		return
	if not data.stats.get("stage_best") is Dictionary:
		data.stats.stage_best = {}
	var old := stage_best_time(n)
	if old <= 0.0 or t < old:
		data.stats.stage_best[str(n)] = snappedf(t, 0.1)
		save()


const STOCK_N := 6


## 메뉴 상점 물건 (없으면 새로 뽑는다). 등급은 최고 스테이지를 따라 좋아진다
func stock() -> Array:
	if data.stock.is_empty():
		_roll_stock()
	return data.stock


func _roll_stock() -> void:
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var st := clampi(int(data.stats.get("best_stage", 0)) + 1, 1, 10)
	# 메뉴 상점: 마지막으로 고른 직업 캐릭터 레벨 기준 (아이템 레벨·등급·스킬 옵션)
	var lc := str(data.get("last_class", ""))
	var offers := Equipment.roll_offers(st, rng, STOCK_N, hero_level(lc) if lc != "" else 1, lc)
	for it: Dictionary in offers:
		it.id = "%s_s%d" % [it.id, Time.get_unix_time_from_system() as int]
	data.stock = offers
	save()


func stock_reroll_cost() -> int:
	return 15 + 10 * int(data.stock_rerolls)


func reroll_stock() -> String:
	var c := stock_reroll_cost()
	if data.coins < c:
		return Loc.t("해골 금화가 모자랍니다")
	data.coins -= c
	data.stock_rerolls = int(data.stock_rerolls) + 1
	_roll_stock()
	return Loc.f("새 물건이 들어왔습니다 (-%d)", c)


func buy_stock(i: int) -> String:
	var st := stock()
	if i < 0 or i >= st.size():
		return ""
	var it: Dictionary = st[i]
	if it.get("sold", false):
		return Loc.t("이미 샀습니다")
	if bag_full():
		return Loc.t("가방이 가득 찼습니다 (팔아서 비우세요)")
	var price := Equipment.coin_price(it)
	if data.coins < price:
		return Loc.t("해골 금화가 모자랍니다")
	data.coins -= price
	data.bag.append(Equipment.rebuild(it))
	st[i] = {"sold": true}
	# 빈 칸이면 바로 장착
	var free := Equipment.slots_for(it).filter(func(sl: String) -> bool: return not data.equipped.has(sl))
	if not free.is_empty():
		data.equipped[free[0]] = str(it.id)
	save()
	return Loc.f("%s 구입 (-%d)", [it.name, price])
