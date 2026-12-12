extends Node
## 첫 화면: 혼자 하기 / 방 만들기 / 참가하기, 그리고 협동 로비.
##
## 테스트 인자 (godot ... -- <인자>):
##   --autoplay, --smoke, --class=, --start=, --quit-at= 만 있으면 바로 혼자 하기로 들어간다 (--stage=N: N스테이지부터, 시험용).
##   --host            방을 만든다. --wait=N 이면 N명이 모이면 자동으로 시작
##   --join=주소        그 주소의 방에 참가한다 (예: --join=127.0.0.1)
##   --discover        같은 네트워크에서 처음 찾은 방에 자동으로 참가한다

const CY := Color(0.25, 0.89, 1.0)
const GD := Color(1.0, 0.79, 0.29)
const MG := Color(1.0, 0.31, 0.72)

var _root: Control
var _main: Control # 첫 화면에서만 보이는 것: 오른쪽 메뉴 줄(버튼 + 참가 칸) + 아래 기록 명판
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
var _lobby_title: Label
var _rooms_title: Label
var _host_btn: TitleButton
var _auto_discover := false
var _meta_ui: MetaUi
var _open_meta := -1 # 시험·스크린샷용: --open-meta=탭번호
var _armory: ArmoryUi
var _bag_from_growth := false # 성장 화면에서 가방을 열었다 (닫으면 성장으로)
const STV := preload("res://scripts/ui/skill_tree_view.gd")
var _growth_btn: TitleButton
var _armory_btn: TitleButton
var _title: Control # 제목 (로비에서는 숨긴다)
# 첫 화면 꾸밈 (scripts/ui/title_*.gd)
var _bg: TitleBackdrop # 어두운 신전 배경 + 모닥불 둘레 영웅들
var _logo: TitleLogo
var _col: VBoxContainer # 오른쪽 메뉴 줄
var _solo_btn: TitleButton
var _join_btn: TitleButton
var _quit_btn: TitleButton
var _ver_label: Label
var _join_panel: PanelContainer
var _stats: TitleStats # 기록 명판
var _lobby_dim: ColorRect # 로비가 열리면 배경을 어둡게
var _fade: ColorRect
var _status_last := "-" # 알림 글이 바뀌었는지 (바뀌면 자리 다시 잡기)
var _sfx_ok := false # 처음 포커스를 줄 때(프로그램이 옮길 때)는 소리를 내지 않는다
var _stage_picker: StagePicker # 협동 로비: 시작 스테이지 (방장이 고르고 참가자는 보기만)
var _stage_hint: Label
var _tip: ClassTip # 직업 카드 설명 풍선
var _upd_btn: TitleButton # 새 버전 알림 명판 (오른쪽 메뉴 줄 맨 아래, 새 버전이 있을 때만). scripts/core/updater.gd
var _upd_compact := false # 메뉴 줄이 꽉 차면 알림 명판을 한 줄로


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
	Net.join_failed.connect(func() -> void: _show_main(Loc.t("접속하지 못했습니다. 주소와 방장 쪽 방화벽을 확인하세요")))
	Discovery.rooms_changed.connect(_refresh_rooms)
	if Net.last_message != "":
		_status.text = Net.last_message
		Net.last_message = ""
	if Net.to_lobby and Net.is_online():
		# 판이 끝나고 방으로 돌아옴: 연결 그대로, 로비를 다시 연다. 성장이 바뀌었을 수 있어 직업·성장을 다시 올린다
		Net.to_lobby = false
		_show_lobby(Net.is_authority())
		if not Net.is_authority() and _status.text == "":
			_status.text = Loc.t("방으로 돌아왔습니다. 방장이 시작하기를 기다립니다")
		Net.choose_class(String(Net.roster.get(Net.my_id(), {}).get("class", Save.data.last_class)))
		print("[menu] back in room host=%s roster=%d" % [Net.is_authority(), Net.roster.size()])
		if Net.is_authority() and "--end-to-room" in OS.get_cmdline_user_args():
			get_tree().create_timer(3.0).timeout.connect(func() -> void:
				print("[menu] test: start again from room")
				Net.start_game())
	elif host:
		_host()
	elif join_addr != "":
		_ip.text = join_addr
		_join()
	else:
		Discovery.start_search()
	if _open_meta >= 0:
		_open_growth(_open_meta)
	Updater.check() # 실행마다 한 번 (협동 시험 인자·화면 없는 실행은 건너뜀)


# ---------------------------------------------------------------- 화면

