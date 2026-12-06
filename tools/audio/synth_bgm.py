# KOKO 배경음악 합성기 (numpy 만 사용, scipy 없음)
# 사용: python3 synth_bgm.py <프로젝트 루트>
#  - 스크래치패드에 WAV 를 렌더한 뒤 ffmpeg(libvorbis)로 assets/audio/bgm/*_synth.ogg 를 만든다 (지금 게임은 CC0 곡 stage.ogg·boss.ogg 를 쓴다. 이 합성곡은 예비).
#  - 길이는 마디 정수배, 음 꼬리는 처음으로 접어 넣어(fold) 반복 이음매에 딸깍 소리가 없다.
#  - 접은 뒤에만 원형(FFT) 처리(필터·잔향·메아리)를 해서 꼬리가 다시 한 번 감기지 않게 한다.
import numpy as np, wave, sys, os, subprocess

SR = 22050                       # 108 BPM -> 박당 12250, 140 BPM -> 9450 샘플 (정수)
ROOT = sys.argv[1] if len(sys.argv) > 1 else '.'
OUT = os.path.join(ROOT, 'assets', 'audio', 'bgm')
TMP = os.path.dirname(os.path.abspath(__file__))
PEAK = 10 ** (-12 / 20)          # 최종 최고점 -12 dBFS (효과음 밑에 깔리도록)
rng = np.random.default_rng(11)


def mf(m):
    # 미디 번호 -> 주파수
    return 440.0 * 2 ** ((m - 69) / 12)


def tt(n):
    return np.arange(n) / SR


def adsr(n, a, d, s, r):
    # 단순 ADSR (초 단위). 끝 r 초 동안 0 으로 내려간다
    e = np.full(n, s, dtype=np.float64)
    na, nd, nr = max(1, int(a * SR)), max(1, int(d * SR)), max(1, int(r * SR))
    na = min(na, n); e[:na] = np.linspace(0, 1, na)
    k = min(nd, n - na)
    if k > 0:
        e[na:na + k] = np.linspace(1, s, k)
    nr = min(nr, n)
    e[n - nr:] *= np.linspace(1, 0, nr)
    return e


def additive(f, n, fc, odd=False, phase=None, fm=None):
    # 대역 제한 톱니(odd=True 면 사각) 파형을 배음 합으로 만든다.
    # fc: 저역통과 차단 주파수(스칼라 또는 샘플별 배열) — 배음마다 1/(1+(kf/fc)^4) 로 깎는다
    t = tt(n)
    fcmax = float(np.max(fc))
    kmax = int(min(SR * 0.45, fcmax * 3.0) / f)
    kmax = max(kmax, 1)
    if fm is None:
        ph = 2 * np.pi * f * t
    else:
        ph = 2 * np.pi * np.cumsum(f * fm) / SR      # fm: 순간 주파수 배율(비브라토)
    if phase is not None:
        ph = ph + phase
    y = np.zeros(n)
    for k in range(1, kmax + 1):
        if odd and k % 2 == 0:
            continue
        w = 1.0 / k / (1.0 + (k * f / fc) ** 4)
        y += w * np.sin(k * ph)
    return y


def fft_band(x, lo=None, hi=None):
    # 짧은 조각용 FFT 대역 필터 (부드러운 경사)
    X = np.fft.rfft(x); fr = np.fft.rfftfreq(len(x), 1 / SR)
    m = np.ones_like(fr)
    if hi is not None:
        m *= 1 / (1 + (fr / hi) ** 4)
    if lo is not None:
        m *= 1 / (1 + (lo / np.maximum(fr, 1e-3)) ** 4)
    return np.fft.irfft(X * m, len(x))


def circ_lp(x, fc):
    # 반복 신호용 원형 저역통과 (접은 뒤에만 사용)
    return fft_band(x, hi=fc)


