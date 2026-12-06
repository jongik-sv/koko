extends Node
## 첫 화면: 혼자 하기 / 방 만들기 / 참가하기, 그리고 협동 로비.
##
## 테스트 인자 (godot ... -- <인자>):
##   --autoplay, --smoke, --class=, --start=, --quit-at= 만 있으면 바로 혼자 하기로 들어간다.
##   --host            방을 만든다. --wait=N 이면 N명이 모이면 자동으로 시작
##   --join=주소        그 주소의 방에 참가한다 (예: --join=127.0.0.1)
##   --discover        같은 네트워크에서 처음 찾은 방에 자동으로 참가한다

const CY := Color(0.25, 0.89, 1.0)
const GD := Color(1.0, 0.79, 0.29)
const MG := Color(1.0, 0.31, 0.72)

var _root: Control
var _main: VBoxContainer
var _lobby: VBoxContainer
var _port := Net.DEFAULT_PORT # --port=N: 시험에서 여러 방을 한 PC에서 동시에 돌릴 때
var _ip: LineEdit
var _status: Label
var _roster: Label
var _start_btn: Button
var _class_btns: Array[Button] = []
var _diff_btns: Array[Button] = []
var _wait := 0
var _cli_class := ""
var _rooms_box: VBoxContainer
var _my_ip: Label
var _rooms_title: Label
var _host_btn: Button
var _auto_discover := false
var _meta_ui: MetaUi
var _open_meta := -1 # 시험·스크린샷용: --open-meta=탭번호


func _ready() -> void:
	get_tree().paused = false
	Music.stop()
	var args := OS.get_cmdline_user_args()
	var host := false
	var join_addr := ""
	var solo_test := false
	for a in args:
		if a == "--host":
			host = true
		elif a.begins_with("--join="):
			join_addr = a.get_slice("=", 1)
		elif a.begins_with("--port="):
			_port = int(a.get_slice("=", 1))
		elif a == "--discover":
			_auto_discover = true
		elif a.begins_with("--open-meta="):
			_open_meta = int(a.get_slice("=", 1))
		elif a.begins_with("--wait="):
			_wait = int(a.get_slice("=", 1))
		elif a.begins_with("--class="):
			_cli_class = a.get_slice("=", 1)
			solo_test = true
		elif a in ["--autoplay", "--smoke"] or a.begins_with("--start=") or a.begins_with("--quit-at="):
			solo_test = true
	if Net.cli_consumed:
		host = false
		join_addr = ""
		_auto_discover = false
		solo_test = false
		_wait = 0
	Net.cli_consumed = true
	if solo_test and not host and join_addr == "" and not _auto_discover and Net.last_message == "":
		get_tree().change_scene_to_file.call_deferred(Net.GAME_SCENE)
		return
	_build()
	Net.roster_changed.connect(_refresh_lobby)
	Net.joined.connect(_on_joined)
	Net.join_failed.connect(func() -> void: _show_main("접속하지 못했습니다. 주소와 방장 쪽 방화벽을 확인하세요"))
	Discovery.rooms_changed.connect(_refresh_rooms)
	if Net.last_message != "":
		_status.text = Net.last_message
		Net.last_message = ""
	if host:
		_host()
	elif join_addr != "":
		_ip.text = join_addr
		_join()
	else:
		Discovery.start_search()
	if _open_meta >= 0:
		_open_growth(_open_meta)


# ---------------------------------------------------------------- 화면

