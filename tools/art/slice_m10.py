#!/usr/bin/env python3
"""M10 새 적 자르기 (art/이미지 프롬프트 (M10 새 적)/).

그림 하나에 적 하나 (분홍 배경) -> assets/sprites/enemies/<id>.png (56x56, 투명).
분홍을 지우고 가장 큰 덩어리(와 견줄 만한 것)만 남긴 뒤 54 안에 맞춘다.

사용: python3 tools/art/slice_m10.py
"""
import glob
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from slice_m5 import fit  # noqa: E402
from slice_m11 import key, keep_main  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art", "이미지 프롬프트 (M10 새 적)")
OUT = os.path.join(ROOT, "assets", "sprites", "enemies")
ITEMS = [("1.", "bloater"), ("2.", "ember_shaman"), ("3.", "wolf")]
FACE_LEFT = {"wolf"} # 받은 그림이 왼쪽을 본다
SIZE = {"wolf": 84, "bloater": 84, "ember_shaman": 64} # 큰 적은 더 크게 잘라 확대해도 또렷하게 (기본 56)


def defringe(im, passes=2):
    """가장자리에 남은 보랏빛(분홍 배경이 섞인) 점을 지운다."""
    px = im.load()
    w, h = im.size
    for _ in range(passes):
        kill = []
        for y in range(h):
            for x in range(w):
                r, g, b, a = px[x, y]
                if not a or not (r > g + 25 and b > g + 25 and abs(r - b) < 70):
                    continue
                for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    nx, ny = x + dx, y + dy
                    if not (0 <= nx < w and 0 <= ny < h) or px[nx, ny][3] == 0:
                        kill.append((x, y))
                        break
        for x, y in kill:
            px[x, y] = (0, 0, 0, 0)
    return im


def main():
    for prefix, eid in ITEMS:
        files = sorted(glob.glob(os.path.join(SRC, prefix + "*.png")))
        if not files:
            print("없음", prefix)
            continue
        im = Image.open(files[0]).convert("RGBA")
        # 큰 그림은 먼저 줄여 덩어리 찾기를 빠르게 (도트는 이미 크게 그려져 있다)
        if im.width > 512:
            k = 512 / im.width
            im = im.resize((512, round(im.height * k)), Image.NEAREST)
        cell = keep_main(key(im))
        bb = cell.getbbox()
        if bb is None:
            print("빈 그림", eid)
            continue
        n = SIZE.get(eid, 56)
        out = fit(cell.crop(bb), (n - 2, n - 2)).crop((-1, -1, n - 1, n - 1))
        if eid in FACE_LEFT:
            # 게임은 그림이 오른쪽을 본다고 보고 왼쪽으로 갈 때 뒤집는다
            out = out.transpose(Image.FLIP_LEFT_RIGHT)
        defringe(out).save(os.path.join(OUT, eid + ".png"))
        print("자름", os.path.basename(files[0]), "->", eid)


if __name__ == "__main__":
    main()
