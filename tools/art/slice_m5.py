#!/usr/bin/env python3
"""M5 그림 묶음 자르기 (art/이미지 프롬프트 (M5 그림 묶음)/).

1~3: 장비 아이콘 시트 (4x2 카드, 카드 아래 한글 이름) -> assets/sprites/equip/<id>.png (64x64, 투명)
4:   경기장 벽 (분홍 배경) -> assets/sprites/arena/wall_h.png, wall_v.png, corner.png
5:   궁극기 강화 6종 (6줄 x 6프레임, 검은 배경) -> assets/sprites/fx2/ult2_<이름>_<0~5>.png (투명, 가산용)

사용: python3 tools/art/slice_m5.py
"""
import glob
import os
from collections import deque

from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art", "이미지 프롬프트 (M5 그림 묶음)")
EQUIP = os.path.join(ROOT, "assets", "sprites", "equip")
ARENA = os.path.join(ROOT, "assets", "sprites", "arena")
FX2 = os.path.join(ROOT, "assets", "sprites", "fx2")

ICON_IDS = [
    ["w_ember_blade", "w_gale_bow", "w_moon_sickle", "w_giant_maul", "w_twin_fang", "w_storm_staff", "w_venom_whip", "w_blood_axe"],
    ["a_leather_vest", "a_iron_mail", "a_wind_cloak", "a_bulwark_plate", "a_thorn_coat", "a_sage_robe", "a_berserk_harness", "a_spirit_shroud"],
    ["t_lodestone", "t_hourglass", "t_eagle_ring", "t_phoenix_plume", "t_rune_stone", "t_witch_charm", "t_gambler_dice", "t_prism_lens"],
]
# 미리보기(1376x768)에서 잰 카드 칸 (비율)
COL_X = [18 / 1376, 357 / 1376, 695 / 1376, 1033 / 1376]
COL_W = 325 / 1376
ROW_Y = [15 / 768, 392 / 768]
ROW_H = 360 / 768
ICON_PART = 0.80  # 카드 위쪽 80% 만 (아래는 이름 글자)

ULT = [("ult2_citadel_dome", (120, 110)), ("ult2_rune_circle", (120, 120)), ("ult2_execution_x", (110, 100)),
       ("ult2_chorus_wave", (140, 136)), ("ult2_sanctuary_pillar", (140, 136)), ("ult2_legion_gate", (120, 110))]


def src(prefix):
    return sorted(glob.glob(os.path.join(SRC, prefix + "*.png")))[0]


def flood_bg(im, tol):
    """테두리에서 시작해 배경색과 비슷한 칸을 지운다 (아이콘 안쪽 어두운 색은 남는다)."""
    im = im.convert("RGBA")
    w, h = im.size
    px = im.load()
    bg = px[4, 4][:3]
    seen = bytearray(w * h)
    q = deque()
    for x in range(w):
        q.append((x, 0)); q.append((x, h - 1))
    for y in range(h):
        q.append((0, y)); q.append((w - 1, y))
    while q:
        x, y = q.popleft()
        i = y * w + x
        if seen[i]:
            continue
        seen[i] = 1
        r, g, b, a = px[x, y]
        if abs(r - bg[0]) + abs(g - bg[1]) + abs(b - bg[2]) > tol:
            continue
        px[x, y] = (0, 0, 0, 0)
        if x > 0: q.append((x - 1, y))
        if x < w - 1: q.append((x + 1, y))
        if y > 0: q.append((x, y - 1))
        if y < h - 1: q.append((x, y + 1))
    # 고리 안쪽처럼 갇힌 배경도 지운다 (배경색과 거의 같은 칸)
    for y in range(h):
        for x in range(w):
            r, g, b, a = px[x, y]
            if a and abs(r - bg[0]) + abs(g - bg[1]) + abs(b - bg[2]) <= 12:
                px[x, y] = (0, 0, 0, 0)
    return im


