"""M10 새 적 움직임 시트(4~6번)를 프레임 그림으로 자른다.

art/이미지 프롬프트 (M10 새 적)/4. 굶주린 늑대 걷기·달리기.png (4×2: 위 걷기, 아래 달리기)
                              5. 부푼 시체 걷기.png (4×1)
                              6. 잿불 주술사 걷기.png (4×1)
-> assets/sprites/enemies/<id>_walk_0~3.png, wolf_run_0~3.png

시트의 모든 프레임을 같은 배율로 줄이고(가장 큰 프레임 기준), 칸 안의 자리(발 높이)를 그대로 두어
프레임을 넘겨도 몸이 흔들리지 않게 한다.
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
SRC = os.path.join(ROOT, "art", "이미지 프롬프트 (M10 새 적)")
OUT = os.path.join(ROOT, "assets", "sprites", "enemies")
# 접두, id, 칸(가로, 세로), 줄 이름, 그림 크기
SHEETS = [
    ("4.", "wolf", (4, 2), ["walk", "run"], 84),
    ("5.", "bloater", (4, 1), ["walk"], 84),
    ("6.", "ember_shaman", (4, 1), ["walk"], 64),
]


def main(only=None):
    for prefix, eid, (cols, rows), names, n in SHEETS:
        if only and eid not in only:
            continue
        files = sorted(glob.glob(os.path.join(SRC, prefix + "*.png")))
        if not files:
            print("없음", prefix)
            continue
        im = Image.open(files[0]).convert("RGBA")
        cw, ch = im.width / cols, im.height / rows
        cells = []
        for r in range(rows):
            for c in range(cols):
                box = (round(c * cw), round(r * ch), round((c + 1) * cw), round((r + 1) * ch))
                cells.append(keep_main(key(im.crop(box))))
        # 모든 프레임을 덮는 상자 (칸 좌표) — 같은 배율, 같은 자리
        bbs = [cl.getbbox() for cl in cells if cl.getbbox()]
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
            out.paste(small, ((n - nw) // 2, n - 1 - nh)) # 발을 아래에 붙인다
            name = "%s_%s_%d.png" % (eid, names[i // cols], i % cols)
            defringe(out).save(os.path.join(OUT, name))
        print("자름", os.path.basename(files[0]), "->", eid, len(cells), "프레임", (nw, nh))


if __name__ == "__main__":
    main(sys.argv[1:])