func _build() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	_root = Control.new()
	_root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_root)
	# 배경: 어두운 신전 바닥·벽 + 서성이는 적 그림자 + 안개·불씨 + 모닥불 둘레 영웅들 (scripts/ui/title_backdrop.gd)
	_bg = TitleBackdrop.new()
	_root.add_child(_bg)
	var last := String(Save.data.last_class)
	if not ClassDefs.DEFS.has(last):
		last = ClassDefs.ORDER[0]
	_bg.set_front(last, "%s · Lv%d" % [Loc.t(ClassDefs.DEFS[last].name), _class_level(last)])
	_lobby_dim = ColorRect.new()
	_lobby_dim.color = Color(0.02, 0.015, 0.04, 0.74)
	_lobby_dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_lobby_dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_lobby_dim.hide()
	_root.add_child(_lobby_dim)
	_title = Control.new()
	_title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_title)
	_logo = TitleLogo.new()
	_title.add_child(_logo)

	_main = Control.new()
	_main.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_main.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_main)
	# 언어 (2026-12-12 사용자: "이제 한국어, 영어 둘다 되게도 해줘"). 바꾸면 저장하고 화면을 다시 불러온다
	var lang_btn := Button.new()
	lang_btn.text = "English" if not Loc.en() else "한국어"
	lang_btn.auto_translate_mode = Node.AUTO_TRANSLATE_MODE_DISABLED
	lang_btn.focus_mode = Control.FOCUS_NONE
	lang_btn.add_theme_font_size_override("font_size", 10)
	lang_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	lang_btn.offset_left = -78
	lang_btn.offset_right = -8
	lang_btn.offset_top = 8
	lang_btn.offset_bottom = 28
	lang_btn.pressed.connect(func() -> void:
		Save.set_lang("ko" if Loc.en() else "en")
		get_tree().reload_current_scene())
	_main.add_child(lang_btn)
	# 배경음 · 효과음 켜기/끄기 (2026-12-12 사용자: "화면 가장 위에 배경끄기 효과음 끄기"). 언어 단추 왼쪽
	var snd := SoundToggles.new()
	snd.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	snd.offset_left = -126
	snd.offset_right = -84
	snd.offset_top = 10
	snd.offset_bottom = 26
	_main.add_child(snd)
	# 크레딧 (2026-12-12 사용자: "크레딧 화면 만들어줘"). 소리 단추 왼쪽. 음원·글꼴·엔진·이펙트 출처와 라이선스 전문
	var cred_btn := Button.new()
	cred_btn.text = Loc.t("크레딧")
	cred_btn.focus_mode = Control.FOCUS_NONE
	cred_btn.add_theme_font_size_override("font_size", 10)
	cred_btn.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	cred_btn.offset_left = -184
	cred_btn.offset_right = -132
	cred_btn.offset_top = 8
	cred_btn.offset_bottom = 28
	cred_btn.pressed.connect(_open_credits)
	_main.add_child(cred_btn)
	# 오른쪽 메뉴 줄: 명판 버튼 (마우스·키보드 위아래·패드 십자키로 고르고 Enter/Space/A 로 누른다)
	_col = VBoxContainer.new()
	_col.add_theme_constant_override("separation", 6)
	_main.add_child(_col)
	_solo_btn = _plaque(Loc.t("혼자 하기"), Loc.t("직업과 시작 스테이지를 골라 출전"), "sword", CY, _solo)
	_growth_btn = _plaque(Loc.t("성장"), Loc.t("스킬트리 · 성소"), "tree", MG, _open_growth)
	_growth_btn.badge_coin = true
	_armory_btn = _plaque(Loc.t("상점 · 가방"), Loc.t("해골 금화 상점 · 장비 가방"), "bag", GD, _open_armory)
	_host_btn = _plaque(Loc.t("방 만들기"), Loc.f("협동 · 같은 네트워크 친구와 최대 %d명", Net.MAX_PLAYERS), "party",
		Color(0.7, 0.62, 1.0), _host)
	_host_btn.visible = Net.can_host()
	# 협동 참가 칸: 같은 네트워크에서 찾은 방 목록 + 주소 입력 + 참가하기
	_join_panel = PanelContainer.new()
	var psb := StyleBoxFlat.new()
	psb.bg_color = Color(0.035, 0.028, 0.065, 0.88)
	psb.border_color = Color(0.5, 0.42, 0.7, 0.55)
	psb.set_border_width_all(1)
	psb.set_corner_radius_all(3)
	psb.content_margin_left = 8
	psb.content_margin_right = 8
	psb.content_margin_top = 5
	psb.content_margin_bottom = 7
	psb.shadow_color = Color(0, 0, 0, 0.45)
	psb.shadow_size = 4
	_join_panel.add_theme_stylebox_override("panel", psb)
	_col.add_child(_join_panel)
	var jv := VBoxContainer.new()
	jv.add_theme_constant_override("separation", 4)
	_join_panel.add_child(jv)
	var head := HBoxContainer.new()
	head.add_theme_constant_override("separation", 8)
	jv.add_child(head)
	var ht := _label(head, 11, Color(0.86, 0.82, 0.98))
	ht.text = Loc.t("친구 방 참가")
	_rooms_title = _label(head, 9, Color(0.6, 0.57, 0.72))
	_rooms_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_rooms_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_rooms_title.clip_text = true
	_rooms_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_rooms_title.text = Loc.t("같은 네트워크의 방을 찾는 중...") if Discovery.supported() else Loc.t("방장 주소가 자동으로 들어감")
	_rooms_box = VBoxContainer.new()
	_rooms_box.add_theme_constant_override("separation", 3)
	jv.add_child(_rooms_box)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	jv.add_child(row)
	_ip = LineEdit.new()
	_ip.text = ""
	if OS.has_feature("web"):
		# 웹 버전은 방장 맥이 이 페이지를 열어 준다. 그 주소가 곧 방장 주소다
		var h: Variant = JavaScriptBridge.eval("location.hostname", true)
		if h is String and h != "":
			_ip.text = h
	_ip.placeholder_text = Loc.t("방장 IP (예: 192.168.0.5)")
	_ip.custom_minimum_size = Vector2(110, 26)
	_ip.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_ip.add_theme_font_size_override("font_size", 11)
	_ip.add_theme_color_override("font_placeholder_color", Color(0.5, 0.47, 0.6))
	for st in ["normal", "focus", "read_only"]:
		var isb := StyleBoxFlat.new()
		isb.bg_color = Color(0.015, 0.01, 0.03, 0.95)
		isb.border_color = CY if st == "focus" else Color(0.4, 0.36, 0.55)
		isb.set_border_width_all(1)
		isb.set_corner_radius_all(2)
		isb.content_margin_left = 6
		isb.content_margin_right = 6
		isb.shadow_color = Color(CY.r, CY.g, CY.b, 0.3 if st == "focus" else 0.0)
		isb.shadow_size = 3 if st == "focus" else 0
		_ip.add_theme_stylebox_override(st, isb)
	_ip.text_submitted.connect(func(_t: String) -> void: _join())
	_ip.focus_entered.connect(_focus_sfx)
	row.add_child(_ip)
	_join_btn = TitleButton.new().setup(Loc.t("참가하기"), "", "door", MG)
	_join_btn.title_size = 12
	_join_btn.custom_minimum_size = Vector2(84, 26)
	_join_btn.pressed.connect(_join)
	_join_btn.focus_entered.connect(_focus_sfx)
	row.add_child(_join_btn)
	_ip.focus_neighbor_bottom = _ip.get_path_to(_join_btn) # 주소 칸에서 아래 → 참가하기
	# 새 버전 알림: 누르면 플랫폼에 맞게 업데이트 (Updater 가 상태를 들고 있어 화면을 다시 열어도 이어서 보인다)
	_upd_btn = _plaque(Loc.t("새 버전"), "", "update", Color(0.45, 0.95, 0.55), func() -> void: Updater.start())
	_upd_btn.title_size = 12
	_upd_btn.visible = false
	_upd_btn.focus_neighbor_top = _upd_btn.get_path_to(_join_btn) # 위 → 참가하기 (주소 칸 말고)
	Updater.changed.connect(_refresh_update)
	_refresh_update()
	# 게임 끄기 (웹은 탭을 닫으면 되므로 없음). 판 보상은 판이 끝날 때 이미 저장된다
	_quit_btn = TitleButton.new().setup(Loc.t("게임 나가기"), "", "door", Color(0.62, 0.58, 0.72))
	_quit_btn.title_size = 12
	_quit_btn.size = Vector2(92, 24)
	_quit_btn.pressed.connect(func() -> void:
		Save.save()
		get_tree().quit())
	_quit_btn.focus_entered.connect(_focus_sfx)
	_quit_btn.visible = not OS.has_feature("web")
	_main.add_child(_quit_btn) # 왼쪽 위 구석 (오른쪽 메뉴 줄은 방 목록이 늘면 꽉 차므로)
	_stats = TitleStats.new()
	_main.add_child(_stats)
	# 버전 표시 (사용자: "버전 표시도 해줘"). 첫 화면 왼쪽 위, 나가기 버튼 아래. 로비에서는 로비 제목 줄에 붙인다
	_ver_label = _label(_main, 9, Color(0.62, 0.58, 0.72))
	_ver_label.text = "v" + AppVersion.current()

	_lobby = VBoxContainer.new()
	_lobby.add_theme_constant_override("separation", 5)
	# 로비는 시작 스테이지 지도까지 들어가므로 위 KOKO 글자를 숨기고 위에서부터 쓴다
	_place(_lobby, Control.PRESET_CENTER_TOP, Vector2(-300, 8), Vector2(600, 300))
	_root.add_child(_lobby)
	var lt := _label(_lobby, 13, GD)
	lt.text = Loc.f("협동 로비 · v%s", AppVersion.current())
	lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_lobby_title = lt
	# 방장: 친구가 입력할 내 주소를 크게 보여 준다
	_my_ip = _label(_lobby, 14, CY, 3)
	_my_ip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_my_ip.hide()
	# 명단: 한 줄에 (4명이면 두 줄)
	_roster = _label(_lobby, 10, Color(0.9, 0.88, 0.97))
	_roster.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_roster.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var cl := _label(_lobby, 9, Color(0.7, 0.68, 0.8))
	cl.text = Loc.t("내 직업  (카드를 누르세요 · 마우스를 올리면 설명)")
	cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	# 직업 카드: 캐릭터 그림(2배, 고르면 움직임) + 이름·역할. 다른 사람이 고른 직업은 오른쪽 위에 P2 처럼
	var crow := HBoxContainer.new()
	crow.alignment = BoxContainer.ALIGNMENT_CENTER
	crow.add_theme_constant_override("separation", 4)
	_lobby.add_child(crow)
	_tip = ClassTip.new()
	_root.add_child(_tip)
	for cls: String in ClassDefs.ORDER:
		_class_btns.append(_class_card(crow, cls))
	var drow := HBoxContainer.new()
	drow.alignment = BoxContainer.ALIGNMENT_CENTER
	drow.add_theme_constant_override("separation", 4)
	_lobby.add_child(drow)
	var dl := _label(drow, 10, Color(0.7, 0.68, 0.8))
	dl.text = Loc.t("난이도 (방장이 정함)  ")
	for i in Game.DIFFS.size():
		var d: Dictionary = Game.DIFFS[i]
		var b := _button(drow, d.name, d.color, func() -> void: _lobby_pick_diff(i))
		b.custom_minimum_size = Vector2(64, 22)
		b.tooltip_text = Loc.f("경험치 ×%s", str(d.gem))
		b.add_theme_font_size_override("font_size", 10)
		_diff_btns.append(b)
	var gap := Control.new()
	gap.custom_minimum_size = Vector2(14, 0)
	drow.add_child(gap)
	var big := _button(drow, Loc.t("직업 자세히 보고 고르기 [C]"), CY, _open_class_pick)
	big.custom_minimum_size = Vector2(150, 22)
	big.add_theme_font_size_override("font_size", 10)
	# 시작 스테이지 (방장 저장 기준: 방장이 깬 스테이지 + 그다음 하나)
	_stage_hint = _label(_lobby, 10, Color(0.7, 0.68, 0.8))
	_stage_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_stage_picker = StagePicker.new()
	_stage_picker.custom_minimum_size = Vector2(0, 60)
	_stage_picker.show_record = false
	_lobby.add_child(_stage_picker)
	_stage_picker.setup(0, 1, 1, true, true)
	_stage_picker.changed.connect(func(n: int) -> void: Net.set_start_stage(n))
	var brow := HBoxContainer.new()
	brow.alignment = BoxContainer.ALIGNMENT_CENTER
	brow.add_theme_constant_override("separation", 8)
	_lobby.add_child(brow)
	_start_btn = _button(brow, Loc.t("시작하기"), GD, func() -> void: Net.start_game())
	_start_btn.custom_minimum_size = Vector2(120, 26)
	_button(brow, Loc.t("나가기"), Color(0.7, 0.68, 0.8), func() -> void:
		Net.leave()
		_show_main("")).custom_minimum_size = Vector2(80, 26)
	_lobby.hide()

	_meta_ui = MetaUi.new()
	_meta_ui.allow_bag = true
	_meta_ui.allow_skills = true
	add_child(_meta_ui)
	# 성장 화면의 '장비 가방' → 가방을 열고, 닫으면 성장 화면으로 돌아온다
	_meta_ui.want_bag.connect(func() -> void:
		_bag_from_growth = true
		_meta_ui.hide_ui()
		_armory.open_menu(0))
	_meta_ui.closed.connect(func() -> void:
		# 금화 표시를 새로 고친다
		get_tree().reload_current_scene())

	_armory = ArmoryUi.new()
	add_child(_armory)
	_armory.closed.connect(func() -> void:
		if _bag_from_growth:
			_bag_from_growth = false
			_meta_ui.open_ui(-2)
			return
		_root.show()
		_refresh_coins()
		_focus_first())

	_status = _label(_root, 10, Color(0.85, 0.82, 0.95))
	_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var ssb := StyleBoxFlat.new()
	ssb.bg_color = Color(0.03, 0.02, 0.06, 0.82)
	ssb.border_color = Color(0.5, 0.42, 0.7, 0.4)
	ssb.set_border_width_all(1)
	ssb.content_margin_left = 6
	ssb.content_margin_right = 6
	ssb.content_margin_top = 3
	ssb.content_margin_bottom = 3
	_status.add_theme_stylebox_override("normal", ssb)
	_refresh_coins()
	# 들어올 때: 검은 화면에서 밝아지고, 제목이 떠오르고, 버튼이 오른쪽에서 차례로 미끄러져 들어온다
	_fade = ColorRect.new()
	_fade.color = Color(0, 0, 0, 1)
	_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_fade)
	var tw := create_tween().set_parallel()
	tw.tween_property(_fade, "color:a", 0.0, 0.55)
	_logo.appear = 0.0
	tw.tween_property(_logo, "appear", 1.0, 0.8).set_delay(0.1).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	var i := 0
	for b in [_solo_btn, _growth_btn, _armory_btn, _host_btn]:
		b.appear = 0.0
		tw.tween_property(b, "appear", 1.0, 0.35).set_delay(0.2 + i * 0.07).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		i += 1
	for c: CanvasItem in [_join_panel, _stats]:
		c.modulate.a = 0.0
		tw.tween_property(c, "modulate:a", 1.0, 0.4).set_delay(0.5)
	tw.chain().tween_callback(_fade.hide)
	_root.resized.connect(_layout)
	_main.visibility_changed.connect(_on_mode)
	_lobby.visibility_changed.connect(_on_mode)
	_layout.call_deferred()
	_focus_first.call_deferred()


