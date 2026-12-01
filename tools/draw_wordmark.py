"""Draws brand/avet_wordmark.svg (white letters, the red stroke and dot) as a PNG without an SVG library: its few shapes
are drawn by hand (the A-V stroke with mitred corners and its clips, the dot, the slanted E and T).

Usage: python draw_wordmark.py <out.png> [height] [accent as RRGGBB, the red by default]"""
import math
import sys

from PIL import Image, ImageDraw

VIEW = (-4, -4, 103.23, 28)  # the SVG's viewBox: x, y, width, height
STROKE = [(-3.16, 30.73), (16.82, 0.00), (29.82, 20.00), (49.79, -10.73)]
HALF = 6.4 / 2
RED = (227, 38, 31, 255)
WHITE = (255, 255, 255, 255)
SKEW = math.tan(math.radians(33.024))
RECTS = [  # x, y, w, h: the E and the T, slanted
    (37.43, 0.00, 7.63, 20.00), (37.43, 0.00, 19.00, 6.40), (37.43, 7.30, 15.20, 5.40), (37.43, 13.60, 19.00, 6.40),
    (60.23, 0.00, 22.00, 6.40), (67.42, 0.00, 7.63, 20.00),
]


def _offset(p, q, d):
    dx, dy = q[0] - p[0], q[1] - p[1]
    n = math.hypot(dx, dy)
    nx, ny = -dy / n * d, dx / n * d
    return (p[0] + nx, p[1] + ny), (q[0] + nx, q[1] + ny)


def _meet(a1, a2, b1, b2):
    x1, y1 = a1
    x2, y2 = a2
    x3, y3 = b1
    x4, y4 = b2
    den = (x1 - x2) * (y3 - y4) - (y1 - y2) * (x3 - x4)
    t = ((x1 - x3) * (y3 - y4) - (y1 - y3) * (x3 - x4)) / den
    return x1 + t * (x2 - x1), y1 + t * (y2 - y1)


def _outline(pts, half):
    """The polygon of a thick polyline with mitred joins."""
    sides = []
    for d in (half, -half):
        segs = [_offset(pts[i], pts[i + 1], d) for i in range(len(pts) - 1)]
        line = [segs[0][0]]
        for i in range(len(segs) - 1):
            line.append(_meet(segs[i][0], segs[i][1], segs[i + 1][0], segs[i + 1][1]))
        line.append(segs[-1][1])
        sides.append(line)
    return sides[0] + sides[1][::-1]


def draw(out, height=560, accent=None):
    red_col = RED if accent is None else (*bytes.fromhex(accent), 255)
    k = 4
    s = height * k / VIEW[3]
    w = round(VIEW[2] * s)
    h = height * k

    def at(p):
        return ((p[0] - VIEW[0]) * s, (p[1] - VIEW[1]) * s)

    img = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    stroke = [at(p) for p in _outline(STROKE, HALF)]
    # the white stroke: clipped to the letters' height (0..20)
    m = Image.new('L', (w, h), 0)
    ImageDraw.Draw(m).polygon(stroke, fill=255)
    clip = Image.new('L', (w, h), 0)
    ImageDraw.Draw(clip).rectangle((*at((-50, 0)), *at((350, 20))), fill=255)
    white = Image.new('L', (w, h), 0)
    white.paste(m, (0, 0), clip)
    img.paste(WHITE, (0, 0), white)
    # the red part: the same stroke left of x 16.82 (the A's left leg)
    clip2 = Image.new('L', (w, h), 0)
    ImageDraw.Draw(clip2).rectangle((*at((-50, 0)), *at((16.82, 20))), fill=255)
    red = Image.new('L', (w, h), 0)
    red.paste(white, (0, 0), clip2)
    img.paste(red_col, (0, 0), red)
    d = ImageDraw.Draw(img)
    cx, cy = at((16.82, 14.0))
    r = 1.5 * s
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=red_col)
    # the E and the T: x' = x + tan(33°)·(20 − y)
    for x, y, rw, rh in RECTS:
        corners = [(x, y), (x + rw, y), (x + rw, y + rh), (x, y + rh)]
        d.polygon([at((px + SKEW * (20 - py), py)) for px, py in corners], fill=WHITE)
    img = img.resize((w // k, h // k), Image.LANCZOS)
    img.crop(img.getbbox()).save(out)
    print(out, img.size)


if __name__ == '__main__':
    draw(sys.argv[1], *(int(sys.argv[2]),) if len(sys.argv) > 2 else (), *sys.argv[3:4])
