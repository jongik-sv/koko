#!/usr/bin/env python3
"""M11 바지·장갑·신발·빈 칸 표시 자르기 (art/이미지 프롬프트 (M11 바지 장갑 신발)/).

1~3: 3x2 시트 (분홍 배경) -> assets/sprites/equip/<id>.png (64x64, 투명)
4:   4x2 시트, 7개 (마지막 칸 비움) -> assets/sprites/equip/slot_<종류>.png (64x64, 투명)

칸을 격자로 나눈 뒤 분홍을 지우고, 칸 안에서 가장 큰 덩어리와 그에 견줄 만한 덩어리만 남긴다
(오른쪽 아래 반짝이 워터마크·작은 티끌 제거).

사용: python3 tools/art/slice_m11.py
"""
import glob
import os
import sys
from collections import deque

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from slice_m5 import fit  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art", "이미지 프롬프트 (M11 바지 장갑 신발)")
EQUIP = os.path.join(ROOT, "assets", "sprites", "equip")

SHEETS = [
    ("1.", 3, 2, ["l_iron_greaves", "l_shadow_leggings", "l_ember_trousers", "l_moss_wraps", "l_bone_tassets", "l_storm_kilt"]),
    ("2.", 3, 2, ["g_leather_gloves", "g_iron_gauntlet", "g_thief_gloves", "g_venom_grips", "g_blood_claws", "g_sage_mitts"]),
    ("3.", 3, 2, ["b_traveler_boots", "b_winged_sandals", "b_iron_sabatons", "b_magnet_soles", "b_scholar_shoes", "b_shadow_steps"]),
    ("4.", 4, 2, ["slot_weapon", "slot_armor", "slot_hands", "slot_legs", "slot_feet", "slot_amulet", "slot_ring"]),
]


def is_bg(p):
    r, g, b = p[:3]
    return r > 150 and b > 150 and g < 120 and abs(r - b) < 80


def key(im):
    im = im.convert("RGBA")
    px = im.load()
    w, h = im.size
    for y in range(h):
        for x in range(w):
            if is_bg(px[x, y]):
                px[x, y] = (0, 0, 0, 0)
    # 가장자리의 분홍 번짐(분홍 섞인 테두리)을 한 겹 지운다
    for _ in range(1):
        kill = []
        for y in range(h):
            for x in range(w):
                r, g, b, a = px[x, y]
                if not a:
                    continue
                if r > 130 and b > 110 and g < 90:
                    for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < w and 0 <= ny < h and px[nx, ny][3] == 0:
                            kill.append((x, y))
                            break
        for x, y in kill:
            px[x, y] = (0, 0, 0, 0)
    return im


def keep_main(im):
    """덩어리를 찾아 가장 큰 것의 6% 이상인 것만 남긴다."""
    px = im.load()
    w, h = im.size
    lab = [-1] * (w * h)
    comps = []
    for y0 in range(h):
        for x0 in range(w):
            i0 = y0 * w + x0
            if lab[i0] >= 0 or px[x0, y0][3] == 0:
                continue
            cid = len(comps)
            pts = []
            q = deque([(x0, y0)])
            lab[i0] = cid
            while q:
                x, y = q.popleft()
                pts.append((x, y))
                for dx in (-2, -1, 0, 1, 2):
                    for dy in (-2, -1, 0, 1, 2):
                        nx, ny = x + dx, y + dy
                        if 0 <= nx < w and 0 <= ny < h:
                            j = ny * w + nx
                            if lab[j] < 0 and px[nx, ny][3]:
                                lab[j] = cid
                                q.append((nx, ny))
            comps.append(pts)
    if not comps:
        return im
    big = max(len(c) for c in comps)
    for c in comps:
        if len(c) < big * 0.06:
            for x, y in c:
                px[x, y] = (0, 0, 0, 0)
    return im


def main():
    os.makedirs(EQUIP, exist_ok=True)
    for prefix, cols, rows, ids in SHEETS:
        files = sorted(glob.glob(os.path.join(SRC, prefix + "*.png")))
        if not files:
            print("없음", prefix)
            continue
        im = Image.open(files[0]).convert("RGBA")
        W, H = im.size
        cw, ch = W / cols, H / rows
        for k, iid in enumerate(ids):
            r, c = divmod(k, cols)
            box = (int(c * cw) + 4, int(r * ch) + 4, int((c + 1) * cw) - 4, int((r + 1) * ch) - 4)
            cell = keep_main(key(im.crop(box)))
            bb = cell.getbbox()
            if bb is None:
                print("빈 칸", iid)
                continue
            cell = cell.crop(bb)
            fit(cell, (58, 58)).crop((-3, -3, 61, 61)).save(os.path.join(EQUIP, iid + ".png"))
        print("자름", os.path.basename(files[0]), len(ids))


if __name__ == "__main__":
    main()
