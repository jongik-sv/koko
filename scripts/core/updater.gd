extends Node
## 자동 업데이트 (autoload: Updater)
##
## 첫 화면이 열릴 때 (실행마다 한 번) GitHub 릴리스 목록을 보고, 지금 버전보다 새 릴리스가 있으면
## 첫 화면에 알림 명판을 띄운다 (scripts/ui/menu.gd). 누르면 플랫폼마다:
##   윈도: 새 KOKO-windows.exe 를 실행 파일 옆에 내려받고, 게임이 꺼지면 바꿔 끼우고 다시 켜는 .cmd 를 돌린 뒤 끈다
##   맥:   새 KOKO-mac.zip 을 내려받고, 게임이 꺼지면 KOKO.app 을 통째로 바꾸고 다시 여는 sh 를 돌린 뒤 끈다
##   안드로이드: 브라우저로 새 APK 를 받게 한다 (받은 파일을 눌러 설치)
##   웹: 확인하지 않는다 (늘 맥이 최신을 띄워 줌)
## 바꿔 끼울 수 없으면 (에디터 실행, 쓸 수 없는 폴더, 이 플랫폼 파일이 릴리스에 없음) 릴리스 페이지를 연다.
## 실패는 조용히 [update] 로그만 남긴다. 게임은 막지 않는다.
##
## 시험 인자: --fake-version=0.4.0 (그 버전인 척), --no-update-check (확인 안 함),
##   --update-from-file=zip (맥: 내려받는 대신 이 zip 으로 바꿔 끼우기), --update-now (찾으면 바로 누른 것처럼)

signal changed

enum St { IDLE, CHECKING, NONE, AVAILABLE, DOWNLOADING, READY, RESTARTING, OPENED, FAILED }

const REPO := "jongik-sv/koko"
const API := "https://api.github.com/repos/" + REPO + "/releases?per_page=10"
const PAGE := "https://github.com/" + REPO + "/releases"
const MENU_SCENE := "res://scenes/menu/menu.tscn"
const STALL_SEC := 30.0 # 이만큼 한 바이트도 안 오면 멈춘 것으로 본다

var state := St.IDLE
var latest := "" # 새 릴리스 태그 (예: v0.5.1)
var page_url := PAGE # 그 릴리스 페이지
var asset_url := "" # 이 플랫폼 파일 주소 (없으면 "")
var asset_size := 0
var progress := 0.0 # 0 → 1
var note := "" # 한 줄 안내 (실패 이유 등)
var mode := "" # 누르면 할 일: replace (바꿔 끼우기) · android (APK 받기) · page (릴리스 페이지 열기)

var _checked := false
var _http: HTTPRequest
var _dl: HTTPRequest
var _dl_path := ""
var _last_bytes := -1
var _stall := 0.0
var _local_zip := ""
var _auto := false


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--update-from-file="):
			_local_zip = a.get_slice("=", 1)
		elif a == "--update-now":
			_auto = true
	# 지난번 윈도 업데이트가 중간에 멈췄으면 남은 파일 치우기
	if OS.has_feature("windows") and OS.has_feature("template"):
		var left := OS.get_executable_path() + ".new"
		if FileAccess.file_exists(left):
			DirAccess.remove_absolute(left)


## 이번 실행에서 확인해도 되는가: 웹·화면 없는 실행·자동 시험·협동 시험 인자는 안 함
func can_check() -> bool:
	if OS.has_feature("web") or DisplayServer.get_name() == "headless":
		return false
	for a in OS.get_cmdline_user_args():
		if a in ["--no-update-check", "--smoke", "--autoplay", "--host", "--discover"] \
				or a.begins_with("--join=") or a.begins_with("--wait="):
			return false
	return true


## 첫 화면에서 부른다. 실행마다 한 번만 실제로 묻는다
func check() -> void:
	if _checked or not can_check():
		return
	_checked = true
	_http = HTTPRequest.new()
	_http.timeout = 8.0
	_http.use_threads = true
	add_child(_http)
	_http.request_completed.connect(_on_list)
	var err := _http.request(API, ["Accept: application/vnd.github+json", "User-Agent: KOKO-game"])
	if err != OK:
		print("[update] check request failed err=%d" % err)
		return
	_set_state(St.CHECKING)
	print("[update] checking (current %s)" % AppVersion.current())