## 협동 로비의 직업 카드 하나
func _class_card(parent: Node, cls: String) -> Button:
	var d: Dictionary = ClassDefs.DEFS[cls]
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(94, 102)
	b.clip_contents = true
	b.set_meta("cls", cls)
	parent.add_child(b)
	var pt := ClassPortrait.new()
	pt.setup(cls, 2)
	pt.position = Vector2(0, 0)
	pt.size = Vector2(94, 80)
	b.add_child(pt)
	b.set_meta("portrait", pt)
	var nm := _label(b, 10, d.color)
	nm.text = d.name
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.position = Vector2(0, 74)
	nm.size = Vector2(94, 14)
	nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.set_meta("name", nm)
	var rl := _label(b, 8, Color(0.7, 0.68, 0.8))
	rl.text = "Lv %d · %s" % [Save.hero_level(cls), d.role]
	rl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	rl.position = Vector2(0, 88)
	rl.size = Vector2(94, 11)
	rl.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var badge := _label(b, 8, Color.WHITE)
	badge.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	badge.position = Vector2(2, 3)
	badge.size = Vector2(88, 11)
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.set_meta("badge", badge)
	b.pressed.connect(func() -> void:
		Net.choose_class(cls)
		if DisplayServer.is_touchscreen_available():
			_tip.show_for(cls, b.get_global_rect(), true))
	b.mouse_entered.connect(func() -> void: _tip.show_for(cls, b.get_global_rect()))
	b.mouse_exited.connect(func() -> void: _tip.hide_for(cls))
	return b


