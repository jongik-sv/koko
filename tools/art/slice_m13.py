"""M13 직업 초상화 자르기.

art/이미지 프롬프트 (M13 직업 초상화)/<번호>. <이름> 초상화.png (1024×1024, 마젠타 배경)
-> assets/sprites/portraits/<직업>.png (256×256, 발을 아래에 맞춤)

게임은 이 파일이 있으면 직업 고르기 카드에 64×48 도트 대신 이것을 그린다 (ClassPortrait).
사용: python3 tools/art/slice_m13.py [직업 ...]
"""
import glob
import os
import sys

from PIL import Image

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from slice_m12 import edge_pink  # noqa: E402

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = os.path.join(ROOT, "art", "이미지 프롬프트 (M13 직업 초상화)")
OUT = os.path.join(ROOT, "assets", "sprites", "portraits")
SHEETS = [("1.", "knight"), ("2.", "mage"), ("3.", "hunter"), ("4.", "bell"), ("5.", "priest"), ("6.", "necro")]
N = 256


def premul_resize(im, size):
    """프리멀티 LANCZOS 축소 (테두리에 분홍·검은 테가 끼지 않게)."""
    import numpy as np
    a = np.array(im).astype(float)
    al = a[:, :, 3:4] / 255.0
    a[:, :, :3] *= al
    small = Image.fromarray(a.astype("uint8")).resize(size, Image.LANCZOS)
    b = np.array(small).astype(float)
    al2 = np.clip(b[:, :, 3:4] / 255.0, 1e-6, 1)
    b[:, :, :3] = np.clip(b[:, :, :3] / al2, 0, 255)
    b[b[:, :, 3] < 8] = 0
    return Image.fromarray(b.astype("uint8")).copy()


def key_dist(im, d=95):
    """배경색(FF00FF)과 색 거리 d 안의 점을 모두 지운다. 초상화에는 일부러 넣은 자홍이 없어서 갇힌 빈틈(사슬 고리 안)도 지운다.
    사냥꾼 낫의 보라(#B040FF 근처)는 거리 100 넘게 떨어져 남는다."""
    import numpy as np
    a = np.array(im.convert("RGBA")).astype(int)
    dist = np.sqrt((a[:, :, 0] - 255) ** 2 + a[:, :, 1] ** 2 + (a[:, :, 2] - 255) ** 2)
    a[dist < d] = 0
    return Image.fromarray(a.astype("uint8")).copy()


def main(only=None):
    os.makedirs(OUT, exist_ok=True)
    for prefix, cid in SHEETS:
        if only and cid not in only:
            continue
        files = sorted(glob.glob(os.path.join(SRC, prefix + " *.png")))
        if not files:
            print("없음", prefix, cid)
            continue
        im = key_dist(Image.open(files[0]))
        bb = im.getbbox()
        if not bb:
            print("빈 그림", cid)
            continue
        im = im.crop(bb)
        k = min((N - 4) / im.width, (N - 4) / im.height)
        sw, sh = max(1, round(im.width * k)), max(1, round(im.height * k))
        small = edge_pink(premul_resize(im, (sw, sh)))
        out = Image.new("RGBA", (N, N), (0, 0, 0, 0))
        out.paste(small, ((N - sw) // 2, N - 2 - sh))
        out.save(os.path.join(OUT, cid + ".png"))
        print("자름", os.path.basename(files[0]), "->", cid, (sw, sh))


if __name__ == "__main__":
    main(sys.argv[1:])
