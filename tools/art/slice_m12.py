"""M12 몹 움직임 시트를 걷기 프레임으로 자른다.

art/이미지 프롬프트 (M12 몹 움직임)/<번호>. <이름>.png
-> assets/sprites/enemies/<그림 이름>_walk_0~3.png

게임은 적 그림 이름 뒤에 _walk_%d.png 가 있으면 저절로 걷기 프레임으로 쓴다 (EnemyManager.spawn).
프레임 크기는 지금 그림과 같게 해서 적 정의의 scale 을 그대로 쓴다.
시트의 모든 프레임을 같은 배율로 줄이고 발 높이를 맞춘다 (slice_m10_anim 과 같은 방식).
사용: python3 tools/art/slice_m12.py [id ...]
"""
import glob
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from slice_m5 import crisp_down  # noqa: E402
from slice_m10 import defringe  # noqa: E402
from slice_m11 import key, keep_main  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art", "이미지 프롬프트 (M12 몹 움직임)")
OUT = os.path.join(ROOT, "assets", "sprites", "enemies")
# 접두, 줄마다 그림 이름, 칸(가로, 세로)
SHEETS = [
    ("1.", ["shadow", "shadow_purple", "shadow_red"], (4, 3)),
    ("2.", ["bat_swarm"], (4, 1)),  # 보라 몸·자홍 눈: key_enclosed 로 뺀다 (PURPLE)
    ("3.", ["slime"], (4, 1)),
    ("4.", ["skeleton"], (4, 1)),
    ("5.", ["ghost"], (4, 1)),
    ("6.", ["gargoyle"], (4, 1)),
    ("7.", ["dark_knight"], (4, 1)),
    ("8.", ["boss_treant"], (4, 1)),
    ("9.", ["boss_frost_witch"], (4, 1)),
    ("10.", ["boss_web_queen"], (4, 1)),
    ("11.", ["boss_cinder_colossus"], (4, 1)),
    ("12.", ["boss_bone_monarch"], (4, 1)),
]


# 몸이 보라이고 눈이 배경과 같은 자홍인 몹: 색으로 한 번에 빼면 눈이 지워지고 defringe 가 보라 몸 테두리를 깎는다
PURPLE = {"bat_swarm": 90, "dark_knight": 1200, "boss_web_queen": 60000}
# 이 크기보다 큰 갇힌 덩어리가 순수 배경색이면 배경으로 본다. 거미는 거미줄이 구멍을 잘게 쪼개므로 1
PURE_MIN = {"boss_web_queen": 1}  # 값: 남길 갇힌 자홍 덩어리 최대 크기(점). 암흑 기사 투구 빛은 크다


def key_enclosed(im, eye_max=90, pure_min=60):
    """자홍 비슷한 점들의 덩어리 중 칸 가장자리에 닿거나 eye_max 보다 큰 것만 배경으로 지운다.
    몸 안에 갇힌 작은 자홍 덩어리(눈)는 남긴다. 작은 티끌(20점 미만 불투명 덩어리)도 지운다."""
    import numpy as np
    from collections import deque
    a = np.array(im.convert("RGBA"))
    r, g, b = a[:, :, 0].astype(int), a[:, :, 1].astype(int), a[:, :, 2].astype(int)
    mag = (r > 90) & (b > 90) & (g < 70) & (np.abs(r - b) < 50) & (r > g + 60)
    h, w = mag.shape
    seen = np.zeros_like(mag)
    bg = np.zeros_like(mag)
    for y0 in range(h):
        for x0 in range(w):
            if not mag[y0, x0] or seen[y0, x0]:
                continue
            q = deque([(y0, x0)])
            seen[y0, x0] = True
            pts = []
            edge = False
            while q:
                y, x = q.popleft()
                pts.append((y, x))
                if y == 0 or x == 0 or y == h - 1 or x == w - 1:
                    edge = True
                for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    ny, nx = y + dy, x + dx
                    if 0 <= ny < h and 0 <= nx < w and mag[ny, nx] and not seen[ny, nx]:
                        seen[ny, nx] = True
                        q.append((ny, nx))
            # 순수한 배경색(FF00FF 근처)이 대부분인 덩어리는 갇혀 있어도 배경 (다리·거미줄 사이 구멍).
            # 무늬가 있는 자홍(거미 배·투구 빛·눈)은 색이 고르지 않아 남는다
            pure = sum(1 for y, x in pts if r[y, x] > 235 and b[y, x] > 235 and g[y, x] < 25) / len(pts)
            if edge or len(pts) > eye_max or (len(pts) >= pure_min and pure > 0.8):
                for y, x in pts:
                    bg[y, x] = True
    if pure_min <= 1:
        # 거미: 거미줄 구멍이 배의 자홍 무늬와 이어져 한 덩어리가 된다. 순수 배경색이 두껍게(3번 깎아도 남게) 모인 곳을
        # 씨앗으로 잡아 자홍 영역 안으로 번져 지운다. 무늬 선은 얇아 씨앗이 되지 않는다
        pure = (r > 235) & (b > 235) & (g < 25)
        core = pure.copy()
        for _ in range(3):
            e = core.copy()
            e[1:, :] &= core[:-1, :]
            e[:-1, :] &= core[1:, :]
            e[:, 1:] &= core[:, :-1]
            e[:, :-1] &= core[:, 1:]
            core = e
        grow = core & ~bg
        allow = pure | mag
        for _ in range(8):
            n2 = grow.copy()
            n2[1:, :] |= grow[:-1, :]
            n2[:-1, :] |= grow[1:, :]
            n2[:, 1:] |= grow[:, :-1]
            n2[:, :-1] |= grow[:, 1:]
            n2 &= pure
            if (n2 == grow).all():
                break
            grow = n2
        # 구멍 둘레의 섞인 자홍 한 겹도 같이
        ring = grow.copy()
        ring[1:, :] |= grow[:-1, :]
        ring[:-1, :] |= grow[1:, :]
        ring[:, 1:] |= grow[:, :-1]
        ring[:, :-1] |= grow[:, 1:]
        bg |= grow | (ring & allow)
    a[bg] = 0
    # 테두리 분홍 번짐: 투명에 닿은 밝은 자홍 점을 두 겹 지운다 (어두운 보라 몸은 r 이 낮아 남는다)
    for _ in range(2):
        al = a[:, :, 3] > 0
        r, g, b = a[:, :, 0].astype(int), a[:, :, 1].astype(int), a[:, :, 2].astype(int)
        pink = al & (r > 105) & (b > 95) & (r > g + 50) & (b > g + 45)
        nb = np.zeros_like(al)
        nb[1:, :] |= ~al[:-1, :]
        nb[:-1, :] |= ~al[1:, :]
        nb[:, 1:] |= ~al[:, :-1]
        nb[:, :-1] |= ~al[:, 1:]
        a[pink & nb] = 0
    return Image.fromarray(a).copy()


