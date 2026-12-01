"""Finds a device's black screen in a photo, so a real screenshot can be laid on it exactly.

usage: python tool/screen_quad.py <photo> <x0,y0,x1,y1> [phone|watch] [threshold]
prints the four corners (phone: top-left, top-right, bottom-right, bottom-left) or the ellipse (watch).
Needs numpy + OpenCV (the photo-region-upscale skill's env has both).
"""
import sys

import cv2
import numpy as np

path, box = sys.argv[1], [int(v) for v in sys.argv[2].split(',')]
kind = sys.argv[3] if len(sys.argv) > 3 else 'phone'
thr = int(sys.argv[4]) if len(sys.argv) > 4 else 22
img = cv2.imread(path)
x0, y0, x1, y1 = box
crop = cv2.cvtColor(img[y0:y1, x0:x1], cv2.COLOR_BGR2GRAY)
mask = (crop < thr).astype(np.uint8) * 255
mask = cv2.morphologyEx(mask, cv2.MORPH_CLOSE, np.ones((5, 5), np.uint8))
mask = cv2.morphologyEx(mask, cv2.MORPH_OPEN, np.ones((5, 5), np.uint8))
cs, _ = cv2.findContours(mask, cv2.RETR_EXTERNAL, cv2.CHAIN_APPROX_NONE)
c = max(cs, key=cv2.contourArea)
print('area', int(cv2.contourArea(c)))
if kind == 'watch':
    (cx, cy), (a, b), ang = cv2.fitEllipse(c)
    print(f'ellipse cx={cx + x0:.1f} cy={cy + y0:.1f} w={a:.1f} h={b:.1f} angle={ang:.1f}')
else:
    peri = cv2.arcLength(c, True)
    q = None
    for eps in np.linspace(0.01, 0.08, 30):
        a = cv2.approxPolyDP(c, eps * peri, True)
        if len(a) == 4:
            q = a.reshape(4, 2).astype(float)
            break
    if q is None:  # rounded corners: fall back to the min-area rectangle
        q = cv2.boxPoints(cv2.minAreaRect(c))
    q += [x0, y0]
    s = q.sum(1); d = np.diff(q, axis=1).ravel()
    tl, br = q[np.argmin(s)], q[np.argmax(s)]
    tr, bl = q[np.argmin(d)], q[np.argmax(d)]
    print('quad', ' '.join(f'{p[0]:.1f},{p[1]:.1f}' for p in (tl, tr, br, bl)))