## 금화가 보이는 버튼과 기록 명판을 새로 쓴다
func _refresh_coins() -> void:
	var c: int = int(Save.data.coins)
	_growth_btn.badge = "%d" % c
	# 성장에서 지금 할 수 있는 일이 있으면 알림 점 + 한 줄
	var todo: Array[String] = []
	for cls: String in ClassDefs.ORDER:
		if Save.data.classes.has(cls) and Save.points_left(cls) > 0:
			todo.append("%s %d" % [Loc.t(ClassDefs.DEFS[cls].name), Save.points_left(cls)])
	var altar := false
	for d: Dictionary in Meta.SANCT:
		var r := Save.sanct_rank(d.id)
		if r < int(d.max) and c >= Meta.sanct_cost(d.id, r):
			altar = true
	_growth_btn.dot = not todo.is_empty() or altar
	if not todo.is_empty():
		_growth_btn.sub = Loc.t("스킬 포인트: ") + ", ".join(todo)
	elif altar:
		_growth_btn.sub = Loc.t("올릴 수 있는 제단이 있습니다")
	else:
		_growth_btn.sub = Loc.t("스킬트리 · 성소 · 장비")
	var n := Save.bag_used()
	_armory_btn.badge = "%d / %d" % [n, Equipment.BAG_MAX]
	var over := n > Equipment.BAG_MAX
	_armory_btn.warn = over
	var mail := Save.mail_items().size()
	_armory_btn.sub = (Loc.t("넘침: 팔아서 비우세요") if over else Loc.f("우편함에 장비 %d개 · 받아 가세요", mail) if mail > 0
		else Loc.t("해골 금화 상점 · 장비 가방"))
	_armory_btn.warn = over or mail > 0
	var note := ""
	if OS.has_feature("web") and not OS.is_userfs_persistent():
		note = Loc.t("(이 브라우저는 저장이 남지 않습니다)")
	_stats.set_parts(_record_parts(), note)


## 기록 명판 칸: 판 · 승리 · 최고 스테이지 · 최고 시간 · 레벨 높은 직업 셋
func _record_parts() -> Array:
	var st: Dictionary = Save.data.get("stats", {}) if Save.data.get("stats", {}) is Dictionary else {}
	var t := int(float(st.get("best_time", 0.0)))
	var parts: Array = [
		{"icon": "runs", "name": Loc.t("판"), "value": "%d" % int(st.get("runs", 0))},
		{"icon": "wins", "name": Loc.t("승리"), "value": "%d" % int(st.get("wins", 0))},
		{"icon": "stage", "name": Loc.t("최고 스테이지"), "value": "%d" % int(st.get("best_stage", 0))},
		{"icon": "time", "name": Loc.t("최고"), "value": "%d:%02d" % [t / 60, t % 60]},
	]
	var lv: Array = []
	for cls: String in ClassDefs.ORDER:
		var l := _class_level(cls)
		if l > 1:
			lv.append([l, cls])
	lv.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	for i in mini(lv.size(), 3):
		var d: Dictionary = ClassDefs.DEFS[lv[i][1]]
		parts.append({"icon": "cls", "name": d.name, "value": "Lv%d" % lv[i][0], "color": d.color})
	return parts


