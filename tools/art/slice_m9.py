#!/usr/bin/env python3
"""M9 캐릭터 걷기 묶음 자르기 (art/이미지 프롬프트 (M9 캐릭터 걷기)/).

그림 한 장 = 직업 하나, 5줄 x 4칸 (Antigravity 가 생성):
  1줄 서기(숨쉬기), 2줄 앞으로 걷기, 3줄 왼쪽, 4줄 오른쪽, 5줄 뒤로 걷기.
분홍 바탕을 지우고(가장자리와 이어진 분홍 + 안쪽의 아주 진한 분홍만, 사냥꾼의 분홍 장식은 남긴다),
칸마다 캐릭터를 잘라 한 장의 배율로 줄인 뒤 64x48 칸에 발끝을 맞춰(아래 47, 다리 가운데 x=32) 넣는다.

사용: python3 tools/art/slice_m9.py [--preview DIR]   (--preview 면 게임 폴더 대신 DIR 에 미리보기만)
"""
import glob
import os
import sys
import unicodedata

import numpy as np
from PIL import Image, ImageDraw

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from slice_m8 import crisp_down  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = [os.path.join(ROOT, "art", d) for d in os.listdir(os.path.join(ROOT, "art"))
       if unicodedata.normalize("NFC", d) == "이미지 프롬프트 (M9 캐릭터 걷기)"][0]
SP = os.path.join(ROOT, "assets", "sprites")
CELL = (64, 48)
BODY_H = 40.0  # 칸 안 캐릭터 키(중간값) 목표
ROWS = ["idle", "walk_down", "walk_left", "walk_right", "walk_up"]
CLASSES = [  # (파일 이름 일부, 폴더, 접두어)
    ("보루 기사", "knight", "knight"),
    ("마법사", "player", "mage"),
    ("그림자 사냥꾼", "hunter", "hunter"),
    ("종지기", "bell", "bell"),
    ("등불 사제", "priest", "priest"),
    ("강령술사", "necro", "necro"),
]


def src(part):
    key = unicodedata.normalize("NFC", part)
    hits = [p for p in glob.glob(os.path.join(SRC, "*.png"))
            if key in unicodedata.normalize("NFC", os.path.basename(p))]
    return hits[0] if len(hits) == 1 else None


def key_bg(path, despill=True):
    a = np.asarray(Image.open(path).convert("RGBA")).copy()
    H, W, _ = a.shape
    r, g, b = (a[..., i].astype(int) for i in range(3))
    loose = (r > 150) & (b > 150) & (g < 110) & (np.abs(r - b) < 80)
    m = Image.fromarray(np.where(loose, 255, 0).astype(np.uint8)).copy()
    m.load()
    seeds = [(x, y) for x in range(0, W, 8) for y in (1, H - 2)] + [(x, y) for y in range(0, H, 8) for x in (1, W - 2)]
    for xy in seeds:
        if m.getpixel(xy) == 255:
            ImageDraw.floodfill(m, xy, 128)
    edge = np.array(m.getdata(), dtype=np.uint8).reshape(H, W) == 128
    # 다리 사이처럼 갇힌 바탕: 거의 #FF00FF 인 것만 (장식의 분홍빛은 이보다 어둡거나 하얗다)
    pure = (r > 225) & (b > 225) & (g < 45)
    bg = edge | pure
    a[bg] = 0
    # 테두리 분홍 번짐: 바탕에서 3픽셀 안의 분홍빛 픽셀은 지운다
    near = bg.copy()
    for _ in range(3):
        d = near.copy()
        d[1:] |= near[:-1]; d[:-1] |= near[1:]; d[:, 1:] |= near[:, :-1]; d[:, :-1] |= near[:, 1:]
        near = d
    fringe = near & ~bg & (np.minimum(r, b) > g + 35) & (np.abs(r - b) < 110)
    a[fringe, 3] = 0
    if despill:
        # 분홍 물이 든 색 빼기 (분홍 장식이 없는 직업만): r·b 공통으로 g 보다 높은 만큼 덜어 낸다
        spill = np.clip(np.minimum(r, b) - g, 0, None)
        spill = np.where(np.abs(r - b) < 120, spill, 0)
        a[..., 0] = np.clip(r - spill, 0, 255).astype(np.uint8)
        a[..., 2] = np.clip(b - spill, 0, 255).astype(np.uint8)
    return a


