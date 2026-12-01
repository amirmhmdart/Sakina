"""Lays Sakina's real screens on the devices in the «يوم مع سكينة» photos (docs/day/raw/v4_*.png).

For each photo: enlarged 2x (Lanczos + a light unsharp), the screenshot warped onto the black screen in
perspective, masked by the screen's own darkness (so fingers and the bezel stay in front), dimmed to the
room's light, with the photo's own reflections and sun stripes added back on top (screen blend), the
front camera hole punched, and a faint glass sheen. Output: docs/day/raw/comp_*.png (3072×2048).

usage: python tool/day_composite.py          (numpy + OpenCV; the photo-region-upscale env has both)
"""
import os

import cv2
import numpy as np

ROOT = os.path.join(os.path.dirname(__file__), '..')
RAW = os.path.join(ROOT, 'docs/day/raw')
K = 2  # output scale

# corners in source pixels: top-left, top-right, bottom-right, bottom-left (as the screen reads)
SCENES = {
    # the round screen seen at an angle: the fitted ellipse (cx, cy, w, h, angle) and the watch's 12 o'clock
    # direction (degrees clockwise from straight up), so the screen leans with the wrist
    'fajr': dict(ellipse=(381.5, 526.8, 171, 182, 5.5), up=15, shot='docs/day/raw/screen_watch_fajr.png', dim=0.86, photo='v5_fajr_b'),
    'dhuhr': dict(quad=[(400, 155), (693, 155), (693, 797), (400, 797)], shot='docs/phone/today.jpg', dim=0.95, refl=1.0, radius=0.045),
    'asr': dict(quad=[(435, 700), (615, 638), (860, 868), (657, 953)], shot='docs/phone/mushaf.jpg', dim=0.82, refl=0.8, radius=0.05),
    'maghrib': dict(quad=[(888, 78), (1236, 76), (1237, 795), (889, 793)], shot='docs/phone/adhkar.jpg', dim=0.9, refl=0.6, radius=0.05),
    'isha': dict(quad=[(315, 510), (543, 472), (775, 765), (503, 823)], shot='docs/phone/quran.jpg', dim=0.86, refl=0.7, radius=0.05),
}


def big(img):
    up = cv2.resize(img, None, fx=K, fy=K, interpolation=cv2.INTER_LANCZOS4)
    blur = cv2.GaussianBlur(up, (0, 0), 1.2)
    return cv2.addWeighted(up, 1.35, blur, -0.35, 0)


def rounded_alpha(w, h, r):
    a = np.zeros((h, w), np.uint8)
    r = int(r)
    cv2.rectangle(a, (r, 0), (w - r, h), 255, -1)
    cv2.rectangle(a, (0, r), (w, h - r), 255, -1)
    for cx, cy in ((r, r), (w - r, r), (r, h - r), (w - r, h - r)):
        cv2.circle(a, (cx, cy), r, 255, -1, cv2.LINE_AA)
    return a


def screen_mask(photo, poly, thr=40):
    """The screen: inside the quad AND dark in the photo (fingers, bezel, glints stay)."""
    h, w = photo.shape[:2]
    m = np.zeros((h, w), np.uint8)
    cv2.fillPoly(m, [poly.astype(np.int32)], 255, cv2.LINE_AA)
    m = cv2.erode(m, np.ones((3, 3), np.uint8))
    lum = cv2.cvtColor(photo, cv2.COLOR_BGR2GRAY)
    dark = (lum < thr).astype(np.uint8) * 255
    dark = cv2.morphologyEx(dark, cv2.MORPH_CLOSE, np.ones((7, 7), np.uint8))
    m = cv2.bitwise_and(m, dark)
    return cv2.GaussianBlur(m, (0, 0), 1.1).astype(np.float32) / 255


