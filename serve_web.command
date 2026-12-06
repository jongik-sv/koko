#!/bin/bash
# KOKO 웹 버전·안드로이드 APK 를 같은 네트워크의 휴대폰에 나눠 주는 간이 서버.
# 맥에서 더블클릭하거나 터미널에서 ./serve_web.command 로 실행. 끝내려면 창을 닫는다.
cd "$(dirname "$0")/build/web" || exit 1
IP=$(ipconfig getifaddr en0 2>/dev/null || ipconfig getifaddr en1 2>/dev/null)
echo "휴대폰 브라우저에서 열기:  http://${IP}:8060/"
echo "안드로이드 앱 받기:        http://${IP}:8060/koko.apk"
echo "(맥에서 KOKO 를 실행해 방 만들기를 해야 웹에서 협동 참가가 됩니다)"
# Godot 웹은 기본으로 HTTPS(보안 연결)에서만 켜진다. KOKO 웹 빌드는 스레드를 쓰지 않아 http 로도 돌므로,
# 같은 공유기 안에서 http://맥IP 로 열 수 있게 그 검사만 뺀다. (다시 내보내도 이 스크립트가 또 고친다)
# http 에서는 브라우저가 AudioWorklet 을 막으므로 소리는 ScriptProcessor 로 낸다(project.godot 의 .web 설정),
# 엔진이 시작할 때 무조건 부르는 AudioWorklet 한 줄도 없으면 건너뛰게 고친다.
python3 -I - <<'PY'
import re
def fix(p, pat, rep, what):
    s = open(p, encoding="utf-8").read()
    if "KOKO-http" in s:
        return
    s, n = re.subn(pat, rep, s)
    if n == 1:
        open(p, "w", encoding="utf-8").write(s)
        print("웹 페이지: http 로 열 수 있게 고침 (%s)" % what)
    else:
        print("경고: %s 에서 고칠 곳을 찾지 못함 (Godot 버전이 바뀌었는지 확인)" % p)
fix("index.html", r"(const missing = Engine\.getMissingFeatures\(\{[^}]*\}\))",
    r"\1.filter((m) => !m.startsWith('Secure Context')) /* KOKO-http */", "보안 검사")
fix("index.js", r"GodotAudio\.audioPositionWorkletPromise=ctx\.audioWorklet\.addModule\(path\);",
    r"GodotAudio.audioPositionWorkletPromise=ctx.audioWorklet?ctx.audioWorklet.addModule(path):Promise.resolve();/*KOKO-http*/", "소리")
PY
exec python3 -m http.server 8060 --bind 0.0.0.0
