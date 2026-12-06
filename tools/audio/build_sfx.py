# KOKO 효과음 만들기: CC0 원본(Kenney, artisticdude)을 자르고 거르고 음량을 맞춰 assets/audio/sfx 에 쓴다.
# 사용: python3 -E build_sfx.py <원본 루트(dl_sfx/x)> <출력 폴더>
import sys, os, wave, subprocess, numpy as np

SRC, OUT = sys.argv[1], sys.argv[2]
LOW = 22050    # 자주 나는 짧은 소리
HIGH = 44100   # 드물고 중요한 소리 (징글, 궁극기)

KI = "impact-sounds/Audio/"
KS = "sci-fi-sounds/Audio/"
KF = "interface-sounds/Audio/"
KR = "rpg-audio/Audio/"
KJ = "music-jingles/Audio/"
OG = "oga-rpg/RPG Sound Pack/"

# ffmpeg 로 모노·표본율 변환과 필터(저역/고역 통과)를 한 번에
def load(rel, sr, lp=None, hp=None, start=0.0, dur=None):
    af = []
    if hp: af.append(f"highpass=f={hp},highpass=f={hp}")
    if lp: af.append(f"lowpass=f={lp},lowpass=f={lp}")
    cmd = ["ffmpeg", "-nostdin", "-loglevel", "error"]
    if start: cmd += ["-ss", str(start)]
    if dur: cmd += ["-t", str(dur)]
    cmd += ["-i", os.path.join(SRC, rel), "-ac", "1", "-ar", str(sr)]
    if af: cmd += ["-af", ",".join(af)]
    cmd += ["-f", "s16le", "-"]
    raw = subprocess.run(cmd, capture_output=True, check=True).stdout
    return np.frombuffer(raw, dtype="<i2").astype(np.float64) / 32768.0

# 앞뒤 무음 자르기 (최고치의 일정 비율 아래는 무음으로 본다)
def trim(x, sr, th=0.02, pre=0.002):
    a = np.abs(x); idx = np.where(a > a.max() * th)[0]
    if len(idx) == 0: return x
    s = max(0, idx[0] - int(sr * pre)); e = idx[-1] + 1
    return x[s:e]