def circ_reverb(x, rt=1.4, wet=0.25, tone=3500):
    # 지수 감쇠 잡음 임펄스 응답을 원형 합성곱 -> 꼬리가 자연히 처음으로 감긴다
    n = int(rt * 1.6 * SR)
    ir = rng.uniform(-1, 1, n) * np.exp(-6.9 * tt(n) / rt)
    ir = fft_band(ir, lo=150, hi=tone)
    ir[:int(0.012 * SR)] = 0               # 짧은 사전 지연
    ir /= np.sqrt(np.sum(ir ** 2)) + 1e-9
    irp = np.zeros(len(x)); irp[:n] = ir
    w = np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(irp), len(x))
    return x + wet * w


def _ir(rt, tone):
    n = int(rt * 1.6 * SR)
    ir = rng.uniform(-1, 1, n) * np.exp(-6.9 * tt(n) / rt)
    ir = fft_band(ir, lo=150, hi=tone)
    ir[:int(0.012 * SR)] = 0
    return ir / (np.sqrt(np.sum(ir ** 2)) + 1e-9)


def _conv(x, ir):
    irp = np.zeros(len(x)); irp[:len(ir)] = ir
    return np.fft.irfft(np.fft.rfft(x) * np.fft.rfft(irp), len(x))


def place(x, pan=0.0, rt=None, wet=0.0, tone=3000, echo=None):
    # 모노 버스를 스테레오로 배치: 등전력 팬 + 핑퐁 메아리 + 좌우가 다른 잔향 (모두 원형)
    a = (pan + 1) * np.pi / 4
    L = x * np.cos(a); R = x * np.sin(a)
    if echo is not None:
        d, fb, taps = echo
        for i in range(1, taps + 1):
            e = (fb ** i) * np.roll(x, d * i)
            if i % 2:
                L = L + e
            else:
                R = R + e
    if rt:
        src = (L + R) * 0.5
        L = L + wet * _conv(src, _ir(rt, tone))
        R = R + wet * _conv(src, _ir(rt, tone))
    return np.stack([L, R])


def circ_echo(x, d, fb=0.35, taps=3):
    # 원형 메아리 (d 샘플 간격)
    y = x.copy()
    for i in range(1, taps + 1):
        y += (fb ** i) * np.roll(x, d * i)
    return y


class Track:
    def __init__(self, bpm, bars, tail_s=2.5):
        self.spb = int(round(SR * 60 / bpm))       # 박당 샘플
        assert abs(self.spb - SR * 60 / bpm) < 1e-6, '박 길이가 정수가 아니다'
        self.L = self.spb * 4 * bars
        self.tail = int(tail_s * SR)
        self.bus = {}

    def add(self, bus, beat, sig):
        b = self.bus.setdefault(bus, np.zeros(self.L + self.tail))
        s = int(round(beat * self.spb)) % self.L
        n = min(len(sig), len(b) - s)
        b[s:s + n] += sig[:n]

    def folded(self, bus):
        # 넘친 꼬리를 처음에 더해 정확히 L 샘플짜리 반복 조각으로 만든다
        b = self.bus.get(bus)
        if b is None:
            return np.zeros(self.L)
        y = b[:self.L].copy()
        y[:self.tail] += b[self.L:]
        return y


# ---------------- 악기 (거친 날 파형 대신 걸러서 부드럽게) ----------------
def kick(gain=1.0, n_s=0.4):
    # 부드러운 사인 쓸림 킥 (딸깍 잡음 없음)
    n = int(n_s * SR); t = tt(n)
    f = 46 + 110 * np.exp(-t * 28)
    y = np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 6.5)
    y *= adsr(n, 0.002, 0.01, 1, 0.04)
    return np.tanh(y * 1.2) * gain


