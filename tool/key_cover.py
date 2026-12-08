"""The README cover plate, 4K: the Galaxy S26 Ultra + Galaxy Watch9 green plate (Codex edit of the v5 duo
plate, docs/day/raw/cover/cover_s26_w9.png, 1536×1024 with 80 px of padding top and bottom) cropped to
16:9, enlarged to 3840×2160, and the real screens keyed into the green: the phone's Today screen
seven seconds before asr, and the watch already ringing the asr adhan, as built.
Output: docs/day/raw/cover_plate.png (read by test/cover_test.dart).

usage: python tool/key_cover.py [watch face] [output]   (numpy + OpenCV; the photo-region-upscale env has both)
Google Play's feature graphic: python tool/key_cover.py screen_watch_fajr_home.png cover_plate_play.png
(the watch counts down to fajr like the phone does, so both tell the same moment)
"""
import os
import sys

import cv2
import numpy as np

ROOT = os.path.join(os.path.dirname(__file__), '..')
RAW = os.path.join(ROOT, 'docs/day/raw')
W, H = 3840, 2160

src = cv2.imread(os.path.join(RAW, 'cover/cover_s26_w9.png'))
src = src[80:944]  # back to 16:9
up = cv2.resize(src, (W, H), interpolation=cv2.INTER_LANCZOS4)
up = cv2.addWeighted(up, 1.3, cv2.GaussianBlur(up, (0, 0), 1.4), -0.3, 0)
P = up.astype(np.float32)
b, g, r = P[..., 0], P[..., 1], P[..., 2]
green = np.clip(((g - np.maximum(r, b)) - 40) / 80, 0, 1)
hard = green > 0.5
split = int(W * 1268 / 3840)  # between the phone and the watch
phone = hard.copy(); phone[:, split:] = False
watch = hard.copy(); watch[:, :split] = False

# phone: the green quad's corners, grown a hair so the screenshot reaches under the soft edge
ys, xs = np.nonzero(phone)
s, d = xs + ys, xs - ys
tl, br = (xs[s.argmin()], ys[s.argmin()]), (xs[s.argmax()], ys[s.argmax()])
tr, bl = (xs[d.argmax()], ys[d.argmax()]), (xs[d.argmin()], ys[d.argmin()])
cx, cy = (tl[0] + br[0]) / 2, (tl[1] + br[1]) / 2
grow = lambda p, k=1.01: (cx + (p[0] - cx) * k, cy + (p[1] - cy) * k)
# the phone's Today screen: a screenshot from the owner's phone (Sakina 1.0.5), kept as docs/day/raw/shot_today.png
shot = cv2.imread(os.path.join(RAW, 'shot_today.png'))
sh, sw = shot.shape[:2]
# the front camera, punched into the screenshot where the phone has its hole
cv2.circle(shot, (sw // 2, int(sh * 0.021)), int(sw * 0.021), (0, 0, 0), -1, cv2.LINE_AA)
M = cv2.getPerspectiveTransform(np.float32([[0, 0], [sw, 0], [sw, sh], [0, sh]]), np.float32([grow(tl), grow(tr), grow(br), grow(bl)]))
wp = cv2.warpPerspective(shot, M, (W, H), flags=cv2.INTER_LANCZOS4).astype(np.float32)

# watch: the green circle's box
ys, xs = np.nonzero(watch)
x0, x1, y0, y1 = xs.min(), xs.max(), ys.min(), ys.max()
FACE = sys.argv[1] if len(sys.argv) > 1 else 'screen_watch_fajr.png'
OUT = sys.argv[2] if len(sys.argv) > 2 else 'cover_plate.png'
face = cv2.imread(os.path.join(RAW, FACE))
face = cv2.resize(face, (x1 - x0 + 5, y1 - y0 + 5), interpolation=cv2.INTER_AREA)
wl = np.zeros_like(P)
wl[y0 - 2:y0 - 2 + face.shape[0], x0 - 2:x0 - 2 + face.shape[1]] = face

pm = np.zeros_like(green); pm[:, :split] = green[:, :split]
wm = np.zeros_like(green); wm[:, split:] = green[:, split:]
o = P * (1 - pm[..., None]) + wp * 0.97 * pm[..., None]
o = o * (1 - wm[..., None]) + wl * 0.97 * wm[..., None]
# no green spill left on the edges
sp = np.clip(o[..., 1] - np.maximum(o[..., 0], o[..., 2]), 0, None)
o[..., 1] -= sp * 0.95
cv2.imwrite(os.path.join(RAW, OUT), np.clip(o, 0, 255).astype(np.uint8))
print(OUT, W, 'x', H, 'phone', tl, tr, br, bl, 'watch', (x0, y0, x1, y1))
