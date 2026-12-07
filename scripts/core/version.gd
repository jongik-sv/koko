class_name AppVersion
extends RefCounted
## 게임 버전: project.godot 의 application/config/version (예: "0.5.0-dev1").
## 릴리스 태그는 v주.부.수[-devN] (예: v0.5.0-dev1). 같은 0.5.0 이면 -dev 없는 정식판이 어떤 -devN 보다 새것.
## 시험: --fake-version=0.4.0 이면 그 버전인 척한다 (자동 업데이트·협동 버전 확인 모두).


## 지금 이 게임의 버전
static func current() -> String:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--fake-version="):
			return a.get_slice("=", 1)
	return String(ProjectSettings.get_setting("application/config/version", "0.0.0"))


## "v0.5.0-dev1" → [0, 5, 0, 단계, 번호]. 단계: 정식판 1, -dev 같은 미리보기 0. 못 읽으면 []
static func parse(s: String) -> Array:
	s = s.strip_edges()
	if s.begins_with("v") or s.begins_with("V"):
		s = s.substr(1)
	var main := s
	var pre := ""
	var dash := s.find("-")
	if dash >= 0:
		main = s.substr(0, dash)
		pre = s.substr(dash + 1)
	var nums := main.split(".")
	if nums.is_empty() or nums.size() > 3:
		return []
	var out: Array = []
	for n in nums:
		if not n.is_valid_int():
			return []
		out.append(int(n))
	while out.size() < 3:
		out.append(0)
	if pre == "":
		out.append_array([1, 0])
	else:
		# 뒤에 붙은 숫자 (dev12 → 12). 숫자가 없으면 0
		var i := pre.length()
		while i > 0 and pre[i - 1] >= "0" and pre[i - 1] <= "9":
			i -= 1
		var num := pre.substr(i)
		out.append_array([0, int(num) if num != "" else 0])
	return out


## a 가 b 보다 새것이면 1, 같으면 0, 오래되면 -1. 못 읽는 쪽은 가장 오래된 것으로 본다
static func compare(a: String, b: String) -> int:
	var pa := parse(a)
	var pb := parse(b)
	if pa.is_empty() or pb.is_empty():
		return 0 if pa.is_empty() == pb.is_empty() else (-1 if pa.is_empty() else 1)
	for i in pa.size():
		if pa[i] != pb[i]:
			return 1 if pa[i] > pb[i] else -1
	return 0


## 화면에 보일 이름 (앞의 v 뺌)
static func pretty(s: String) -> String:
	return s.substr(1) if s.begins_with("v") else s