def crisp_down(im, size):
    """프리멀티 BOX 축소 뒤 알파를 또렷하게 (도트 느낌 유지)."""
    im = im.convert("RGBA")
    pre = Image.new("RGBA", im.size)
    sp, dp = im.load(), pre.load()
    for y in range(im.size[1]):
        for x in range(im.size[0]):
            r, g, b, a = sp[x, y]
            dp[x, y] = (r * a // 255, g * a // 255, b * a // 255, a)
    small = pre.resize(size, Image.BOX)
    p = small.load()
    for y in range(size[1]):
        for x in range(size[0]):
            r, g, b, a = p[x, y]
            if a < 110:
                p[x, y] = (0, 0, 0, 0)
            else:
                p[x, y] = (min(255, r * 255 // a), min(255, g * 255 // a), min(255, b * 255 // a), 255)
    return small


def fit(im, box, crisp=True):
    bw, bh = box
    w, h = im.size
    k = min(bw / w, bh / h)
    nw, nh = max(1, round(w * k)), max(1, round(h * k))
    small = crisp_down(im, (nw, nh)) if crisp else im.resize((nw, nh), Image.LANCZOS)
    out = Image.new("RGBA", box, (0, 0, 0, 0))
    out.paste(small, ((bw - nw) // 2, (bh - nh) // 2))
    return out


def icons():
    os.makedirs(EQUIP, exist_ok=True)
    for sheet, ids, part in zip(["1.", "2.", "3."], ICON_IDS, [ICON_PART, 1.0, 0.74]):
        im = Image.open(src(sheet)).convert("RGBA")
        W, H = im.size
        # 오른쪽 아래 반짝이 워터마크를 주변 배경색으로 덮는다
        wx, wy = int(W * 0.935), int(H * 0.89)
        bgc = im.getpixel((wx - 40, wy))
        for y in range(wy, min(H, int(H * 0.975))):
            for x in range(wx, min(W, int(W * 0.985))):
                im.putpixel((x, y), bgc)
        for k, iid in enumerate(ids):
            r, c = divmod(k, 4)
            x0, y0 = int(COL_X[c] * W) + 6, int(ROW_Y[r] * H) + 6
            cw, ch = int(COL_W * W) - 12, int(ROW_H * H * part)
            cell = flood_bg(im.crop((x0, y0, x0 + cw, y0 + ch)), 40)
            bb = cell.getbbox()
            if bb is None:
                print("빈 칸", iid)
                continue
            cell = cell.crop(bb)
            fit(cell, (60, 60)).crop((-2, -2, 62, 62)).save(os.path.join(EQUIP, iid + ".png"))
        print("아이콘", sheet, len(ids))


def is_magenta(p):
    r, g, b = p[:3]
    return r > 100 and b > 100 and g < 110 and abs(r - b) < 90


def walls():
    os.makedirs(ARENA, exist_ok=True)
    im = Image.open(src("4.")).convert("RGBA")
    W, H = im.size
    px = im.load()
    for y in range(H):
        for x in range(W):
            if is_magenta(px[x, y]):
                px[x, y] = (0, 0, 0, 0)
    # 오른쪽 아래 반짝이 워터마크 지우기
    for y in range(int(H * 0.86), H):
        for x in range(int(W * 0.9), W):
            px[x, y] = (0, 0, 0, 0)
    cols = [any(px[x, y][3] > 0 for y in range(0, H, 3)) for x in range(W)]
    segs, s = [], None
    for x, on in enumerate(cols + [False]):
        if on and s is None:
            s = x
        elif not on and s is not None:
            if x - s > 40:
                segs.append((s, x))
            s = None
    print("벽 조각", segs)
    pieces = []
    for a, b in segs[:3]:
        part = im.crop((a, 0, b, H))
        pieces.append(part.crop(part.getbbox()))
    h_piece, v_piece, corner = pieces
    # 가로 벽: 높이 24 로 (이음 반복), 세로 벽: 너비 24, 모서리: 24x24 안에
    hw = round(h_piece.size[0] * 24 / h_piece.size[1])
    crisp_down(h_piece, (hw, 24)).save(os.path.join(ARENA, "wall_h.png"))
    vh = round(v_piece.size[1] * 24 / v_piece.size[0])
    crisp_down(v_piece, (24, vh)).save(os.path.join(ARENA, "wall_v.png"))
    fit(corner, (24, 24)).save(os.path.join(ARENA, "corner.png"))


def ults():
    os.makedirs(FX2, exist_ok=True)
    im = Image.open(src("5.")).convert("RGB")
    W, H = im.size
    px = im.load()
    # 마지막 칸 오른쪽 아래 반짝이 워터마크
    cx, cy, rr = int(W * 0.94), int(H * 0.952), int(W * 0.03)
    for y in range(cy - rr, min(H, cy + rr)):
        for x in range(cx - rr, min(W, cx + rr)):
            px[x, y] = (0, 0, 0)
    cw, ch = W / 6, H / 6
    for r, (name, box) in enumerate(ULT):
        cells = []
        for c in range(6):
            cell = im.crop((int(c * cw), int(r * ch), int((c + 1) * cw), int((r + 1) * ch)))
            # 검은 배경 -> 투명 (밝기를 알파로, 색은 되돌린다: 가산 블렌딩과 같은 모양)
            rgba = Image.new("RGBA", cell.size)
            sp, dp = cell.load(), rgba.load()
            for y in range(cell.size[1]):
                for x in range(cell.size[0]):
                    R, G, B = sp[x, y]
                    a = max(R, G, B)
                    if a < 18:
                        dp[x, y] = (0, 0, 0, 0)
                    else:
                        dp[x, y] = (min(255, R * 255 // a), min(255, G * 255 // a), min(255, B * 255 // a), a)
            cells.append(rgba)
        # 줄 전체가 같은 자리에 오게 합친 범위로 자른다
        bb = None
        for cimg in cells:
            b = cimg.getbbox()
            if b:
                bb = b if bb is None else (min(bb[0], b[0]), min(bb[1], b[1]), max(bb[2], b[2]), max(bb[3], b[3]))
        for c, cimg in enumerate(cells):
            fit(cimg.crop(bb), box, crisp=False).save(os.path.join(FX2, "%s_%d.png" % (name, c)))
        print("궁극기", name, bb)


if __name__ == "__main__":
    icons()
    walls()
    ults()