func _build() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_root)
	var bg := ColorRect.new()
	bg.color = Color(0.04, 0.03, 0.08)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_root.add_child(bg)
	var title := _label(_root, 34, GD, 6, Color(0.55, 0.05, 0.4))
	title.text = "KOKO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_place(title, Control.PRESET_CENTER_TOP, Vector2(-150, 30), Vector2(300, 44))

	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 8)
	_place(_main, Control.PRESET_CENTER_TOP, Vector2(-110, 100), Vector2(220, 200))
	_root.add_child(_main)
	_button(_main, "혼자 하기", CY, _solo)
	var c: int = int(Save.data.coins)
	_button(_main, "성장 (스킬트리 · 성소)   금화 %d" % c, MG, _open_growth)
	_host_btn = _button(_main, "방 만들기 (협동)", GD, _host)
	_host_btn.visible = Net.can_host()
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	_main.add_child(row)
	_ip = LineEdit.new()
	_ip.text = ""
	if OS.has_feature("web"):
		# 웹 버전은 방장 맥이 이 페이지를 열어 준다. 그 주소가 곧 방장 주소다
		var h: Variant = JavaScriptBridge.eval("location.hostname", true)
		if h is String and h != "":
			_ip.text = h
	_ip.placeholder_text = "방장 IP (예: 192.168.0.5)"
	_ip.custom_minimum_size = Vector2(120, 24)
	_ip.add_theme_font_size_override("font_size", 11)
	row.add_child(_ip)
	var jb := _button(row, "참가하기", MG, _join)
	jb.custom_minimum_size = Vector2(94, 24)
	_rooms_title = _label(_main, 10, Color(0.7, 0.68, 0.8))
	_rooms_title.text = "같은 네트워크의 방을 찾는 중..." if Discovery.supported() else "방장 맥의 주소가 자동으로 들어가 있습니다"
	_rooms_box = VBoxContainer.new()
	_rooms_box.add_theme_constant_override("separation", 4)
	_main.add_child(_rooms_box)

	_lobby = VBoxContainer.new()
	_lobby.add_theme_constant_override("separation", 6)
	_place(_lobby, Control.PRESET_CENTER_TOP, Vector2(-300, 86), Vector2(600, 240))
	_root.add_child(_lobby)
	var lt := _label(_lobby, 13, GD)
	lt.text = "협동 로비"
	lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 방장: 친구가 입력할 내 주소를 크게 보여 준다
	_my_ip = _label(_lobby, 16, CY, 3)
	_my_ip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_my_ip.hide()
	_roster = _label(_lobby, 11, Color(0.9, 0.88, 0.97))
	_roster.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_roster.custom_minimum_size = Vector2(0, 70)
	var cl := _label(_lobby, 10, Color(0.7, 0.68, 0.8))
	cl.text = "내 직업 (버튼을 누르거나, 자세히 보고 고르기)"
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var crow := HBoxContainer.new()
	crow.alignment = BoxContainer.ALIGNMENT_CENTER
	crow.add_theme_constant_override("separation", 4)
	_lobby.add_child(crow)
	for cls: String in ClassDefs.ORDER:
		var d: Dictionary = ClassDefs.DEFS[cls]
		var b := _button(crow, d.name, d.color, func() -> void: Net.choose_class(cls))
		b.custom_minimum_size = Vector2(94, 22)
		b.add_theme_font_size_override("font_size", 10)
		b.set_meta("cls", cls)
		_class_btns.append(b)
	var drow := HBoxContainer.new()
	drow.alignment = BoxContainer.ALIGNMENT_CENTER
	drow.add_theme_constant_override("separation", 4)
	_lobby.add_child(drow)
	var dl := _label(drow, 10, Color(0.7, 0.68, 0.8))
	dl.text = "난이도 (방장이 정함)  "
	for i in Game.DIFFS.size():
		var d: Dictionary = Game.DIFFS[i]
		var b := _button(drow, d.name, d.color, func() -> void: Net.set_difficulty(i))
		b.custom_minimum_size = Vector2(64, 22)
		b.add_theme_font_size_override("font_size", 10)
		_diff_btns.append(b)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(14, 0)
	drow.add_child(gap)
	var big := _button(drow, "직업 자세히 보고 고르기 [C]", CY, _open_class_pick)
	big.custom_minimum_size = Vector2(150, 22)
	big.add_theme_font_size_override("font_size", 10)
	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	brow.add_theme_constant_override("separation", 8)
	_lobby.add_child(brow)
	_start_btn = _button(brow, "시작하기", GD, func() -> void: Net.start_game())
	_start_btn.custom_minimum_size = Vector2(120, 26)
	_button(brow, "나가기", Color(0.7, 0.68, 0.8), func() -> void:
		Net.leave()
		_show_main("")).custom_minimum_size = Vector2(80, 26)
	_lobby.hide()

	_meta_ui = MetaUi.new()
	add_child(_meta_ui)
	_meta_ui.closed.connect(func() -> void:
		# 금화 표시를 새로 고친다
		get_tree().reload_current_scene())

	_status = _label(_root, 10, Color(0.8, 0.77, 0.9))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_place(_status, Control.PRESET_CENTER_BOTTOM, Vector2(-300, -40), Vector2(600, 32))