def snare(gain=1.0, n_s=0.3, bright=2600):
    # 어둡게 걸러낸 잡음 + 몸통 음 = 둔탁한 박수/림 소리
    n = int(n_s * SR); t = tt(n)
    nz = fft_band(rng.uniform(-1, 1, n), lo=350, hi=bright) * np.exp(-t * 14)
    tone = np.sin(2 * np.pi * 180 * t) * np.exp(-t * 26) * 0.6
    return (nz * 1.4 + tone) * adsr(n, 0.003, 0.01, 1, 0.04) * gain


def hat(gain=1.0, open_=False):
    n = int((0.2 if open_ else 0.05) * SR); t = tt(n)
    nz = fft_band(rng.uniform(-1, 1, n), lo=5000, hi=8000)
    return nz * np.exp(-t * (16 if open_ else 80)) * adsr(n, 0.002, 0.01, 1, 0.01) * gain


def crash(gain=1.0):
    n = int(1.6 * SR); t = tt(n)
    nz = fft_band(rng.uniform(-1, 1, n), lo=2500, hi=7000)
    return nz * np.exp(-t * 2.8) * adsr(n, 0.01, 0.01, 1, 0.05) * gain


def tom(m, gain=1.0):
    n = int(0.32 * SR); t = tt(n)
    f = mf(m) * (1 + 0.4 * np.exp(-t * 25))
    return np.sin(2 * np.pi * np.cumsum(f) / SR) * np.exp(-t * 9) * adsr(n, 0.003, 0.01, 1, 0.03) * gain


def bass(m, dur_s, gain=1.0, fc0=650, fc1=170, drive=1.0):
    # 걸러낸 톱니 + 사인 서브. 차단 주파수가 튕기듯 내려간다
    n = int((dur_s + 0.06) * SR); t = tt(n)
    fc = fc1 + (fc0 - fc1) * np.exp(-t * 16)
    y = additive(mf(m), n, fc) * 0.8 + np.sin(2 * np.pi * mf(m) * t) * 0.6
    if drive > 1:
        y = np.tanh(y * drive) / np.tanh(drive)
    return y * adsr(n, 0.008, 0.1, 0.7, 0.06) * gain


def pad(ms, dur_s, gain=1.0, fc=750, a=0.5, r=0.8):
    # 디튠한 톱니 3겹을 어둡게 거른 화음 패드, 느린 어택
    n = int((dur_s + r) * SR)
    y = np.zeros(n)
    for m in ms:
        for c in (-8, 0, 8):
            y += additive(mf(m) * 2 ** (c / 1200), n, fc, phase=rng.uniform(0, 6.28))
    return y * adsr(n, a, 0.4, 0.85, r) * gain / (len(ms) * 3)


def mallet(m, dur_s, gain=1.0):
    # 아르페지오용 말렛(나무 실로폰 느낌): 기음 + 빨리 사라지는 배음
    n = int((dur_s + 0.35) * SR); t = tt(n)
    ph = 2 * np.pi * mf(m) * t
    y = np.sin(ph) + 0.35 * np.sin(2 * ph) * np.exp(-t * 25) + 0.12 * np.sin(4.0 * ph) * np.exp(-t * 40)
    return y * np.exp(-t * 7) * adsr(n, 0.004, 0.01, 1, 0.05) * gain


def flute(m, dur_s, gain=1.0, vib=0.005):
    # 차단을 낮게 잡은 부드러운 리드(배음 몇 개만) + 늦게 붙는 비브라토 + 숨소리
    n = int((dur_s + 0.2) * SR); t = tt(n)
    v = 1 + vib * np.sin(2 * np.pi * 5.0 * t) * np.clip((t - 0.2) / 0.35, 0, 1)
    y = additive(mf(m), n, mf(m) * 2.2, fm=v)
    y += fft_band(rng.uniform(-1, 1, n), lo=mf(m), hi=mf(m) * 3) * 0.06
    return y * adsr(n, 0.07, 0.2, 0.8, 0.2) * gain


