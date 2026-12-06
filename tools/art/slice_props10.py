"""맵 장식 5종(art/.../10. 폐허 맵 장식 5종 다시 ...png)을 잘라 assets/sprites/props/ 에 넣는다.

python3 tools/art/slice_props10.py
- 회색 배경: 가장자리에서 번지는 채우기로 투명하게. 배경과 이어진 어두운 회색(그림자)은 반투명 검정으로 남긴다.
- 물체 5개는 가로로 놓여 있어 세로 열 투영의 빈칸으로 나눈다. 오른쪽 아래 별 표식은 버린다.
- 기존 장식과 같은 크기(높이 약 30~50px)로 줄인다.
"""
import glob, os
from collections import deque
import numpy as np
from PIL import Image

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
SRC = glob.glob(os.path.join(ROOT, "art", "추가로 생성할 이미지 프롬프트 (M4*", "10.*.png"))[0]
OUT = os.path.join(ROOT, "assets", "sprites", "props")
NAMES = ["gravestone", "statue_head", "rubble", "obelisk", "root_block"]
SCALE = 1.0 / 11.0

im = np.asarray(Image.open(SRC).convert("RGB")).astype(np.int16)
H, W, _ = im.shape
im = im[: int(H * 0.78)]  # 아래쪽 별 표식 제외
H = im.shape[0]
border = np.concatenate([im[0], im[-1], im[:, 0], im[:, -1]])
bg = np.median(border, axis=0)
v = im.max(axis=2)
sat = im.max(axis=2) - im.min(axis=2)
near_bg = np.abs(im - bg).max(axis=2) < 16
shadowish = (sat < 16) & (v >= 52) & (v < bg.max() + 16)

# 가장자리에서 배경(+그림자) 채우기
reach = np.zeros((H, W), bool)
q = deque()
for x in range(W):
    for y in (0, H - 1):
        if shadowish[y, x] and not reach[y, x]:
            reach[y, x] = True; q.append((y, x))
for y in range(H):
    for x in (0, W - 1):
        if shadowish[y, x] and not reach[y, x]:
            reach[y, x] = True; q.append((y, x))
while q:
    y, x = q.popleft()
    for ny, nx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
        if 0 <= ny < H and 0 <= nx < W and not reach[ny, nx] and shadowish[ny, nx]:
            reach[ny, nx] = True; q.append((ny, nx))

# 빛 번짐(오벨리스크 둘레의 푸른 빛): 배경에서 이어지는 밝은 색 띤 픽셀. 검은 윤곽선에서 멈춘다
glowish = (v > 80) & (sat >= 16) & ~reach
glow = np.zeros((H, W), bool)
q = deque()
ys, xs = np.where(glowish)
for y, x in zip(ys, xs):
    if (y > 0 and reach[y - 1, x]) or (y < H - 1 and reach[y + 1, x]) or (x > 0 and reach[y, x - 1]) or (x < W - 1 and reach[y, x + 1]):
        glow[y, x] = True; q.append((y, x))
while q:
    y, x = q.popleft()
    for ny, nx in ((y + 1, x), (y - 1, x), (y, x + 1), (y, x - 1)):
        if 0 <= ny < H and 0 <= nx < W and not glow[ny, nx] and glowish[ny, nx]:
            glow[ny, nx] = True; q.append((ny, nx))

rgba = np.zeros((H, W, 4), np.uint8)
rgba[..., :3] = np.clip(im, 0, 255)
rgba[..., 3] = 255
bgv = float(bg.max())
shadow = reach & ~near_bg
rgba[reach & near_bg, 3] = 0
a = np.clip((bgv - v) / (bgv - 52.0), 0, 1) * 150
rgba[shadow, :3] = 0
rgba[shadow, 3] = a[shadow].astype(np.uint8)
# 빛: 배경 회색을 빼고 남은 색만, 색이 진할수록 불투명하게
gsat = np.clip(sat / 120.0, 0, 1)
rgba[glow, :3] = np.clip((im[glow] - bg * 0.6) * 1.6, 0, 255).astype(np.uint8)
rgba[glow, 3] = (gsat[glow] * 170).astype(np.uint8)

solid = ~reach & ~glow
cols = solid.sum(axis=0) > 2
runs, x = [], 0
while x < W:
    if cols[x]:
        s = x
        while x < W and cols[x]:
            x += 1
        if x - s > 60:
            runs.append((s, x))
    x += 1
assert len(runs) == 5, runs
for name, (x0, x1) in zip(NAMES, runs):
    x0 = max(0, x0 - 40); x1 = min(W, x1 + 40)  # 그림자 포함 여유
    sub = rgba[:, x0:x1]
    alive = sub[..., 3] > 20
    ys = np.where(alive.any(axis=1))[0]; xs = np.where(alive.any(axis=0))[0]
    sub = sub[ys[0]: ys[-1] + 1, xs[0]: xs[-1] + 1]
    img = Image.fromarray(sub, "RGBA")
    w, h = max(1, round(img.width * SCALE)), max(1, round(img.height * SCALE))
    # 알파를 곱한 채로 줄여 가장자리 색이 번지지 않게
    pre = np.asarray(img).astype(np.float32)
    pre[..., :3] *= pre[..., 3:4] / 255.0
    small = np.asarray(Image.fromarray(pre.astype(np.uint8), "RGBA").resize((w, h), Image.BOX)).astype(np.float32)
    al = small[..., 3:4]
    small[..., :3] = np.where(al > 0, small[..., :3] * 255.0 / np.maximum(al, 1), 0)
    # 물체 몸통은 불투명하게, 그림자·빛은 반투명 그대로
    body = (al[..., 0] > 172)
    small[body, 3] = 255
    small[al[..., 0] < 12, 3] = 0
    out = Image.fromarray(np.clip(small, 0, 255).astype(np.uint8), "RGBA")
    out.save(os.path.join(OUT, name + ".png"))
    print(name, out.size)
