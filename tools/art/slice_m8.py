#!/usr/bin/env python3
"""M7 그림 묶음 + M8 이펙트 묶음 자르기 (art/추가 이미지/).

분홍 바탕 그림 (사당, 장비, 성소 제단, 스킬트리 능력치, 첫 화면 메뉴):
  분홍을 투명으로 바꾸고, 줄(가로 빈칸) -> 칸(세로 빈칸) 으로 물체를 나눈 뒤 작게 줄인다.
검은 바탕 이펙트 (궁극기 A·B, 회복·부활, 상태이상 A·B):
  같은 크기 칸으로 나누고, 밝기를 알파로 바꿔(가산 블렌딩과 같은 모양) 프레임마다 저장한다.
  오른쪽 아래 반짝이 워터마크가 겹치는 마지막 칸은 버린다. 빈 칸(프레임 없음)도 버린다.

사용: python3 tools/art/slice_m8.py
"""
import glob
import os
import unicodedata

import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = [os.path.join(ROOT, "art", d) for d in os.listdir(os.path.join(ROOT, "art"))
       if unicodedata.normalize("NFC", d) == "추가 이미지"][0]
SP = os.path.join(ROOT, "assets", "sprites")
FX2 = os.path.join(SP, "fx2")
ICONS = os.path.join(SP, "icons")
EQUIP = os.path.join(SP, "equip")
PROPS = os.path.join(SP, "props")


def src(name_part):
    key = unicodedata.normalize("NFC", name_part)
    hits = [p for p in glob.glob(os.path.join(SRC, "*.png"))
            if key in unicodedata.normalize("NFC", os.path.basename(p))]
    assert len(hits) == 1, (name_part, hits)
    return hits[0]


# ---------------------------------------------------------------- 분홍 바탕

def key_magenta(path, wm=True, enclosed=True):
    """분홍 바탕 -> 투명. enclosed=False 면 가장자리와 이어진 분홍만 지운다 (그림 안 분홍 소용돌이 보존)."""
    from PIL import ImageDraw
    a = np.asarray(Image.open(path).convert("RGBA")).copy()
    H, W, _ = a.shape
    r, g, b = a[..., 0].astype(int), a[..., 1].astype(int), a[..., 2].astype(int)
    mag = (r > 110) & (b > 110) & (g < 120) & (np.abs(r - b) < 90) & (np.minimum(r, b) - g > 60)
    if wm:  # 오른쪽 아래 반짝이 워터마크: 밝은 분홍빛 흰 점만 지운다 (어두운 돌은 남김)
        y0, x0 = int(H * 0.86), int(W * 0.9)
        box = a[y0:, x0:, :3].astype(int)
        light = (box.min(axis=2) > 120) | ((box[..., 0] > box[..., 1] + 15) & (box[..., 2] > box[..., 1] + 15))
        mag[y0:, x0:] |= light
    if not enclosed:
        m = Image.fromarray(np.where(mag, 255, 0).astype(np.uint8)).copy()
        m.load()
        seeds = [(x, y) for x in range(0, W, 16) for y in (2, H - 3)] + [(x, y) for y in range(0, H, 16) for x in (2, W - 3)]
        for xy in seeds:
            if m.getpixel(xy) == 255:
                ImageDraw.floodfill(m, xy, 128)
        mag = np.array(m.getdata(), dtype=np.uint8).reshape(H, W) == 128
    a[mag] = 0
    # 가장자리 분홍 번짐 줄이기
    pink = (~mag) & (r > g + 40) & (b > g + 40) & (a[..., 3] > 0)
    if enclosed:
        a[pink, 3] = (a[pink, 3] * 0.6).astype(np.uint8)
    return a


def segments(mask_1d, min_gap, min_len):
    segs, s, gap = [], None, 0
    for i, on in enumerate(list(mask_1d) + [False] * (min_gap + 1)):
        if on:
            if s is None:
                s = i
            gap = 0
            e = i
        elif s is not None:
            gap += 1
            if gap > min_gap:
                if e - s + 1 >= min_len:
                    segs.append((s, e + 1))
                s, gap = None, 0
    return segs


