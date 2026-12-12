extends SceneTree
var S
func _initialize() -> void:
	S = load("res://tools/i18n/scan.gd").new()
	change_scene_to_file(ProjectSettings.get_setting("application/run/main_scene"))
	_run.call_deferred()
func _w(n := 4) -> void:
	for i in n:
		await process_frame
func _run() -> void:
	var g: Node = null
	var win := OS.get_environment("AUDIT_WIN") == "1"
	var t0 := -1.0
	var f := 0
	while true:
		await process_frame
		f += 1
		if g == null:
			g = _find(root, "core/game.gd")
			continue
		if g.local_player == null:
			continue
		if t0 < 0.0:
			t0 = g.time
		if f % 6 == 0:
			S.scan(root, "t%d" % int(g.time - t0))
		if g.time - t0 > 130.0 or f > 60000:
			break
	# 트리
	g.local_player.pending_levels += 2
	g.open_tree()
	await _w(5)
	var st = _find(root, "ui/skill_tree.gd")
	if st != null:
		for tb in 2:
			st._set_tab(tb)
			await _w(3)
			for i in st._nodes.size():
				st._select(i)
				await _w(2)
				S.scan(root, "tree%d n%d" % [tb, i])
		st.close()
	await _w(5)
	g.toggle_pause()
	await _w(5)
	S.scan(root, "pause")
	g.toggle_pause()
	await _w(5)
	g._end(win, "")
	for i in 400:
		await process_frame
		if i % 10 == 0:
			S.scan(root, "result")
	S.report("game " + str(win))
	quit()
func _find(n: Node, suffix: String) -> Node:
	if n.get_script() != null and str(n.get_script().resource_path).ends_with(suffix):
		return n
	for ch in n.get_children():
		var r := _find(ch, suffix)
		if r != null:
			return r
	return null