## 캐릭터 레벨 (판에서 키운 것). 예전 직업 숙련 레벨은 이제 쓰지 않는다 (2026-12-10 트리 합치기)
func _class_level(cls: String) -> int:
	return Save.hero_level(cls)


## 첫 화면 명판 버튼 하나 (오른쪽 메뉴 줄)
func _plaque(t: String, sub: String, icon: String, c: Color, cb: Callable) -> TitleButton:
	var b := TitleButton.new().setup(t, sub, icon, c)
	b.custom_minimum_size = Vector2(0, 36)
	b.pressed.connect(func() -> void: Sfx.play("select"))
	b.pressed.connect(cb)
	b.focus_entered.connect(_focus_sfx)
	_col.add_child(b)
	return b


## 터치 화면 (맥에서 시험할 때는 --touch)
func _is_touch() -> bool:
	return DisplayServer.is_touchscreen_available() or "--touch" in OS.get_cmdline_user_args()


func _focus_sfx() -> void:
	if _sfx_ok:
		Sfx.play("select", -7.0)


## 첫 화면의 첫 버튼(혼자 하기)을 고른 상태로 (소리 없이). 터치 화면은 고름 표시 없이 둔다
func _focus_first(force := false) -> void:
	if _main == null or not _main.is_visible_in_tree() or not _root.is_visible_in_tree():
		_sfx_ok = true
		return
	if force or not _is_touch():
		_sfx_ok = false
		_solo_btn.grab_focus()
	_sfx_ok = true


## 화면 크기에 맞춰 자리 잡기. 기준은 640×360 (휴대폰 가로는 844×390 쯤), 남는 높이는 가운데로 모은다.
## 왼쪽: 제목 + 모닥불 둘레 영웅 / 오른쪽: 명판 버튼 + 참가 칸 / 아래: 기록 명판
func _layout() -> void:
	if _root == null or _col == null:
		return
	var w := _root.size.x
	var h := _root.size.y
	var touch := _is_touch()
	_join_btn.custom_minimum_size.y = 30.0 if touch else 26.0
	var ub_full := 38.0 if touch else 32.0
	_upd_btn.custom_minimum_size.y = ub_full
	_ip.custom_minimum_size.y = _join_btn.custom_minimum_size.y
	# 버튼 높이: 터치·넉넉한 화면은 40, 방 목록·알림까지 들어가야 하면 36 → 32 로 줄인다 (아래 기록 명판과 겹치지 않게)
	# 그래도 넘치면 (새 버전 알림까지 있을 때) 알림을 한 줄로 → 버튼 28 → 줄 간격 4
	var btns: Array[TitleButton] = [_solo_btn, _growth_btn, _armory_btn, _host_btn]
	var nb := 0
	var cur := 0.0
	for b in btns:
		if b.visible:
			nb += 1
			cur = b.custom_minimum_size.y
	var nkids := 0
	for c in _col.get_children():
		if c is Control and c.visible:
			nkids += 1
	var ch := _col.get_combined_minimum_size().y + (nkids - 1) * (6.0 - float(_col.get_theme_constant("separation")))
	var bh := 32.0
	for want: float in [40.0, 36.0]:
		if want > 36.0 and not (touch or h >= 390.0):
			continue
		if ch + nb * (want - cur) <= h - 40.0:
			bh = want
			break
	ch += nb * (bh - cur)
	var compact := false
	var sep := 6
	if ch > h - 40.0 and _upd_btn.visible:
		compact = true
		var ub_small := 30.0 if touch else 24.0
		ch -= ub_full - ub_small
		_upd_btn.custom_minimum_size.y = ub_small
	if ch > h - 40.0:
		ch -= nb * (bh - 28.0)
		bh = 28.0
	if ch > h - 40.0:
		ch -= (nkids - 1) * 2.0
		sep = 4
	_col.add_theme_constant_override("separation", sep)
	for b in btns:
		b.custom_minimum_size.y = bh
	if compact != _upd_compact:
		_upd_compact = compact
		_refresh_update()
	var cw := clampf(w * 0.37, 232.0, 300.0)
	var mr := clampf(w * 0.045, 16.0, 56.0)
	var cx := w - cw - mr
	var oy := maxf(0.0, (h - 360.0) * 0.5)
	var top := maxf(10.0, (h - 30.0 - ch) * 0.5)
	_col.position = Vector2(cx, top).round()
	_col.size = Vector2(cw, ch)
	# 왼쪽 무대
	var lcx := (cx - 6.0) * 0.5
	var lw := minf(cx - 8.0, 360.0)
	_logo.position = Vector2(lcx - lw * 0.5, oy + 6.0).round()
	_logo.size = Vector2(lw, 112.0)
	_bg.wall_y = oy + 118.0
	_bg.camp = Vector2(lcx + 18.0, h - oy - 68.0).round()
	_quit_btn.position = Vector2(8, 8)
	_quit_btn.size = Vector2(92, 24)
	_ver_label.position = Vector2(12, 36) if _quit_btn.visible else Vector2(12, 10)
	_stats.position = Vector2(10, h - 27.0)
	_stats.size = Vector2(w - 20.0, 20.0)
	# 알림 줄: 첫 화면은 참가 칸 맨 아래 (접속 실패 같은 협동 알림이 대부분), 로비는 화면 아래 가운데 (예전 자리)
	var in_panel := not _lobby.visible
	var want_parent: Node = _join_panel.get_child(0) if in_panel else _root
	if _status.get_parent() != want_parent:
		_status.get_parent().remove_child(_status)
		want_parent.add_child(_status)
		if not in_panel:
			_root.move_child(_status, _fade.get_index())
		_layout.call_deferred()
	if not in_panel:
		_status.position = Vector2(w * 0.5 - 300.0, h - 46.0)
		_status.size = Vector2(600, 0)


