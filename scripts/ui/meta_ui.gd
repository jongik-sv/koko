class_name MetaUi
extends CanvasLayer
## 메뉴의 '성장' 화면: 성소 트리(공용, 해골 금화) + 직업 스킬트리(직업 숙련 포인트).
## 마우스·터치는 누르기, 키보드는 Esc(닫기)·Tab(다음 탭).

signal closed

const CY := Color(0.25, 0.89, 1.0)
const GD := Color(1.0, 0.79, 0.29)
const MUTE := Color(0.7, 0.68, 0.8)

var _root: Control
var _coins: Label
var _tabs: Array[Button] = []
var _tab := 0 # 0 = 성소, 1.. = 직업
var _body: Control
var _detail: Label
var _msg: Label


func _ready() -> void:
	layer = 40
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.03, 0.08, 1.0)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	var title := _label(_root, 20, GD, 4, Color(0.55, 0.05, 0.4))
	title.text = "성장"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(title, Control.PRESET_CENTER_TOP, Vector2(-100, 6), Vector2(200, 26))
	_coins = _label(_root, 12, GD)
	_coins.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_place(_coins, Control.PRESET_TOP_RIGHT, Vector2(-230, 12), Vector2(220, 16))
	var close := _button(_root, "닫기 [Esc]", MUTE, func() -> void: close_ui())
	_place(close, Control.PRESET_TOP_LEFT, Vector2(8, 8), Vector2(80, 22))

	var names: Array[String] = ["성소"]
	var cols: Array[Color] = [GD]
	for cls: String in ClassDefs.ORDER:
		names.append(ClassDefs.DEFS[cls].name)
		cols.append(ClassDefs.DEFS[cls].color)
	for i in names.size():
		var b := _button(_root, names[i], cols[i], _set_tab.bind(i))
		b.add_theme_font_size_override("font_size", 10)
		_place(b, Control.PRESET_CENTER_TOP, Vector2(-311 + i * 89, 36), Vector2(86, 22))
		_tabs.append(b)

	_body = Control.new()
	_place(_body, Control.PRESET_CENTER_TOP, Vector2(-311, 64), Vector2(622, 236))
	_root.add_child(_body)
	_detail = _label(_root, 10, Color(0.9, 0.88, 0.97))
	_detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_detail, Control.PRESET_CENTER_BOTTOM, Vector2(-300, -56), Vector2(600, 28))
	_msg = _label(_root, 10, GD)
	_msg.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(_msg, Control.PRESET_CENTER_BOTTOM, Vector2(-300, -26), Vector2(600, 14))
	_root.hide()


func open_ui(tab := -1) -> void:
	_root.show()
	if tab < 0:
		tab = 1 + maxi(ClassDefs.ORDER.find(String(Save.data.last_class)), 0)
	_set_tab(tab)


func close_ui() -> void:
	_root.hide()
	closed.emit()


func is_open() -> bool:
	return _root.visible


func _set_tab(i: int) -> void:
	_tab = i
	for k in _tabs.size():
		_tabs[k].modulate = Color.WHITE if k == i else Color(0.55, 0.55, 0.65)
	_msg.text = ""
	_redraw()


func _redraw() -> void:
	_coins.text = "해골 금화 %d" % Save.data.coins
	for c in _body.get_children():
		c.queue_free()
	if _tab == 0:
		_draw_sanct()
	else:
		_draw_tree(ClassDefs.ORDER[_tab - 1])


# ---------------------------------------------------------------- 성소

func _draw_sanct() -> void:
	_detail.text = "모든 직업이 함께 씁니다. 해골 금화는 판이 끝날 때 생존 시간과 주운 금화만큼 받습니다 (이기면 1.5배).\n체력·피해 보너스는 협동에서 한 사람이 판을 독차지하지 않도록 각 +25%까지입니다."
	for i in Meta.SANCT.size():
		var d: Dictionary = Meta.SANCT[i]
		var r := Save.sanct_rank(d.id)
		var y := i * 32
		var nm := _label(_body, 12, GD if r > 0 else Color(0.85, 0.82, 0.95))
		nm.text = d.name
		_place(nm, Control.PRESET_TOP_LEFT, Vector2(10, y + 6), Vector2(120, 16))
		var ds := _label(_body, 10, MUTE)
		ds.text = d.desc
		_place(ds, Control.PRESET_TOP_LEFT, Vector2(130, y + 8), Vector2(320, 14))
		var rk := _label(_body, 11, CY)
		rk.text = "%d / %d" % [r, d.max]
		rk.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_place(rk, Control.PRESET_TOP_LEFT, Vector2(450, y + 7), Vector2(50, 14))
		var full := r >= int(d.max)
		var cost := Meta.sanct_cost(d.id, r)
		var b := _button(_body, "최대" if full else "구매  %d" % cost, GD, func() -> void:
			_msg.text = Save.buy_sanct(d.id)
			if _msg.text.ends_with("등급"):
				Sfx.play("coin")
			_redraw())
		b.add_theme_font_size_override("font_size", 10)
		b.disabled = full or Save.data.coins < cost
		_place(b, Control.PRESET_TOP_LEFT, Vector2(510, y + 3), Vector2(104, 24))