func _on_list(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray) -> void:
	_http.queue_free()
	_http = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		print("[update] check failed result=%d http=%d" % [result, code])
		_set_state(St.NONE)
		return
	var list: Variant = JSON.parse_string(body.get_string_from_utf8())
	if not (list is Array):
		print("[update] check failed: bad json")
		_set_state(St.NONE)
		return
	var best: Dictionary = {}
	for r: Variant in list:
		if not (r is Dictionary) or r.get("draft", false) or AppVersion.parse(String(r.get("tag_name", ""))).is_empty():
			continue
		if best.is_empty() or AppVersion.compare(String(r.tag_name), String(best.tag_name)) > 0:
			best = r
	var cur := AppVersion.current()
	if best.is_empty() or AppVersion.compare(String(best.tag_name), cur) <= 0:
		print("[update] up to date (current %s, newest %s)" % [cur, best.get("tag_name", "-")])
		_set_state(St.NONE)
		return
	latest = String(best.tag_name)
	page_url = String(best.get("html_url", PAGE))
	var want := _asset_name()
	for a: Variant in best.get("assets", []):
		if a is Dictionary and String(a.get("name", "")) == want and String(a.get("state", "uploaded")) == "uploaded":
			asset_url = String(a.get("browser_download_url", ""))
			asset_size = int(a.get("size", 0))
	mode = _pick_mode()
	print("[update] new version %s (current %s) asset=%s size=%d mode=%s" % [latest, cur, want if asset_url != "" else "none", asset_size, mode])
	_set_state(St.AVAILABLE)
	if _auto:
		start.call_deferred()


## 이 플랫폼이 받을 릴리스 파일 이름
func _asset_name() -> String:
	if OS.has_feature("windows"):
		return "KOKO-windows.exe"
	if OS.has_feature("macos"):
		return "KOKO-mac.zip"
	if OS.has_feature("android"):
		return "KOKO-android.apk"
	return ""


func _pick_mode() -> String:
	if OS.has_feature("android"):
		return "android" if asset_url != "" else "page"
	if not OS.has_feature("template"):
		print("[update] editor run, not replacing (opens release page)")
		return "page"
	if OS.has_feature("windows"):
		return "replace" if asset_url != "" and _win_writable() else "page"
	if OS.has_feature("macos"):
		return "replace" if (asset_url != "" or _local_zip != "") and _mac_bundle() != "" else "page"
	return "page"


## 명판을 눌렀을 때
func start() -> void:
	match state:
		St.AVAILABLE, St.FAILED, St.OPENED:
			pass
		_:
			return
	match mode:
		"android":
			OS.shell_open(asset_url)
			note = Loc.t("받은 파일을 눌러 설치하세요")
			_set_state(St.OPENED)
		"replace":
			_download()
		_:
			OS.shell_open(page_url)
			note = Loc.t("새 파일을 받아 지금 것과 바꿔 주세요")
			_set_state(St.OPENED)


# ---------------------------------------------------------------- 내려받기

func _download() -> void:
	if _local_zip != "":
		print("[update] using local file %s" % _local_zip)
		_dl_path = _local_zip
		_set_state(St.READY)
		return
	if OS.has_feature("windows"):
		_dl_path = OS.get_executable_path() + ".new"
	else:
		DirAccess.make_dir_recursive_absolute(_work_dir())
		_dl_path = _work_dir().path_join("download.zip")
	if FileAccess.file_exists(_dl_path):
		DirAccess.remove_absolute(_dl_path)
	_dl = HTTPRequest.new()
	_dl.use_threads = true
	_dl.download_file = _dl_path
	_dl.download_chunk_size = 256 * 1024
	_dl.max_redirects = 10
	add_child(_dl)
	_dl.request_completed.connect(_on_downloaded)
	var err := _dl.request(asset_url, ["User-Agent: KOKO-game", "Accept: application/octet-stream"])
	if err != OK:
		_fail(Loc.t("내려받기를 시작하지 못했어요"), "download request err=%d" % err)
		return
	progress = 0.0
	_last_bytes = -1
	_stall = 0.0
	_set_state(St.DOWNLOADING)
	print("[update] downloading %s -> %s" % [asset_url, _dl_path])