def brass(m, dur_s, gain=1.0):
    # 보스용 거친 리드: 톱니 2겹, 어택에서 필터가 열렸다 닫힌다 (그래도 1.9kHz 이하)
    n = int((dur_s + 0.12) * SR); t = tt(n)
    fc = 700 + 1200 * np.exp(-t * 9) * np.clip(t / 0.03, 0, 1)
    y = additive(mf(m) * 1.003, n, fc) + additive(mf(m) * 0.997, n, fc, phase=1.3)
    return y * 0.5 * adsr(n, 0.015, 0.12, 0.7, 0.1) * gain


def stab(tones, dur_s, gain=1.0):
    n = int((dur_s + 0.2) * SR); t = tt(n)
    fc = 500 + 1100 * np.exp(-t * 14)
    y = sum(additive(mf(m), n, fc, phase=rng.uniform(0, 6.28)) for m in tones) / len(tones)
    return y * adsr(n, 0.006, 0.08, 0.5, 0.12) * gain


def master(parts, drive=1.15):
    x = sum(parts)
    x = x - x.mean(axis=1, keepdims=True)
    x = np.tanh(drive * x / np.max(np.abs(x))) / np.tanh(drive)   # 아주 약한 포화(소리 뭉침용)
    x = x - x.mean(axis=1, keepdims=True)
    return x / np.max(np.abs(x)) * PEAK


