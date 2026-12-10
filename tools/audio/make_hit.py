# 타격음 후보 A/B/C (각 3변형) + 들어보기용 연타 미리듣기. 2026-12-09 사용자가 B(베는 타격)를 골라 hit/hit_2/hit_3.wav 로 씀
# 원본 경로(SRC)는 build_sfx.py 와 같은 dl_sfx/x. 출력은 이 파일 옆이 아니라 OUT 인자로 바꿔 쓸 것
import os, subprocess, wave, numpy as np, sys
SRC = "/private/tmp/claude-501/s/550463311751/scratchpad/dl_sfx/x/"
OUT = os.path.dirname(os.path.abspath(__file__))
SR = 44100
KI = SRC + "impact-sounds/Audio/"
KR = SRC + "rpg-audio/Audio/"

def load(p, lp=None, hp=None, rate=1.0):
    af = []
    if hp: af.append(f"highpass=f={hp}")
    if lp: af.append(f"lowpass=f={lp}")
    if rate != 1.0: af.append(f"asetrate={int(SR*rate)},aresample={SR}")
    cmd = ["ffmpeg", "-v", "error", "-i", p, "-ac", "1", "-ar", str(SR)]
    if af: cmd += ["-af", ",".join(af)]
    cmd += ["-f", "f32le", "-"]
    x = np.frombuffer(subprocess.run(cmd, capture_output=True, check=True).stdout, dtype="<f4").copy()
    i = np.argmax(np.abs(x) > 0.02 * np.abs(x).max())
    return x[max(0, i - int(0.001 * SR)):]

def nrm(x): return x / (np.abs(x).max() + 1e-9)
def mix(*xs):
    n = max(len(x) for x in xs); o = np.zeros(n)
    for x in xs: o[:len(x)] += x
    return o
def shape(x, dur, fout=0.03):
    x = x[:int(dur * SR)].copy()
    f = min(len(x), int(fout * SR)); x[-f:] *= np.linspace(1, 0, f) ** 2
    fi = int(0.0015 * SR); x[:fi] *= np.linspace(0, 1, fi)
    return x
def save(name, x):
    x = nrm(x) * 0.89
    d = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(SR); w.writeframes(d.tobytes())
    return x

sets = {}
# A 묵직한 살 타격: 주먹(중간) + 부드러운 퍽(무거움), 살짝 낮게
sets["A"] = [shape(mix(nrm(load(KI+f"impactPunch_medium_00{k}.ogg", lp=6000, hp=90, rate=0.92))*0.9,
                       nrm(load(KI+f"impactSoft_heavy_00{s}.ogg", lp=2500, hp=60))*0.55), 0.13) for k, s in [(0,1),(2,2),(4,3)]]
# B 베기: 칼 베는 소리 앞부분 + 주먹 몸통
sl = ["knifeSlice.ogg", "knifeSlice2.ogg", "chop.ogg"]
sets["B"] = [shape(mix(nrm(load(KR+sl[i], hp=1200, lp=9000))[:int(0.09*SR)]*0.7,
                       nrm(load(KI+f"impactPunch_medium_00{k}.ogg", lp=5000, hp=120))*0.8), 0.14) for i, k in enumerate([1,3,0])]
# C 바삭한 액션: 금속판(가벼움) 딱 + 주먹, 밝게 짧게
sets["C"] = [shape(mix(nrm(load(KI+f"impactPlate_light_00{p}.ogg", hp=600, lp=10000))*0.55,
                       nrm(load(KI+f"impactPunch_medium_00{k}.ogg", lp=7000, hp=150, rate=1.06))*0.85), 0.1) for p, k in [(0,1),(2,2),(4,4)]]
rng = np.random.default_rng(3)
for key, vs in sets.items():
    for i, v in enumerate(vs):
        save(f"hit_{key}{i+1}", v)
    # 미리듣기: 2.4초 동안 무작위 간격 연타 (게임처럼 음높이 ±7%)
    out = np.zeros(int(2.6 * SR)); t = 0.05
    while t < 2.4:
        v = vs[rng.integers(len(vs))]
        r = 1 + rng.uniform(-0.07, 0.07)
        idx = np.arange(0, len(v) - 1, r); vv = np.interp(idx, np.arange(len(v)), v)
        s = int(t * SR); out[s:s+len(vv)] += vv[:len(out)-s] * 0.6
        t += rng.uniform(0.08, 0.22)
    save(f"preview_{key}", out)
# 지금 소리 미리듣기도 같은 방식
cur = []
for n in ["hit", "hit_2", "hit_3"]:
    w = wave.open(f"/Users/jji/project/godot-jms1/assets/audio/sfx/{n}.wav"); a = np.frombuffer(w.readframes(w.getnframes()), dtype="<i2") / 32768
    cur.append(np.interp(np.arange(0, len(a), w.getframerate() / SR), np.arange(len(a)), a))
out = np.zeros(int(2.6 * SR)); t = 0.05
while t < 2.4:
    v = cur[rng.integers(3)]; s = int(t * SR); out[s:s+len(v)] += v[:len(out)-s] * 0.6; t += rng.uniform(0.08, 0.22)
save("preview_now", out)
print("ok")