func _label(parent: Node, size: int, c: Color, outline := 2, oc := Color(0.03, 0.02, 0.06)) -> Label:
	var l := Label.new()
	var ls := LabelSettings.new()
	ls.font_size = size
	ls.font_color = c
	ls.outline_size = outline
	ls.outline_color = oc
	l.label_settings = ls
	parent.add_child(l)
	return l


func _button(parent: Node, text: String, c: Color, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 30)
	b.add_theme_font_size_override("font_size", 12)
	b.add_theme_color_override("font_color", c)
	b.add_theme_color_override("font_hover_color", Color(c.r * 1.2, c.g * 1.2, c.b * 1.2))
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


func _show_main(msg: String) -> void:
	_lobby.hide()
	_main.show()
	_status.text = msg
	Discovery.start_search()


func _refresh_rooms() -> void:
	if _rooms_box == null:
		return
	for c in _rooms_box.get_children():
		c.queue_free()
	var ips: Array = Discovery.rooms.keys()
	ips.sort()
	_rooms_title.text = "같은 네트워크의 방" if not ips.is_empty() else "같은 네트워크의 방을 찾는 중..."
	for ip: String in ips:
		var r: Dictionary = Discovery.rooms[ip]
		var full: bool = r.playing or r.count >= r.max
		var txt := "%s  ·  %d/%d명%s" % [r.name, r.count, r.max, "  (게임 중)" if r.playing else ""]
		var b := _button(_rooms_box, txt, CY if not full else Color(0.5, 0.5, 0.6), func() -> void:
			_ip.text = ip
			_join())
		b.custom_minimum_size = Vector2(0, 26)
		b.add_theme_font_size_override("font_size", 11)
		b.disabled = full
	if _auto_discover and not ips.is_empty() and _main.visible:
		_auto_discover = false
		print("[menu] discovered room at %s, joining" % ips[0])
		_ip.text = ips[0]
		_join()


# ---------------------------------------------------------------- 동작

func _open_growth(tab := -1) -> void:
	_root.hide()
	_meta_ui.open_ui(tab)


func _solo() -> void:
	Discovery.stop_search()
	Net.leave()
	get_tree().change_scene_to_file(Net.GAME_SCENE)


func _host() -> void:
	Discovery.stop_search()
	var err := Net.host(_port)
	if err != OK:
		_show_main("방을 만들지 못했습니다 (포트 %d 사용 중?)" % Net.DEFAULT_PORT)
		return
	# 내 직업과 성장을 명단에 올린다 (모두 올려야 시작할 수 있다)
	Net.choose_class(_cli_class if _cli_class != "" else String(Save.data.last_class))
	_main.hide()
	_lobby.show()
	_my_ip.text = "방 주소: %s" % _local_ips()
	_my_ip.show()
	_status.text = "친구는 첫 화면의 방 목록에서 이 방을 누르거나, 위 주소를 입력하고 참가하기를 누르면 됩니다"
	_refresh_lobby()