def compose(name, s):
    photo = big(cv2.imread(os.path.join(RAW, s.get('photo', f'v4_{name}') + '.png')))
    shot = cv2.imread(os.path.join(ROOT, s['shot']), cv2.IMREAD_COLOR).astype(np.float32)
    h, w = shot.shape[:2]
    if 'ellipse' in s:
        cx, cy, ew, eh, ang = s['ellipse']
        cx, cy, a, b = cx * K, cy * K, ew * K / 2 - 1, eh * K / 2 - 1
        t = np.radians(ang)
        R = np.array([[np.cos(t), -np.sin(t)], [np.sin(t), np.cos(t)]])
        up = np.radians(s['up'])
        want = np.array([np.sin(up), -np.cos(up)])  # 12 o'clock on the photo
        best = None
        for psi in np.radians(np.arange(0, 360, 0.25)):
            P = np.array([[np.cos(psi), -np.sin(psi)], [np.sin(psi), np.cos(psi)]])
            M = R @ np.diag([a, b]) @ P
            top = M @ np.array([0, -1.0])
            right = M @ np.array([1.0, 0])
            if top[0] * right[1] - top[1] * right[0] <= 0:  # keep it unmirrored (12 → 3 o'clock turns clockwise)
                continue
            err = 1 - np.dot(top / np.linalg.norm(top), want)
            if best is None or err < best[0]:
                best = (err, M)
        M = best[1]
        # the screenshot's centre and unit circle → the ellipse
        sc = np.array([[2 / w, 0, -1], [0, 2 / h, -1]])  # pixels → unit square [-1, 1]
        A = M @ sc
        A[:, 2] += [cx, cy]
        warp = cv2.warpAffine(shot, A.astype(np.float32), (photo.shape[1], photo.shape[0]), flags=cv2.INTER_LANCZOS4)
        m = np.zeros(photo.shape[:2], np.uint8)
        cv2.ellipse(m, ((cx, cy), (2 * a, 2 * b), ang), 255, -1, cv2.LINE_AA)
        mask = cv2.GaussianBlur(m, (0, 0), 1.0).astype(np.float32) / 255
        refl = 0.35
    elif 'watch' in s:
        (cx, cy), d = s['watch']
        cx, cy, d = cx * K, cy * K, d * K
        src = np.float32([[0, 0], [w, 0], [0, h]])
        dst = np.float32([[cx - d / 2, cy - d / 2], [cx + d / 2, cy - d / 2], [cx - d / 2, cy + d / 2]])
        warp = cv2.warpAffine(shot, cv2.getAffineTransform(src, dst), (photo.shape[1], photo.shape[0]), flags=cv2.INTER_LANCZOS4)
        m = np.zeros(photo.shape[:2], np.uint8)
        cv2.circle(m, (int(cx), int(cy)), int(d / 2) - 1, 255, -1, cv2.LINE_AA)
        mask = cv2.GaussianBlur(m, (0, 0), 1.0).astype(np.float32) / 255
        refl = 0.35
    else:
        q = np.float32(s['quad']) * K
        # the screenshot's own corners are rounded; then the hole for the front camera
        alpha = rounded_alpha(w, h, w * s['radius'] * 2.2)
        shot = shot * (alpha[..., None] / 255.0)
        cv2.circle(shot, (w // 2, int(h * 0.022)), int(w * 0.022), (0, 0, 0), -1, cv2.LINE_AA)
        mtx = cv2.getPerspectiveTransform(np.float32([[0, 0], [w, 0], [w, h], [0, h]]), q)
        warp = cv2.warpPerspective(shot, mtx, (photo.shape[1], photo.shape[0]), flags=cv2.INTER_LANCZOS4)
        mask = screen_mask(photo, q)
        refl = s['refl']
    p = photo.astype(np.float32) / 255
    lit = np.clip(warp / 255 * s['dim'], 0, 1)
    # the room's light on the glass: reflections and sun stripes already in the photo's black screen
    lit = 1 - (1 - lit) * (1 - np.clip(p * refl * 1.4, 0, 1))
    # glass sheen, top-left to bottom-right
    ys, xs = np.mgrid[0:p.shape[0], 0:p.shape[1]].astype(np.float32)
    sheen = np.clip(1 - ((xs / p.shape[1]) + (ys / p.shape[0])), 0, 1) * 0.035
    lit = np.clip(lit + sheen[..., None], 0, 1)
    out = p * (1 - mask[..., None]) + lit * mask[..., None]
    cv2.imwrite(os.path.join(RAW, f'comp_{name}.png'), (out * 255).round().astype(np.uint8))
    print(name, 'ok', out.shape[1], 'x', out.shape[0])


if __name__ == '__main__':
    for n, s in SCENES.items():
        compose(n, s)