def _drop_edge_bits(cell):
    """칸 위·아래 끝에 걸친 작은 조각(옆 줄 캐릭터의 소품 끝)을 지운다. 가장 큰 덩어리의 5% 미만만"""
    from collections import deque
    m = cell[..., 3] > 40
    H, W = m.shape
    lab = np.zeros((H, W), np.int32)
    comps = []
    n = 0
    for y in range(H):
        for x in range(W):
            if m[y, x] and lab[y, x] == 0:
                n += 1
                q = deque([(y, x)])
                lab[y, x] = n
                pts = []
                while q:
                    cy, cx = q.popleft()
                    pts.append((cy, cx))
                    for dy, dx in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        ny, nx = cy + dy, cx + dx
                        if 0 <= ny < H and 0 <= nx < W and m[ny, nx] and lab[ny, nx] == 0:
                            lab[ny, nx] = n
                            q.append((ny, nx))
                comps.append(pts)
    if not comps:
        return cell
    big = max(len(c) for c in comps)
    for c in comps:
        ys = [p[0] for p in c]
        if len(c) < big * 0.05 and (min(ys) <= 2 or max(ys) >= H - 3):
            for (y, x) in c:
                cell[y, x, 3] = 0
    return cell


def frames(a):
    """5x4 같은 크기 칸 -> [[조각, ...], ...]. 조각 = 칸 안 캐릭터만 잘라 낸 RGBA"""
    H, W, _ = a.shape
    out = []
    for ri in range(5):
        y0, y1 = round(H * ri / 5), round(H * (ri + 1) / 5)
        line = []
        for ci in range(4):
            x0, x1 = round(W * ci / 4), round(W * (ci + 1) / 4)
            cell = _drop_edge_bits(a[y0:y1, x0:x1].copy())
            m = cell[..., 3] > 40
            ys, xs = np.where(m)
            assert len(xs) > 200, ("빈 칸", ri, ci)
            line.append(cell[ys.min():ys.max() + 1, xs.min():xs.max() + 1])
        out.append(line)
    return out


def place(piece, k):
    h, w = piece.shape[:2]
    nw, nh = max(1, round(w * k)), max(1, round(h * k))
    small = np.asarray(crisp_down(piece, (nw, nh)))
    m = small[..., 3] > 0
    # 다리 쪽(아래 35%) 무게 중심을 칸 가운데에 (소품이 한쪽으로 뻗어도 몸이 흔들리지 않게)
    lo = m[int(nh * 0.65):]
    xs = np.where(lo)[1] if lo.any() else np.where(m)[1]
    cx = float(xs.mean()) if len(xs) else nw / 2
    out = Image.new("RGBA", CELL, (0, 0, 0, 0))
    ox = int(round(CELL[0] / 2 - cx))
    oy = CELL[1] - 1 - nh + 1  # 발끝 = 아래 47
    im = Image.fromarray(small)
    out.paste(im, (ox, oy), im)
    return out


def run(preview=None):
    for part, folder, prefix in CLASSES:
        path = src(part)
        if path is None:
            print("없음:", part)
            continue
        rows = frames(key_bg(path, despill=(folder != "hunter")))
        hs = sorted(p.shape[0] for line in rows for p in line)
        k = BODY_H / hs[len(hs) // 2]
        k = min(k, min((CELL[0] - 2) / p.shape[1] for line in rows for p in line), (CELL[1] - 1) / hs[-1])
        sheet = Image.new("RGBA", (CELL[0] * 4, CELL[1] * 5), (40, 40, 60, 255))
        for anim, line in zip(ROWS, rows):
            for i, piece in enumerate(line):
                img = place(piece, k)
                if preview:
                    sheet.alpha_composite(img, (i * CELL[0], ROWS.index(anim) * CELL[1]))
                else:
                    img.save(os.path.join(SP, folder, "%s_%s_%d.png" % (prefix, anim, i)))
        if preview:
            sheet.resize((sheet.width * 3, sheet.height * 3), Image.NEAREST).save(os.path.join(preview, prefix + ".png"))
        print(part, "k=%.3f" % k, "frames=%d" % sum(len(r) for r in rows))


if __name__ == "__main__":
    pv = sys.argv[sys.argv.index("--preview") + 1] if "--preview" in sys.argv else None
    run(pv)