def objects(a, min_gap=20, min_len=40):
    """줄마다 [물체 RGBA 배열, ...]"""
    al = a[..., 3] > 40
    rows = segments(al.any(axis=1), min_gap, min_len)
    out = []
    for y0, y1 in rows:
        band = al[y0:y1]
        cols = segments(band.any(axis=0), min_gap, min_len)
        line = []
        for x0, x1 in cols:
            piece = a[y0:y1, x0:x1]
            m = piece[..., 3] > 40
            ys, xs = np.where(m)
            line.append(piece[ys.min():ys.max() + 1, xs.min():xs.max() + 1])
        out.append(line)
    return out


def crisp_down(arr, size):
    """프리멀티 BOX 축소 뒤 알파를 또렷하게 (도트 느낌 유지)."""
    f = arr.astype(np.float32) / 255.0
    pre = f.copy()
    pre[..., :3] *= f[..., 3:4]
    im = Image.fromarray((pre * 255).astype(np.uint8)).resize(size, Image.BOX)
    s = np.asarray(im).astype(np.float32) / 255.0
    al = s[..., 3:4]
    rgb = np.where(al > 0, s[..., :3] / np.maximum(al, 1e-6), 0)
    alpha = np.where(al > 0.43, 1.0, 0.0)
    out = np.concatenate([np.clip(rgb, 0, 1), alpha], axis=2)
    return Image.fromarray((out * 255).astype(np.uint8))