func _join() -> void:
	var addr := _ip.text.strip_edges()
	if addr == "":
		return
	Discovery.stop_search()
	var err := Net.join(addr, _port)
	if err != OK:
		_show_main("접속을 시작하지 못했습니다")
		return
	_main.hide()
	_lobby.show()
	_my_ip.hide()
	_start_btn.hide()
	_status.text = "%s 에 접속하는 중..." % addr
	_refresh_lobby()


func _on_joined() -> void:
	_status.text = "접속했습니다. 방장이 시작하기를 기다립니다"
	Net.choose_class(_cli_class if _cli_class != "" else String(Save.data.last_class))


func _refresh_lobby() -> void:
	if _roster == null:
		return
	var lines: Array[String] = []
	var ids: Array = Net.roster.keys()
	ids.sort()
	for id in ids:
		var r: Dictionary = Net.roster[id]
		var d: Dictionary = ClassDefs.DEFS.get(r.class, ClassDefs.DEFS.mage)
		lines.append("%s%s  ·  %s (%s)%s" % [r.name, " (방장)" if id == 1 else "", d.name, d.role, "" if r.has("meta") else "  (준비 중)"])
	_roster.text = "\n".join(lines) if not lines.is_empty() else "연결 중..."
	var mine: Dictionary = Net.roster.get(Net.my_id(), {})
	for b in _class_btns:
		var cls: String = b.get_meta("cls")
		var on: bool = mine.get("class", "") == cls
		var col: Color = ClassDefs.DEFS[cls].color
		b.text = ("✓ " if on else "") + ClassDefs.DEFS[cls].name
		b.modulate = Color.WHITE if on else Color(0.6, 0.6, 0.7)
		for st in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(col.r, col.g, col.b, 0.28) if on else Color(0.1, 0.08, 0.16, 0.95)
			sb.border_color = col if (on or st == "hover") else col.darkened(0.5)
			sb.set_border_width_all(3 if on else (2 if st == "hover" else 1))
			sb.set_corner_radius_all(5)
			b.add_theme_stylebox_override(st, sb)
	_start_btn.visible = Net.is_authority()
	_start_btn.disabled = not Net.everyone_ready()
	for i in _diff_btns.size():
		_diff_btns[i].modulate = Color.WHITE if Net.lobby.get("difficulty", 1) == i else Color(0.5, 0.5, 0.6)
		_diff_btns[i].disabled = not Net.is_authority()
	if Net.is_authority() and _wait > 0 and Net.roster.size() >= _wait and Net.everyone_ready():
		_wait = 0
		get_tree().create_timer(2.0).timeout.connect(func() -> void: Net.start_game())


## 혼자 하기와 같은 큰 직업 선택 화면을 로비 위에 연다. 고르면 명단에 올린다.
var _class_pick: ClassSelectUi


func _open_class_pick() -> void:
	if _class_pick == null:
		_class_pick = ClassSelectUi.new()
		add_child(_class_pick)
		_class_pick.set_lobby_mode()
		_class_pick.chosen.connect(func(cls: String) -> void:
			Net.choose_class(cls)
			Sfx.play("levelup"))
	var mine: Dictionary = Net.roster.get(Net.my_id(), {})
	_class_pick.open(String(mine.get("class", Save.data.last_class)))


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_C:
		if _lobby != null and _lobby.is_visible_in_tree() and (_class_pick == null or not _class_pick._open):
			_open_class_pick()
			get_viewport().set_input_as_handled()


func _exit_tree() -> void:
	Discovery.stop_search()


func _local_ips() -> String:
	var out: Array[String] = []
	for ip in IP.get_local_addresses():
		if ip.begins_with("192.168.") or ip.begins_with("10.") or ip.begins_with("172.") or ip.begins_with("100."):
			out.append(ip)
	return ", ".join(out) if not out.is_empty() else "127.0.0.1"