def edge_pink(im, passes=2):
    """줄인 프레임에서 투명에 닿은 밝은 자홍 점을 지운다 (갇힌 눈·투구 빛·배 무늬는 투명에 닿지 않아 남는다)."""
    px = im.load()
    w, h = im.size
    for _ in range(passes):
        kill = []
        for y in range(h):
            for x in range(w):
                r, g, b, a = px[x, y]
                if not a or not (r > 190 and b > 190 and g < 70):
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if not (0 <= nx < w and 0 <= ny < h) or px[nx, ny][3] == 0:
                        kill.append((x, y))
                        break
        for x, y in kill:
            px[x, y] = (0, 0, 0, 0)
    return im


def drop_specks(im, n=20):
    px = im.load()
    w, h = im.size
    seen = set()
    for y0 in range(h):
        for x0 in range(w):
            if px[x0, y0][3] == 0 or (x0, y0) in seen:
                continue
            st = [(x0, y0)]
            seen.add((x0, y0))
            comp = []
            while st:
                x, y = st.pop()
                comp.append((x, y))
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if 0 <= nx < w and 0 <= ny < h and px[nx, ny][3] and (nx, ny) not in seen:
                        seen.add((nx, ny))
                        st.append((nx, ny))
            if len(comp) < n:
                for x, y in comp:
                    px[x, y] = (0, 0, 0, 0)
    return im


def main(only=None):
    for prefix, names, (cols, rows) in SHEETS:
        if only and not set(names) & set(only):
            continue
        files = sorted(glob.glob(os.path.join(SRC, prefix + " *.png")))
        if not files:
            print("없음", prefix)
            continue
        im = Image.open(files[0]).convert("RGBA")
        cw, ch = im.width / cols, im.height / rows
        for r, eid in enumerate(names):
            # 지금 그림 크기 (정사각형으로)
            base = Image.open(os.path.join(OUT, eid + ".png"))
            n = max(base.size)
            cells = []
            for c in range(cols):
                box = (round(c * cw), round(r * ch), round((c + 1) * cw), round((r + 1) * ch))
                cells.append(drop_specks(key_enclosed(im.crop(box), PURPLE[eid], PURE_MIN.get(eid, 60))) if eid in PURPLE else keep_main(key(im.crop(box))))
            bbs = [cl.getbbox() for cl in cells if cl.getbbox()]
            if not bbs:
                print("빈 줄", eid)
                continue
            ux0 = min(b[0] for b in bbs)
            uy0 = min(b[1] for b in bbs)
            ux1 = max(b[2] for b in bbs)
            uy1 = max(b[3] for b in bbs)
            uw, uh = ux1 - ux0, uy1 - uy0
            k = min((n - 2) / uw, (n - 2) / uh)
            nw, nh = max(1, round(uw * k)), max(1, round(uh * k))
            for i, cl in enumerate(cells):
                small = crisp_down(cl.crop((ux0, uy0, ux1, uy1)), (nw, nh))
                out = Image.new("RGBA", (n, n), (0, 0, 0, 0))
                out.paste(small, ((n - nw) // 2, n - 1 - nh))
                (edge_pink(out) if eid in PURPLE else defringe(out)).save(os.path.join(OUT, "%s_walk_%d.png" % (eid, i)))
            print("자름", os.path.basename(files[0]), "->", eid, cols, "프레임", (nw, nh), "칸", n)
        if "shadow" in names:
            purple_from_black()


def purple_from_black():
    """보라 그림자의 자홍 눈은 분홍 배경 빼기에 같이 지워지므로, 검은 그림자 프레임을 보라로 물들여 만든다."""
    import numpy as np
    tint = np.array([0.95, 0.57, 1.46])
    for i in range(4):
        a = np.array(Image.open(os.path.join(OUT, "shadow_walk_%d.png" % i)).convert("RGBA")).astype(float)
        r, g, b = a[:, :, 0], a[:, :, 1], a[:, :, 2]
        eye = (r > g * 1.6) & (r > b * 1.6) & (r > 90)
        out = a.copy()
        out[:, :, :3] = np.clip(a[:, :, :3] * tint, 0, 255)
        out[eye, 1] = g[eye] * 0.6
        out[eye, 2] = np.clip(r[eye] * 1.05, 0, 255)
        Image.fromarray(out.astype(np.uint8)).save(os.path.join(OUT, "shadow_purple_walk_%d.png" % i))
    print("보라 그림자: 검은 그림자 프레임을 물들여 만듦")


if __name__ == "__main__":
    main(sys.argv[1:])