## 새 버전 알림 명판을 Updater 상태에 맞춘다
func _refresh_update() -> void:
	if _upd_btn == null:
		return
	var ver := AppVersion.pretty(Updater.latest)
	var was := _upd_btn.visible
	_upd_btn.disabled = false
	_upd_btn.warn = false
	_upd_btn.badge = ""
	match Updater.state:
		Updater.St.AVAILABLE:
			_upd_btn.title = Loc.f("새 버전 %s", ver)
			_upd_btn.badge = Loc.t("업데이트")
			match Updater.mode:
				"replace":
					_upd_btn.sub = Loc.t("나왔어요 · 누르면 받고 다시 시작")
				"android":
					_upd_btn.sub = Loc.t("나왔어요 · 누르면 새 APK 받기")
				_:
					_upd_btn.sub = Loc.t("나왔어요 · 누르면 받는 곳 열기")
		Updater.St.DOWNLOADING:
			_upd_btn.title = Loc.f("내려받는 중 %d%%", int(Updater.progress * 100.0))
			_upd_btn.sub = Loc.f("%s · %d MB · 그동안 놀아도 돼요", [ver, int(Updater.asset_size / 1048576.0 + 0.5)])
			_upd_btn.disabled = true
		Updater.St.READY, Updater.St.RESTARTING:
			_upd_btn.title = Loc.t("다시 시작합니다…")
			_upd_btn.sub = Loc.f("새 버전 %s 로 바꾸는 중", ver)
			_upd_btn.disabled = true
		Updater.St.OPENED:
			_upd_btn.title = Loc.f("새 버전 %s", ver)
			_upd_btn.sub = Updater.note
			_upd_btn.badge = Loc.t("다시")
		Updater.St.FAILED:
			_upd_btn.title = Loc.t("업데이트하지 못했어요")
			_upd_btn.sub = Updater.note
			_upd_btn.badge = Loc.t("다시")
			_upd_btn.warn = true
	if _upd_compact:
		# 한 줄: 안내가 있으면 그것을 제목으로
		if Updater.state in [Updater.St.OPENED, Updater.St.FAILED]:
			_upd_btn.title = Updater.note
		_upd_btn.sub = ""
	_upd_btn.visible = Updater.state not in [Updater.St.IDLE, Updater.St.CHECKING, Updater.St.NONE]
	if _upd_btn.visible != was:
		if _upd_btn.visible:
			_upd_btn.appear = 0.0
			create_tween().tween_property(_upd_btn, "appear", 1.0, 0.35).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
		_layout.call_deferred()


## 첫 화면 ↔ 로비가 바뀔 때: 영웅·모닥불과 배경 어둡게 하기를 맞춘다
func _on_mode() -> void:
	if _bg == null:
		return
	_bg.camp_on = _main.visible
	_lobby_dim.visible = _lobby.visible
	_layout.call_deferred()


func _process(_delta: float) -> void:
	if _status != null:
		if _status.text != _status_last:
			_status_last = _status.text
			_status.visible = _status.text != ""
			_layout.call_deferred() # 알림 줄 수가 바뀌면 메뉴 줄 높이가 바뀐다
		if _status.visible and not (_status.get_parent() is Container):
			_status.size = Vector2(_status.size.x, 0) # 글줄 수가 바뀌면 높이를 맞춘다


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
	_title.show()
	_main.show()
	_status.text = msg
	Discovery.start_search()
	_focus_first()


func _refresh_rooms() -> void:
	if _rooms_box == null:
		return
	# 고른 방 줄이 지워지면 포커스가 사라지므로, 다시 만든 뒤 돌려준다
	var fo := get_viewport().gui_get_focus_owner()
	var had_focus := fo != null and _rooms_box.is_ancestor_of(fo)
	for c in _rooms_box.get_children():
		c.queue_free()
	var ips: Array = Discovery.rooms.keys()
	ips.sort()
	_rooms_title.text = Loc.f("같은 네트워크의 방 %d개", ips.size()) if not ips.is_empty() else Loc.t("같은 네트워크의 방을 찾는 중...")
	var first: Button = null
	for ip: String in ips:
		var r: Dictionary = Discovery.rooms[ip]
		var full: bool = r.playing or r.count >= r.max
		var txt := Loc.f("%s  ·  %d/%d명%s", [r.name, r.count, r.max, Loc.t("  (게임 중)") if r.playing else ""])
		var b := _room_row(txt, full, func() -> void:
			_ip.text = ip
			_join())
		if first == null and not full:
			first = b
	if had_focus:
		_sfx_ok = false
		(first if first != null else _join_btn).grab_focus()
		_sfx_ok = true
	_layout.call_deferred()
	if _auto_discover and not ips.is_empty() and _main.visible:
		_auto_discover = false
		print("[menu] discovered room at %s, joining" % ips[0])
		_ip.text = ips[0]
		_join()


## 참가 칸의 방 한 줄: 누르면 그 방에 참가. 가득 찼거나 게임 중이면 흐리게
func _room_row(txt: String, full: bool, cb: Callable) -> Button:
	var b := Button.new()
	b.text = txt
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	b.focus_mode = Control.FOCUS_ALL
	b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	b.custom_minimum_size = Vector2(0, 28 if _is_touch() else 24)
	b.add_theme_font_size_override("font_size", 11)
	b.add_theme_color_override("font_color", CY if not full else Color(0.5, 0.5, 0.6))
	b.add_theme_color_override("font_hover_color", Color(0.85, 1.0, 1.0))
	b.add_theme_color_override("font_focus_color", Color(0.85, 1.0, 1.0))
	b.add_theme_color_override("font_disabled_color", Color(0.45, 0.45, 0.55))
	for st in ["normal", "hover", "pressed", "disabled", "focus"]:
		var sb := StyleBoxFlat.new()
		var on: bool = st in ["hover", "focus", "pressed"]
		sb.bg_color = Color(0.06, 0.16, 0.2, 0.95) if on else Color(0.05, 0.045, 0.09, 0.9)
		sb.border_color = CY if on else Color(0.3, 0.32, 0.45)
		sb.set_border_width_all(1)
		sb.border_width_left = 3
		sb.set_corner_radius_all(2)
		sb.content_margin_left = 8
		sb.content_margin_right = 6
		if st == "focus":
			sb.draw_center = false
		b.add_theme_stylebox_override(st, sb)
	b.disabled = full
	b.pressed.connect(cb)
	b.focus_entered.connect(_focus_sfx)
	b.mouse_entered.connect(func() -> void:
		if not b.disabled and not (get_viewport().gui_get_focus_owner() is LineEdit):
			b.grab_focus())
	_rooms_box.add_child(b)
	return b