def fade(x, sr, fin=0.004, fout=0.03):
    x = x.copy()
    n = min(len(x) // 2, int(sr * fin))
    if n > 0: x[:n] *= np.linspace(0, 1, n) ** 2
    n = min(len(x) // 2, int(sr * fout))
    if n > 0: x[-n:] *= np.linspace(1, 0, n) ** 2
    return x

def cut(x, sr, max_len):
    return x[: int(sr * max_len)]

def mix(*parts):
    n = max(len(p) for p in parts); y = np.zeros(n)
    for p in parts: y[: len(p)] += p
    return y

def delay(x, sr, t):
    return np.concatenate([np.zeros(int(sr * t)), x])

def nrm(x):
    return x / (np.abs(x).max() + 1e-9)

# 음량 맞추기: 50ms 창 RMS 의 최댓값을 같은 값으로 맞추고 최고치는 -1dBFS 로 막는다.
# 실제 균형은 sfx.gd 의 SPEC dB 한 곳에서만 잡는다.
TARGET_DB = -12.0
def hp1(x, sr, fc=200.0):
    # 1차 고역 통과 (음량 측정용). 노트북·휴대폰 스피커는 200Hz 아래를 거의 못 낸다.
    a = 1.0 / (1.0 + 2 * np.pi * fc / sr)
    y = np.zeros_like(x); px = 0.0; py = 0.0
    for i, v in enumerate(x):
        py = a * (py + v - px); px = v; y[i] = py
    return y

def loud(x, sr):
    n = max(1, int(sr * 0.05))
    m = hp1(x, sr)  # 스피커에서 실제로 들리는 부분으로 잰다
    if len(m) <= n: r = np.sqrt((m ** 2).mean())
    else:
        c = np.cumsum(np.concatenate([[0], m ** 2]))
        r = np.sqrt((c[n:] - c[:-n]).max() / n)
    g = 10 ** (TARGET_DB / 20) / (r + 1e-9)
    pk = np.abs(x).max() * g
    lim = 10 ** (-1 / 20)
    if pk > lim: g *= lim / pk
    return x * g

def save(name, x, sr, fin=0.004, fout=0.03):
    x = fade(trim(x, sr), sr, fin, fout)
    x = loud(x, sr)
    d = (np.clip(x, -1, 1) * 32767).astype("<i2")
    with wave.open(os.path.join(OUT, name + ".wav"), "wb") as w:
        w.setnchannels(1); w.setsampwidth(2); w.setframerate(sr); w.writeframes(d.tobytes())
    print(f"{name:12} {len(x)/sr:5.2f}s {sr}Hz {os.path.getsize(os.path.join(OUT, name + '.wav'))//1024}KB")

L, H = LOW, HIGH

# --- 자주 나는 소리: 짧고, 어둡고(저역 통과), 변형 3개 ---
# 타격: 가벼운 톡 + 부드러운 퍽을 겹쳐 둔탁하게
for i, (g, s) in enumerate([(0, 0), (2, 2), (4, 4)]):
    a = nrm(trim(load(KI + f"impactGeneric_light_00{g}.ogg", L, lp=3500, hp=180), L))
    b = nrm(trim(load(KI + f"impactSoft_medium_00{s}.ogg", L, lp=3000, hp=180), L))
    save("hit" if i == 0 else f"hit_{i+1}", cut(mix(a * 0.8, b * 0.6), L, 0.09), L, fout=0.025)
# 처치: 주먹 타격(중간)
for i, k in enumerate([0, 1, 3]):
    x = load(KI + f"impactPunch_medium_00{k}.ogg", L, lp=4500, hp=120)
    save("kill" if i == 0 else f"kill_{i+1}", cut(trim(x, L), L, 0.16), L, fout=0.04)
# 보석: 부드러운 '똑' 떨어지는 소리
for i, k in enumerate([2, 3, 4]):
    x = load(KF + f"drop_00{k}.ogg", L, lp=4000)
    save("gem" if i == 0 else f"gem_{i+1}", x, L, fout=0.02)
# 번개: 짧은 지직 + 작은 레이저를 0.18초로
z1 = nrm(trim(load(KF + "glitch_001.ogg", L, lp=4000, hp=250), L))
z2 = nrm(trim(load(KS + "laserSmall_004.ogg", L, lp=4000, hp=250), L))
save("zap", cut(mix(z1 * 0.6, z2), L, 0.18), L, fout=0.06)
# 화상: 불꽃 분사음의 가운데 0.25초를 잘라 쓴다
x = load(KS + "thrusterFire_001.ogg", L, lp=3500, hp=250, start=2.0, dur=0.26)
save("burn", x, L, fin=0.04, fout=0.1)
# 치명타: 베는 소리 + 무거운 주먹
c1 = nrm(trim(load(KR + "chop.ogg", L, lp=6000, hp=150), L))
c2 = nrm(trim(load(KI + "impactPunch_heavy_003.ogg", L, lp=4000, hp=150), L))
save("crit", cut(mix(c1 * 0.7, c2 * 0.8), L, 0.2), L, fout=0.05)
# 동전
save("coin", cut(trim(load(OG + "inventory/coin3.wav", L, lp=5000), L), L, 0.22), L, fout=0.06)
# 얼음 타격: 유리 깨지는 가벼운 소리
save("freeze_hit", load(KI + "impactGlass_light_002.ogg", L, lp=7000), L, fout=0.03)
# 원소 반응: 마법 거품
save("react", load(OG + "inventory/bubble.wav", L, lp=6000), L, fout=0.05)
# 돌진(순간이동): 휘두르는 바람 소리
save("blink", load(OG + "battle/swing.wav", L, lp=6000), L, fout=0.03)
# 폭발: 부서지는 폭발 + 낮은 울림, 0.45초
b1 = nrm(trim(load(KS + "explosionCrunch_000.ogg", L, lp=4500, hp=120), L))
b2 = nrm(trim(load(KS + "lowFrequency_explosion_001.ogg", L, hp=50), L))
save("boom", cut(mix(b1 * 0.9, b2 * 0.5), L, 0.45), L, fout=0.15)
# 큰 적 처치: 무거운 주먹 + 묵직한 퍽
k1 = nrm(trim(load(KI + "impactPunch_heavy_002.ogg", L, lp=5000, hp=120), L))
k2 = nrm(trim(load(KI + "impactSoft_heavy_003.ogg", L, hp=120), L))
save("kill_big", mix(k1 * 0.8, k2 * 0.8), L, fout=0.06)
# 피격(플레이어): 무거운 주먹 + 갑옷 철판
h1 = nrm(trim(load(KI + "impactPunch_heavy_000.ogg", L, lp=5000, hp=120), L))
h2 = nrm(trim(load(KI + "impactPlate_heavy_003.ogg", L, lp=5000, hp=150), L))
save("hurt", cut(mix(h1 * 0.8, h2 * 0.45), L, 0.25), L, fout=0.06)
# 선택(UI)
save("select", load(KF + "select_006.ogg", L, lp=7000), L, fout=0.03)

# --- 드물고 중요한 소리: 표본율을 높여 또렷하게 ---
save("levelup", load(KJ + "Steel jingles/jingles_STEEL10.ogg", H), H, fout=0.12)
save("chest", load(KJ + "Steel jingles/jingles_STEEL02.ogg", H), H, fout=0.15)
save("revive", load(KJ + "Pizzicato jingles/jingles_PIZZI10.ogg", H), H, fout=0.12)
# 각성: 상승 징글 + 마법 주문을 겹친다
a1 = nrm(trim(load(KJ + "Steel jingles/jingles_STEEL15.ogg", H), H))
a2 = nrm(trim(load(OG + "battle/spell.wav", H, lp=9000), H))
save("awaken", cut(mix(a1, a2 * 0.45), H, 1.6), H, fout=0.3)
save("ult", load(OG + "battle/magic1.wav", H, lp=10000), H, fout=0.12)
save("portal", load(KS + "forceField_000.ogg", H, lp=8000), H, fin=0.03, fout=0.15)
save("stagger", cut(trim(load(KI + "impactBell_heavy_000.ogg", H), H), H, 0.8), H, fout=0.25)
# 보스 등장: 거인 울부짖음 + 낮은 폭발 울림
g1 = nrm(trim(load(OG + "NPC/giant/giant2.wav", H, lp=8000, hp=80), H))
g2 = nrm(trim(load(KS + "lowFrequency_explosion_000.ogg", H, hp=40), H))
save("boss", cut(mix(g1, g2 * 0.6), H, 1.2), H, fout=0.3)
