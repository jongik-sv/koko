extends SceneTree
var S
func _initialize() -> void:
	S = load("res://tools/i18n/scan.gd").new()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	_run.call_deferred()
func _w(n := 4) -> void:
	for i in n:
		await process_frame
func _sc(where: String) -> void:
	await _w(3)
	S.scan(root, where)
func _run() -> void:
	await _w(60)
	await _sc("title")
	var m = _find(root, "ui/menu.gd")
	# 직업 선택 · 스테이지
	var cs = load("res://scripts/ui/class_select.gd").new()
	root.add_child(cs)
	await _w(5)
	for c in load("res://scripts/classes/class_defs.gd").ORDER:
		cs.open(c)
		await _sc("class:" + c)
		cs._open_stage_page(c)
		await _sc("stage:" + c)
		for d in 4:
			cs._pick_diff(d)
			await _sc("diff%d:%s" % [d, c])
		for st in [1, 5, 10]:
			cs._picker.step(1)
			await _sc("st%d" % st)
	cs.queue_free()
	await _w(3)
	# 상점·가방·우편
	m._open_armory()
	await _w(10)
	var a = _find(root, "ui/armory_ui.gd")
	for tab in [0, 1, 2]:
		a.open_menu(tab)
		await _sc("armory%d" % tab)
		for k in 6:
			a._ctl.select("shop", str(k))
			await _sc("armory%d shop%d" % [tab, k])
		for it in a._bag_list():
			a._ctl.select("bag", str(it.get("id", "")))
			await _sc("armory%d bag %s" % [tab, str(it.get("id", ""))])
		for s in ["weapon", "armor", "hands", "legs", "feet", "amulet", "ring1", "ring2"]:
			a._ctl.select("slot", s)
			await _sc("armory%d slot %s" % [tab, s])
	a.close_ui()
	await _w(5)
	# 성장: 성소 + 직업별 트리
	m._open_growth(0)
	await _w(10)
	var mu = _find(root, "ui/meta_ui.gd")
	for t in 7:
		mu._set_tab(t)
		await _sc("growth%d" % t)
		if t == 0:
			for i in load("res://scripts/core/meta.gd").SANCT.size():
				mu._select_altar(i)
				await _sc("altar%d" % i)
		elif mu._skill_ui != null:
			var st = mu._skill_ui
			for tb in 2:
				st._set_tab(tb)
				await _sc("tree%d tab%d" % [t, tb])
				for i in st._nodes.size():
					st._select(i)
					await _sc("tree%d tab%d n%d" % [t, tb, i])
	mu.close_ui()
	await _sc("back")
	m = _find(root, "ui/menu.gd")
	m._host()
	await _w(30)
	await _sc("lobby")
	for d in 4:
		m._lobby_pick_diff(d)
		await _sc("lobby diff%d" % d)
	await _w(200)
	await _sc("lobby late")
	S.report("menu")
	quit()
func _find(n: Node, suffix: String) -> Node:
	if n.get_script() != null and str(n.get_script().resource_path).ends_with(suffix):
		return n
	for ch in n.get_children():
		var r := _find(ch, suffix)
		if r != null:
			return r
	return null