# ---------------------------------------------------------------- 동작

func _open_growth(tab := -1) -> void:
	_root.hide()
	_meta_ui.open_ui(tab)


## 상점 · 가방 (해골 금화 상점과 장비 가방). 우편함에 받을 것이 있고 가방에 자리가 있으면 우편함부터
func _open_armory(tab := 0) -> void:
	_root.hide()
	if tab == 0 and not Save.mail_items().is_empty() and not Save.bag_full():
		tab = 2
	_armory.open_menu(tab)


func _solo() -> void:
	Discovery.stop_search()
	Net.leave()
	get_tree().change_scene_to_file(Net.GAME_SCENE)


func _host() -> void:
	Discovery.stop_search()
	var err := Net.host(_port)
	if err != OK:
		_show_main(Loc.f("방을 만들지 못했습니다 (포트 %d 사용 중?)", Net.DEFAULT_PORT))
		return
	# 내 직업과 성장을 명단에 올린다 (모두 올려야 시작할 수 있다)
	Net.choose_class(_cli_class if _cli_class != "" else String(Save.data.last_class))
	_show_lobby(true)


## 로비 화면 열기 (방장: 내 주소를 크게, 참가자: 방장이 시작하기를 기다림)
func _show_lobby(as_host: bool) -> void:
	Net.to_lobby = false
	_main.hide()
	_title.hide()
	_lobby.show()
	if as_host:
		# 방장: '협동 로비' 대신 친구가 입력할 내 주소를 크게 (한 줄에)
		_my_ip.text = Loc.f("협동 로비 · 방 주소: %s   · v%s", [_local_ips(), AppVersion.current()])
		_my_ip.show()
		_lobby_title.hide()
		_status.text = Loc.t("친구는 첫 화면의 방 목록에서 이 방을 누르거나, 위 주소를 입력하고 참가하기를 누르면 됩니다")
	else:
		_my_ip.hide()
		_lobby_title.show()
		_start_btn.hide()
	_refresh_lobby()


func _join() -> void:
	var addr := _ip.text.strip_edges()
	if addr == "":
		return
	Discovery.stop_search()
	var err := Net.join(addr, _port)
	if err != OK:
		_show_main(Loc.t("접속을 시작하지 못했습니다"))
		return
	_show_lobby(false)
	_status.text = Loc.f("%s 에 접속하는 중...", addr)


func _on_joined() -> void:
	_status.text = Loc.t("접속했습니다. 방장이 시작하기를 기다립니다")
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
		lines.append("%s%s %s%s" % [r.name, Loc.t("(방장)") if id == 1 else "", d.name, "" if r.has("meta") else Loc.t(" (준비 중)")])
	_roster.text = "   ·   ".join(lines) if not lines.is_empty() else Loc.t("연결 중...")
	var mine: Dictionary = Net.roster.get(Net.my_id(), {})
	for b in _class_btns:
		var cls: String = b.get_meta("cls")
		var on: bool = mine.get("class", "") == cls
		var col: Color = ClassDefs.DEFS[cls].color
		(b.get_meta("portrait") as ClassPortrait).active = on
		var nm: Label = b.get_meta("name")
		nm.label_settings.font_color = col if on else col.darkened(0.35)
		# 다른 사람(나 말고)이 고른 직업: P2 처럼
		var who: Array[String] = []
		for id in ids:
			if id != Net.my_id() and String(Net.roster[id].get("class", "")) == cls:
				who.append(String(Net.roster[id].name))
		(b.get_meta("badge") as Label).text = " ".join(who)
		for st in ["normal", "hover", "pressed"]:
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(col.r * 0.25, col.g * 0.25, col.b * 0.3, 0.95) if on else (Color(0.12, 0.1, 0.19, 0.95) if st == "hover" else Color(0.07, 0.06, 0.12, 0.95))
			sb.border_color = col if (on or st == "hover") else col.darkened(0.6)
			sb.set_border_width_all(3 if on else (2 if st == "hover" else 1))
			sb.set_corner_radius_all(6)
			sb.shadow_color = Color(col.r, col.g, col.b, 0.4 if on else 0.0)
			sb.shadow_size = 6 if on else 0
			b.add_theme_stylebox_override(st, sb)
	_start_btn.visible = Net.is_authority()
	_start_btn.disabled = not Net.everyone_ready()
	# 난이도: 방장 저장의 시작 스테이지 별로 잠금 (잠긴 것은 흐리게, 누를 수 없음)
	var lst: Array = Net.lobby.get("stars", []) if Net.lobby.get("stars", []) is Array else []
	var ss := int(Net.lobby.get("start_stage", 1))
	var hlv := int(Net.lobby.get("host_lv", 1))
	var dmax := Save.max_diff_lv(lst, ss, hlv)
	for i in _diff_btns.size():
		var locked := i > dmax
		_diff_btns[i].modulate = Color(1, 1, 1, 0.3) if locked else (Color.WHITE if Net.lobby.get("difficulty", 1) == i else Color(0.5, 0.5, 0.6))
		_diff_btns[i].disabled = not Net.is_authority() # 잠긴 것도 누르면 까닭을 띄운다 (_lobby_pick_diff)
		_diff_btns[i].tooltip_text = Loc.f("경험치 ×%s", str(Game.DIFFS[i].gem)) + \
			(Loc.t("\n잠김: 방장 ") + Save.diff_reason(lst, i, ss, hlv) if locked else "")
	var host := Net.is_authority()
	var mx := int(Net.lobby.get("max_stage", 1))
	_stage_picker.read_only = not host
	_stage_picker.party = maxi(Net.roster.size(), 1)
	_stage_picker.stars = lst
	_stage_picker.hero_lv = hlv
	_stage_picker.set_state(int(Net.lobby.get("best", mx - 1)), mx, int(Net.lobby.get("start_stage", 1)))
	_stage_hint.text = Loc.t("시작 스테이지  (방장이 고름 · ←→ / 클릭)") if host else Loc.t("시작 스테이지  (방장이 고릅니다)")
	if Net.is_authority() and _wait > 0 and Net.roster.size() >= _wait and Net.everyone_ready():
		_wait = 0
		get_tree().create_timer(2.0).timeout.connect(func() -> void: Net.start_game())