# ---------------------------------------------------------------- 직업 스킬트리

func _draw_tree(cls: String) -> void:
	var c := Save.cls(cls)
	var d: Dictionary = ClassDefs.DEFS[cls]
	var lv: int = c.level
	var need := Meta.class_xp_need(lv)
	var head := _label(_body, 11, d.color)
	head.text = "%s   직업 레벨 %d%s   포인트 %d / %d 남음" % [
		d.name, lv, "" if lv >= Meta.MAX_CLASS_LEVEL else " (숙련 %d / %d)" % [c.xp, need],
		Save.points_left(cls), Meta.class_points(lv)]
	_place(head, Control.PRESET_TOP_LEFT, Vector2(8, 0), Vector2(500, 16))
	var rb := _button(_body, "초기화 (무료)", MUTE, func() -> void:
		Save.reset_tree(cls)
		_msg.text = "포인트를 모두 돌려받았습니다"
		_redraw())
	rb.add_theme_font_size_override("font_size", 10)
	_place(rb, Control.PRESET_TOP_LEFT, Vector2(516, -2), Vector2(100, 20))
	_detail.text = "노드를 누르면 배웁니다. 배운 노드를 다시 누르면 내려놓습니다 (갈래의 마지막 노드부터).\n궁극 노드는 하나만 켤 수 있고, 다른 궁극 노드를 누르면 바뀝니다."
	var br: Array = Meta.TREES[cls]
	for b in br.size():
		var bd: Dictionary = br[b]
		var x := 4 + b * 207
		var bn := _label(_body, 12, bd.color)
		bn.text = bd.name + " 갈래"
		bn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_place(bn, Control.PRESET_TOP_LEFT, Vector2(x, 22), Vector2(200, 16))
		for i in 5:
			var nid := Meta.node_id(bd.id, i)
			var nd: Array = bd.nodes[i]
			var have: bool = c.nodes.has(nid)
			var open: bool = i == 0 or c.nodes.has(Meta.node_id(bd.id, i - 1))
			var col: Color = bd.color if have else (Color(0.85, 0.82, 0.95) if open else Color(0.45, 0.43, 0.55))
			var nb := _button(_body, "%s%s  (%d)" % ["◆ " if have else "", nd[0], Meta.COST[i]], col, _press_node.bind(cls, nid))
			nb.add_theme_font_size_override("font_size", 10)
			nb.tooltip_text = nd[1]
			nb.mouse_entered.connect(func() -> void: _detail.text = "%s: %s  (포인트 %d)" % [nd[0], nd[1], Meta.COST[i]])
			if have:
				var sb := StyleBoxFlat.new()
				sb.bg_color = Color(bd.color.r, bd.color.g, bd.color.b, 0.22)
				sb.border_color = bd.color
				sb.set_border_width_all(2)
				sb.set_corner_radius_all(5)
				nb.add_theme_stylebox_override("normal", sb)
			_place(nb, Control.PRESET_TOP_LEFT, Vector2(x, 42 + i * 38), Vector2(200, 32))


func _press_node(cls: String, nid: String) -> void:
	var f := Meta.find_node(cls, nid)
	var nd: Array = f[0].nodes[f[1]]
	_detail.text = "%s: %s  (포인트 %d)" % [nd[0], nd[1], Meta.COST[f[1]]]
	if Save.cls(cls).nodes.has(nid):
		_msg.text = "내려놓았습니다" if Save.unlearn(cls, nid) else "갈래의 마지막 노드부터 내려놓을 수 있습니다"
	else:
		_msg.text = Save.learn(cls, nid)
		if _msg.text == "배웠습니다" or _msg.text.begins_with("궁극"):
			Sfx.play("levelup")
	_redraw()


func _unhandled_input(ev: InputEvent) -> void:
	if not _root.visible:
		return
	if ev.is_action_pressed("pause") or (ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_ESCAPE):
		close_ui()
		get_viewport().set_input_as_handled()
	elif ev is InputEventKey and ev.pressed and ev.physical_keycode == KEY_TAB:
		_set_tab((_tab + 1) % _tabs.size())
		get_viewport().set_input_as_handled()


# ---------------------------------------------------------------- 도우미

func _label(parent: Node, size: int, c: Color, outline := 2, oc := Color(0.03, 0.02, 0.06)) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = c
	ls.outline_size = outline
	ls.outline_color = oc
	l.label_settings = ls
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, c: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", c)
	b.add_theme_color_override("font_hover_color", c.lightened(0.25))
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.43, 0.55))
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.1, 0.08, 0.16, 0.95)
		sb.border_color = c if st == "hover" else c.darkened(0.5)
		sb.set_border_width_all(2 if st == "hover" else 1)
		sb.set_corner_radius_all(5)
		b.add_theme_stylebox_override(st, sb)
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _place(c: Control, preset: int, off: Vector2, sz: Vector2) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = off.x
	c.offset_top = off.y
	c.offset_right = off.x + sz.x
	c.offset_bottom = off.y + sz.y