func _process(delta: float) -> void:
	if state == St.DOWNLOADING and _dl != null:
		var got := _dl.get_downloaded_bytes()
		if got != _last_bytes:
			_last_bytes = got
			_stall = 0.0
			var p := clampf(float(got) / maxf(float(asset_size), 1.0), 0.0, 1.0)
			if int(p * 100.0) != int(progress * 100.0):
				progress = p
				changed.emit()
		else:
			_stall += delta
			if _stall > STALL_SEC:
				_dl.cancel_request()
				_dl.queue_free()
				_dl = null
				_fail(Loc.t("내려받기가 멈췄어요. 다시 눌러 보세요"), "download stalled at %d bytes" % got)
	elif state == St.READY and _in_menu():
		_apply()


func _on_downloaded(result: int, code: int, _headers: PackedStringArray, _body: PackedByteArray) -> void:
	_dl.queue_free()
	_dl = null
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_fail(Loc.t("내려받지 못했어요. 인터넷을 확인하고 다시 눌러 보세요"), "download failed result=%d http=%d" % [result, code])
		return
	var f := FileAccess.open(_dl_path, FileAccess.READ)
	var n := f.get_length() if f != null else -1
	f = null
	if n != asset_size:
		_fail(Loc.t("받은 파일 크기가 맞지 않아요. 다시 눌러 보세요"), "size mismatch got=%d want=%d" % [n, asset_size])
		return
	print("[update] downloaded %d bytes" % n)
	progress = 1.0
	_set_state(St.READY) # 판 중이면 첫 화면으로 돌아올 때까지 기다린다 (_process)


func _fail(msg: String, why: String) -> void:
	print("[update] " + why)
	if _dl_path != "" and _dl_path != _local_zip and FileAccess.file_exists(_dl_path):
		DirAccess.remove_absolute(_dl_path)
	note = msg
	_set_state(St.FAILED)


## 혼자 하기·협동 판 중에는 끄지 않는다. 첫 화면(협동 로비 아님)으로 돌아오면 바꿔 끼운다
func _in_menu() -> bool:
	var s := get_tree().current_scene
	return s != null and s.scene_file_path == MENU_SCENE and not Net.is_online()


# ---------------------------------------------------------------- 바꿔 끼우기

func _apply() -> void:
	var ok := false
	if OS.has_feature("windows"):
		ok = _apply_windows()
	elif OS.has_feature("macos"):
		ok = _apply_mac()
	if not ok:
		mode = "page"
		_fail(Loc.t("자동으로 바꾸지 못했어요. 누르면 받는 곳을 열어요"), "apply failed")
		return
	_set_state(St.RESTARTING)
	print("[update] restarting")
	get_tree().create_timer(0.8).timeout.connect(func() -> void:
		Save.save()
		get_tree().quit())


## 윈도: 실행 파일 폴더에 쓸 수 있는가 (내려받을 .new 를 미리 만들어 본다)
func _win_writable() -> bool:
	var p := OS.get_executable_path() + ".new"
	var f := FileAccess.open(p, FileAccess.WRITE)
	if f == null:
		print("[update] exe folder not writable: %s" % p.get_base_dir())
		return false
	f = null
	DirAccess.remove_absolute(p)
	return true