# ---------------- 일반 스테이지: D 단조 108 BPM 16마디 ----------------
def make_stage():
    tr = Track(108, 16)
    sec = 60 / 108
    # 2마디씩: Dm - Bb - Gm - A (A 장화음 -> Dm 마침꼴이라 반복 이음매가 자연스럽다)
    prog = [(38, [62, 65, 69]), (34, [62, 65, 70]), (31, [62, 67, 70]), (33, [61, 64, 69])] * 2
    for ci, (root, tones) in enumerate(prog):
        b0 = ci * 8
        tr.add('pad', b0, pad([t - 12 for t in tones] + [tones[0]], 8 * sec, 1.0))
        # 베이스 8분 반복
        pat = [0, 0, 12, 0, 0, 12, 0, 10] if ci % 4 != 3 else [0, 0, 12, 0, 0, 12, 7, 12]
        for bar in range(2):
            for i, iv in enumerate(pat):
                tr.add('bass', b0 + bar * 4 + i * 0.5, bass(root + iv, 0.26, 1.0 if i % 2 == 0 else 0.7))
        # 말렛 아르페지오 16분 (첫 4마디는 작게)
        arp = [tones[0], tones[1], tones[2], tones[1]]
        g = 0.5 if ci < 2 else 0.8
        for k in range(32):
            m = arp[k % 4] + (12 if (k // 8) % 2 == 1 and k % 4 == 2 else 0)
            tr.add('arp', b0 + k * 0.25, mallet(m, 0.12, g * (1.0 if k % 4 == 0 else 0.65)))
    # 리드 선율 (9~16마디): (시작 박, 길이 박, 음)
    mel = [(0, 2, 69), (2, 1, 74), (3, 1, 76), (4, 3, 77), (7, 1, 76),
           (8, 2, 74), (10, 1, 77), (11, 1, 74), (12, 4, 70),
           (16, 2, 67), (18, 1, 70), (19, 1, 74), (20, 3, 74), (23, 1, 72),
           (24, 2, 73), (26, 2, 76), (28, 4, 69)]
    for s, d, m in mel:
        tr.add('lead', 32 + s, flute(m, d * sec * 0.95, 0.6))
    # 타악
    for bar in range(16):
        b = bar * 4
        tr.add('drum', b, kick(1.0)); tr.add('drum', b + 2, kick(0.85))
        if bar % 2 == 1:
            tr.add('drum', b + 3.5, kick(0.5))
        if bar >= 4:
            tr.add('drum', b + 1, snare(0.4)); tr.add('drum', b + 3, snare(0.42))
        for e in range(8):
            tr.add('hat', b + e * 0.5, hat(0.3 if e % 2 else 0.14, open_=(e == 7 and bar % 4 == 3)))
        if bar >= 8:
            for e in range(8):
                tr.add('hat', b + e * 0.5 + 0.25, hat(0.07))
    for k, g in enumerate((0.16, 0.22, 0.3, 0.38)):        # 16마디 끝 작은 채움
        tr.add('drum', 63 + k * 0.25, snare(g, bright=2000))

    d3 = tr.spb * 3 // 4                                   # 점8분 메아리
    x = master([
        place(circ_lp(tr.folded('drum'), 6000), 0.0, rt=0.9, wet=0.15) * 0.9,
        place(circ_lp(tr.folded('hat'), 8000), 0.25, rt=0.9, wet=0.2) * 1.4,
        place(circ_lp(tr.folded('bass'), 1000), 0.0) * 0.7,
        place(circ_lp(tr.folded('pad'), 1100), 0.0, rt=2.4, wet=0.7, tone=2200) * 0.55,
        place(tr.folded('arp'), -0.3, rt=1.8, wet=0.45, tone=2800, echo=(d3, 0.35, 4)) * 0.2,
        place(tr.folded('lead'), 0.15, rt=2.2, wet=0.55, tone=2600, echo=(d3, 0.25, 2)) * 0.3,
    ])
    return tr, x


# ---------------- 보스: E 단조(프리지안 색) 140 BPM 16마디 ----------------
def make_boss():
    tr = Track(140, 16)
    sec = 60 / 140
    # 2마디씩: Em - C - F(bII) - B(V) / Em - C - Am - B
    prog = [(40, [64, 67, 71]), (36, [64, 67, 72]), (41, [65, 69, 72]), (35, [63, 66, 71]),
            (40, [64, 67, 71]), (36, [64, 67, 72]), (33, [64, 69, 72]), (35, [63, 66, 71])]
    for ci, (root, tones) in enumerate(prog):
        b0 = ci * 8
        tr.add('pad', b0, pad([t - 12 for t in tones], 8 * sec, 1.0, fc=900, a=0.25, r=0.5))
        # 베이스 16분 질주, 박마다 강세
        for k in range(32):
            iv = 12 if k % 4 == 2 else 0
            if k % 16 == 14:
                iv = 1 if root in (40, 35) else 7          # 반음 위 꾸밈(프리지안 긴장)
            tr.add('bass', b0 + k * 0.25, bass(root + iv, sec * 0.22, 1.0 if k % 4 == 0 else 0.65,
                                               fc0=900, fc1=220, drive=1.6))
        if ci >= 4:                                         # 뒷절반: 뒷박 화음 찌르기
            for bar in range(2):
                for bt in (1.5, 3.5):
                    tr.add('stab', b0 + bar * 4 + bt, stab(tones, sec * 0.4))
    # 리드 리프 (8분), 화음에 맞춰 옮긴다
    riff = [(0, 0), (0.5, 12), (1, 7), (1.5, 12), (2, 10), (2.5, 7), (3, 3), (3.5, 5),
            (4, 7), (5, 3), (5.5, 2), (6, 0), (7, -2)]
    for ci in range(8):
        root, tones = prog[ci]
        base = tones[0] if ci % 4 != 3 else 64              # B 화음에서는 E 중심으로 긴장 유지
        g = 0.4 if ci < 4 else 0.55
        for s, iv in riff:
            if ci < 4 and s >= 4:
                continue                                    # 앞 절반은 리프를 짧게
            d = 0.45 if s % 1 else 0.9
            tr.add('lead', ci * 8 + s, brass(base + iv, d * sec, g))
    # 타악: 4박 킥, 2·4 스네어, 16분 하이햇
    for bar in range(16):
        b = bar * 4
        for q in range(4):
            tr.add('drum', b + q, kick(1.0 if q % 2 == 0 else 0.85, 0.32))
        tr.add('drum', b + 1, snare(0.55, bright=3000)); tr.add('drum', b + 3, snare(0.58, bright=3000))
        for s in range(16):
            tr.add('hat', b + s * 0.25, hat((0.24, 0.1, 0.18, 0.1)[s % 4], open_=(s == 14 and bar % 2 == 1)))
        if bar % 8 == 7:
            tr.add('drum', b + 2.75, kick(0.55, 0.3)); tr.add('drum', b + 3.25, kick(0.55, 0.3))
    for bar in (0, 8):
        tr.add('hat', bar * 4, crash(0.45))
    for k, m in enumerate((52, 50, 47, 45, 43, 40)):        # 16마디 끝 탐 채움 -> 처음 크래시
        tr.add('drum', 62.5 + k * 0.25, tom(m, 0.6))

    d3 = tr.spb * 3 // 4
    x = master([
        place(circ_lp(tr.folded('drum'), 6000), 0.0, rt=0.8, wet=0.12) * 0.95,
        place(circ_lp(tr.folded('hat'), 8000), -0.2, rt=0.8, wet=0.18) * 1.0,
        place(circ_lp(tr.folded('bass'), 1500), 0.0) * 0.6,
        place(circ_lp(tr.folded('pad'), 1300), 0.0, rt=1.8, wet=0.55, tone=2500) * 0.45,
        place(tr.folded('stab'), 0.25, rt=1.2, wet=0.35) * 0.3,
        place(tr.folded('lead'), -0.1, rt=1.5, wet=0.4, tone=2600, echo=(d3, 0.28, 2)) * 0.24,
    ], drive=1.25)
    return tr, x


# ---------------- 저장·확인 ----------------
def write_wav(path, x):
    d = np.clip(np.round(x.T * 32767), -32768, 32767).astype('<i2')   # (L, 2) 교차 배치
    with wave.open(path, 'wb') as w:
        w.setnchannels(2); w.setsampwidth(2); w.setframerate(SR); w.writeframes(d.tobytes())


def decode_ogg(path):
    raw = subprocess.run(['ffmpeg', '-v', 'error', '-i', path, '-f', 's16le', '-ac', '2', '-ar', str(SR), '-'],
                         check=True, capture_output=True).stdout
    return (np.frombuffer(raw, dtype='<i2').astype(np.float64) / 32768).reshape(-1, 2).T


def seam(x):
    # 이음매 점프(좌우 중 큰 값) / 보통 샘플 간 변화의 중앙값
    j = max(abs(c[0] - c[-1]) for c in x); med = np.median(np.abs(np.diff(x[0])))
    return j, med


def db(v):
    return 20 * np.log10(max(v, 1e-12))


os.makedirs(OUT, exist_ok=True)
for name, fn in (('stage', make_stage), ('boss', make_boss)):
    tr, x = fn()
    wav = os.path.join(TMP, 'bgm_' + name + '.wav')
    ogg = os.path.join(OUT, name + '_synth.ogg')
    write_wav(wav, x)
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', wav, '-c:a', 'libvorbis', '-q:a', '3', ogg], check=True)
    y = decode_ogg(ogg)
    j, med = seam(x); jo, medo = seam(y)
    print('%-5s L=%d (%.3f s, %d마디)  wav 최고 %.2f dBFS RMS %.1f dBFS | 이음매 점프 %.5f (중앙 변화 %.5f)'
          % (name, tr.L, tr.L / SR, tr.L // (tr.spb * 4), db(np.max(np.abs(x))), db(np.sqrt(np.mean(x ** 2))), j, med))
    print('      ogg %d 바이트, 복호 길이 %d (%s), 복호 최고 %.2f dBFS, 이음매 점프 %.5f (중앙 %.5f)'
          % (os.path.getsize(ogg), y.shape[1], '일치' if y.shape[1] == tr.L else '불일치', db(np.max(np.abs(y))), jo, medo))