def fit(arr, box, pad=2):
    bw, bh = box
    h, w = arr.shape[:2]
    k = min((bw - pad * 2) / w, (bh - pad * 2) / h)
    nw, nh = max(1, round(w * k)), max(1, round(h * k))
    small = crisp_down(arr, (nw, nh))
    out = Image.new("RGBA", box, (0, 0, 0, 0))
    out.paste(small, ((bw - nw) // 2, (bh - nh) // 2))
    return out


def save(img, path):
    os.makedirs(os.path.dirname(path), exist_ok=True)
    img.save(path)


def shrines():
    rows = objects(key_magenta(src("맵 사당")), min_gap=30, min_len=60)
    assert len(rows) == 2, [len(r) for r in rows]
    kinds = ["life", "gale", "might", "swift", "magnet"]
    for suffix, line in zip(["", "_off"], rows):
        line = line[-5:]  # 첫 줄 맨 앞은 크기 비교용 마법사
        for kind, piece in zip(kinds, line):
            h, w = piece.shape[:2]
            th = 58
            tw = max(1, round(w * th / h))
            save(crisp_down(piece, (tw, th)), os.path.join(PROPS, "shrine_%s%s.png" % (kind, suffix)))
    print("사당", [len(r) for r in rows])


def icon_sheet(name_part, ids, out_dir, box, prefix="", min_gap=20, enclosed=True, even=False):
    a = key_magenta(src(name_part), enclosed=enclosed)
    if even:  # 한 줄에 같은 간격으로 붙은 원들: 전체 폭을 똑같이 나눈다
        ys, xs = np.where(a[..., 3] > 40)
        row = a[ys.min():ys.max() + 1, xs.min():xs.max() + 1]
        n, w = len(ids), row.shape[1]
        flat = []
        for i in range(n):
            piece = row[:, round(i * w / n):round((i + 1) * w / n)].copy()
            # 옆 원에서 넘어온 조각은 지운다: 가운데에서 먼 분홍빛 반투명
            yy, xx = np.where(piece[..., 3] > 40)
            flat.append(piece[yy.min():yy.max() + 1, xx.min():xx.max() + 1])
    else:
        rows = objects(a, min_gap=min_gap)
        flat = [p for line in rows for p in line]
    assert len(flat) == len(ids), (name_part, len(flat))
    for iid, piece in zip(ids, flat):
        save(fit(piece, box), os.path.join(out_dir, prefix + iid + ".png"))
    print(name_part, len(flat))


# ---------------------------------------------------------------- 검은 바탕 이펙트

def to_additive(cell):
    """검은 바탕 -> 투명 (밝기를 알파로, 색은 되돌린다)."""
    c = cell.astype(np.float32)
    a = c.max(axis=2)
    a = np.where(a < 14, 0, a)
    rgb = np.where(a[..., None] > 0, c * 255.0 / np.maximum(a[..., None], 1), 0)
    return np.dstack([np.clip(rgb, 0, 255), a]).astype(np.uint8)


def fx_sheet(name_part, rows, cols, specs, drop_last=True, vignette=()):
    """specs: 줄마다 (이름, 프레임 크기(w,h)). 모든 프레임에 같은 축소 비율을 써서 크기가 튀지 않게 한다."""
    im = np.asarray(Image.open(src(name_part)).convert("RGB")).copy()
    H, W, _ = im.shape
    if not drop_last:  # 마지막 칸을 쓰는 그림은 워터마크 자리만 지운다
        im[int(H * 0.88):, int(W * 0.92):] = 0
    ch, cw = H / rows, W / cols
    for r, (name, box) in enumerate(specs):
        if name is None:
            continue
        for old in glob.glob(os.path.join(FX2, name + "_*.png")):
            os.remove(old)
        cells = []
        for c in range(cols):
            if drop_last and r == rows - 1 and c == cols - 1:
                continue
            cell = im[int(r * ch):int((r + 1) * ch), int(c * cw):int((c + 1) * cw)]
            rgba = to_additive(cell)
            if r in vignette:  # 칸 전체를 채운 그림(서리 안개)은 가장자리를 부드럽게 지운다
                hh, ww = rgba.shape[:2]
                yy, xx = np.mgrid[0:hh, 0:ww]
                d = np.sqrt(((xx - ww / 2) / (ww / 2)) ** 2 + ((yy - hh / 2) / (hh / 2)) ** 2)
                fade = np.clip((1.0 - d) / 0.35, 0, 1)
                rgba[..., 3] = (rgba[..., 3] * fade).astype(np.uint8)
            if (rgba[..., 3] > 60).sum() < 40:
                continue  # 빈 칸
            cells.append(rgba)
        # 같은 줄은 한 비율로: 칸 크기 -> 프레임 크기
        bw, bh = box
        k = min(bw / cells[0].shape[1], bh / cells[0].shape[0])
        for i, rgba in enumerate(cells):
            img = Image.fromarray(rgba)
            nw, nh = max(1, round(img.size[0] * k)), max(1, round(img.size[1] * k))
            small = img.resize((nw, nh), Image.LANCZOS)
            out = Image.new("RGBA", box, (0, 0, 0, 0))
            out.paste(small, ((bw - nw) // 2, (bh - nh) // 2))
            save(out, os.path.join(FX2, "%s_%d.png" % (name, i)))
        print(name, len(cells), box)


def main():
    shrines()
    icon_sheet("생명력 흡수", ["n_blood_pendant", "r_vampire_ring"], EQUIP, (64, 64))
    icon_sheet("성소 제단", ["sanct_altar", "sanct_s_hp", "sanct_s_might", "sanct_s_gold",
                          "sanct_s_reroll", "sanct_s_banish", "sanct_s_pick", "sanct_s_revive"], ICONS, (64, 64))
    icon_sheet("스킬트리 능력치", ["hp", "armor", "might", "crit", "speed", "magnet", "duration", "status", "minion"],
               ICONS, (48, 48), prefix="stat_", enclosed=False, even=True)
    icon_sheet("첫 화면 메뉴", ["solo", "growth", "bag", "room", "update"], ICONS, (64, 64), prefix="menu_")

    fx_sheet("궁극기 새 화풍 A", 3, 8, [("ult3_citadel", (160, 180)), ("ult3_rune", (160, 180)),
                                    ("ult3_execution", (160, 180))])
    fx_sheet("궁극기 새 화풍 B", 3, 8, [("ult3_chorus", (160, 240)), ("ult3_sanctuary", (160, 240)),
                                    ("ult3_legion", (160, 240))])
    fx_sheet("회복·부활", 4, 8, [("heal_pulse", (64, 72)), ("heal_get", (56, 64)), ("heal_potion", (56, 64)),
                              ("rebirth_phoenix", (112, 125))])
    fx_sheet("상태이상 새 화풍 A", 5, 8, [("st2_burn", (24, 32)), ("st2_poison", (24, 32)), ("st2_freeze", (24, 32)),
                                     ("st2_bleed", (24, 32)), ("st2_shock", (24, 32))])
    fx_sheet("상태이상 새 화풍 B", 4, 8, [("st2_chill", (24, 32)), ("st2_vuln", (24, 32)), ("st2_blind", (24, 32)),
                                     ("st2_stagger", (24, 32))], drop_last=False, vignette=(0,))


if __name__ == "__main__":
    main()
