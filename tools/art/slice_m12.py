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
    ("2.", ["bat_swarm"], (4, 1)),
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
                cells.append(keep_main(key(im.crop(box))))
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
                defringe(out).save(os.path.join(OUT, "%s_walk_%d.png" % (eid, i)))
            print("자름", os.path.basename(files[0]), "->", eid, cols, "프레임", (nw, nh), "칸", n)


if __name__ == "__main__":
    main(sys.argv[1:])