## 로비 난이도 버튼 (방장). 잠긴 것은 까닭을 가운데에 띄운다 (2026-12-12 사용자: 레벨이 안 되면 메시지를 잘 띄워줘. 툴팁은 터치에서 안 보인다)
func _lobby_pick_diff(i: int) -> void:
	var lst: Array = Net.lobby.get("stars", []) if Net.lobby.get("stars", []) is Array else []
	var ss := int(Net.lobby.get("start_stage", 1))
	var hlv := int(Net.lobby.get("host_lv", 1))
	if i > Save.max_diff_lv(lst, ss, hlv):
		var need := Save.req_level(i)
		var msg := (Loc.f("%s 잠김: 방장 캐릭터 Lv %d 필요\n지금 Lv %d · %d레벨 더 올리면 열립니다", [Game.DIFFS[i].name, need, hlv, need - hlv])) \
			if i <= Save.max_diff_in(lst, ss) and hlv < need else Loc.f("%s 잠김: 방장 %s", [Game.DIFFS[i].name, Save.diff_reason(lst, i, ss, hlv)])
		_warn(msg)
		return
	Net.set_difficulty(i)


var _warn_box: PanelContainer
var _warn_label: Label
var _warn_tw: Tween


func _warn(msg: String) -> void:
	if _warn_box == null:
		_warn_box = PanelContainer.new()
		var sb := StyleBoxFlat.new()
		sb.bg_color = Color(0.12, 0.04, 0.06, 0.95)
		sb.border_color = Color(1.0, 0.45, 0.45)
		sb.set_border_width_all(2)
		sb.set_corner_radius_all(6)
		sb.set_content_margin_all(10)
		_warn_box.add_theme_stylebox_override("panel", sb)
		_warn_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_warn_label = _label(_warn_box, 12, Color(1.0, 0.85, 0.85))
		_warn_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_warn_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_warn_label.custom_minimum_size = Vector2(360, 0)
		_root.add_child(_warn_box)
	Sfx.play("select", -8.0)
	_warn_label.text = msg
	_warn_box.reset_size()
	var h := _warn_box.get_combined_minimum_size().y
	_warn_box.set_anchors_preset(Control.PRESET_CENTER)
	_warn_box.offset_left = -190
	_warn_box.offset_right = 190
	_warn_box.offset_top = -h * 0.5
	_warn_box.offset_bottom = h * 0.5
	_warn_box.modulate.a = 1.0
	_warn_box.show()
	_root.move_child(_warn_box, -1)
	if _warn_tw != null:
		_warn_tw.kill()
	_warn_tw = create_tween()
	_warn_tw.tween_interval(2.6)
	_warn_tw.tween_property(_warn_box, "modulate:a", 0.0, 0.5)
	_warn_tw.tween_callback(_warn_box.hide)


## 혼자 하기와 같은 큰 직업 선택 화면을 로비 위에 연다. 고르면 명단에 올린다.
var _class_pick: ClassSelectUi


func _open_class_pick() -> void:
	if _class_pick == null:
		_class_pick = ClassSelectUi.new()
		add_child(_class_pick)
		_class_pick.set_lobby_mode()
		_class_pick.chosen.connect(func(cls: String) -> void:
			_stage_picker.keys = true
			Net.choose_class(cls)
			Sfx.play("levelup"))
		_class_pick.back.connect(func() -> void: _stage_picker.keys = true)
	_stage_picker.keys = false
	var mine: Dictionary = Net.roster.get(Net.my_id(), {})
	_class_pick.open(String(mine.get("class", Save.data.last_class)))


var _credits: CreditsUi


func _open_credits() -> void:
	if _credits == null:
		_credits = CreditsUi.new()
		add_child(_credits)
		_credits.closed.connect(func() -> void: _focus_first())
	Sfx.play("select")
	_credits.open_ui()


## 뒤로 (Esc, 안드로이드 뒤로 버튼): 열린 창을 닫고, 로비면 나간다
func _go_back() -> bool:
	if _credits != null and _credits.is_open():
		_credits.close_ui()
		return true
	if _armory != null and _armory.is_open():
		_armory.close_ui()
		return true
	if _meta_ui != null and _meta_ui.is_open():
		_meta_ui.close_ui()
		return true
	if _class_pick != null and _class_pick._open:
		_class_pick._go_back()
		return true
	if _lobby != null and _lobby.is_visible_in_tree():
		Net.leave()
		_show_main("")
		return true
	return false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_go_back()


func _unhandled_input(ev: InputEvent) -> void:
	# 첫 화면에서 아무것도 고르지 않았을 때(터치로 시작했거나 마우스로 빈 곳을 누름) 위아래·확인 키를 누르면 첫 버튼부터
	if _main != null and _main.is_visible_in_tree() and get_viewport().gui_get_focus_owner() == null:
		for act in ["ui_up", "ui_down", "ui_focus_next", "ui_focus_prev", "ui_accept"]:
			if ev.is_action_pressed(act):
				_focus_first(true)
				get_viewport().set_input_as_handled()
				return
	if ev is InputEventKey and ev.pressed and not ev.echo and ev.physical_keycode == KEY_ESCAPE:
		if _go_back():
			get_viewport().set_input_as_handled()
		return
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