## 윈도: 게임이 꺼지길 기다렸다가 새 exe 로 바꾸고 다시 켜는 .cmd (한글 폴더 이름도 되게 UTF-8 + chcp 65001)
func _apply_windows() -> bool:
	var exe := OS.get_executable_path().replace("/", "\\")
	var new := (OS.get_executable_path() + ".new").replace("/", "\\")
	var bat := OS.get_executable_path().get_base_dir().path_join("koko_update.cmd")
	# 경로 말고는 ASCII 만 (한글 주석이 있으면 cmd 가 줄 위치를 잘못 셀 수 있다)
	var lines := PackedStringArray([
		"@echo off",
		"chcp 65001 >nul",
		"rem KOKO auto update: wait for the game to exit, replace the exe, start it again, delete this file",
		"set \"PID=%d\"" % OS.get_process_id(),
		"set \"NEW=%s\"" % new,
		"set \"EXE=%s\"" % exe,
		"set /a N=0",
		":wait",
		"tasklist /FI \"PID eq %PID%\" /NH 2>nul | find \" %PID% \" >nul",
		"if errorlevel 1 goto move",
		"set /a N+=1",
		"if %N% GEQ 60 goto move",
		"ping -n 2 127.0.0.1 >nul",
		"goto wait",
		":move",
		"set /a M=0",
		":retry",
		"move /Y \"%NEW%\" \"%EXE%\" >nul 2>&1",
		"if not errorlevel 1 goto run",
		"set /a M+=1",
		"if %M% GEQ 30 goto run",
		"ping -n 2 127.0.0.1 >nul",
		"goto retry",
		":run",
		"start \"\" \"%EXE%\"",
		"(goto) 2>nul & del \"%~f0\"",
	])
	var f := FileAccess.open(bat, FileAccess.WRITE)
	if f == null:
		print("[update] cannot write %s" % bat)
		return false
	f.store_string("\r\n".join(lines) + "\r\n")
	f = null
	# cmd /s /c 는 맨 앞·맨 뒤 따옴표 하나씩만 벗긴다 → 경로를 따옴표로 한 번 더 싸 두면 빈칸·괄호가 있는 폴더도 된다.
	# (Godot 은 빈칸 등이 있으면 인자를 따옴표로 한 번 더 싸고, 창 없이(CREATE_NO_WINDOW) 띄운다)
	var pid := OS.create_process("cmd.exe", ["/s", "/c", "\"" + bat.replace("/", "\\") + "\""])
	print("[update] started %s pid=%d" % [bat, pid])
	return pid > 0


## 맥: 지금 실행 중인 .app 경로. 바꿔 끼울 수 없으면 ""
func _mac_bundle() -> String:
	var exe := OS.get_executable_path()
	if "/AppTranslocation/" in exe:
		print("[update] app is translocated (run from Downloads?), not replacing")
		return ""
	var app := exe.get_base_dir().get_base_dir().get_base_dir()
	if not app.ends_with(".app") or not exe.get_base_dir().ends_with(".app/Contents/MacOS"):
		print("[update] not inside an .app bundle: %s" % exe)
		return ""
	var probe := app.get_base_dir().path_join(".koko_update_probe")
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f == null:
		print("[update] app folder not writable: %s" % app.get_base_dir())
		return ""
	f = null
	DirAccess.remove_absolute(probe)
	return app


func _work_dir() -> String:
	return OS.get_user_data_dir().path_join("update")


const MAC_SH := """#!/bin/sh
# KOKO 자동 업데이트 (맥): 게임이 꺼지길 기다렸다가 KOKO.app 을 새것으로 바꾸고 다시 연다
PID="$1"; ZIP="$2"; APP="$3"; WORK="$4"
case "$APP" in *.app) ;; *) exit 1 ;; esac
LOG="${WORK:?}/update.log"
i=0
while kill -0 "$PID" 2>/dev/null; do
  i=$((i+1)); [ "$i" -ge 120 ] && break
  sleep 0.5
done
X="${WORK:?}/x"
rm -rf "${X:?}"; mkdir -p "$X"
ok=0
if ditto -x -k "$ZIP" "$X"; then
  NEW=$(find "$X" -maxdepth 2 -type d -name "*.app" | head -n 1)
  if [ -n "$NEW" ] && [ -d "$NEW/Contents/MacOS" ]; then
    xattr -dr com.apple.quarantine "$NEW" 2>/dev/null
    BAK="${APP:?}.old-update"
    rm -rf "${BAK:?}"
    if mv "$APP" "$BAK"; then
      if mv "$NEW" "$APP"; then
        ok=1
        rm -rf "${BAK:?}"
      else
        rm -rf "${APP:?}"
        mv "$BAK" "$APP"
      fi
    fi
  fi
fi
echo "$(date) ok=$ok app=$APP zip=$ZIP" >> "$LOG"
rm -rf "${X:?}" "${WORK:?}/download.zip"
open "$APP"
"""


func _apply_mac() -> bool:
	var app := _mac_bundle()
	if app == "" or not FileAccess.file_exists(_dl_path):
		return false
	DirAccess.make_dir_recursive_absolute(_work_dir())
	var sh := _work_dir().path_join("update.sh")
	var f := FileAccess.open(sh, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(MAC_SH)
	f = null
	var pid := OS.create_process("/bin/sh", [sh, str(OS.get_process_id()), _dl_path, app, _work_dir()])
	print("[update] started %s pid=%d app=%s" % [sh, pid, app])
	return pid > 0


func _set_state(s: St) -> void:
	state = s
	changed.emit()
