"""AVET Mini's launcher icon: AVET's mark and a blue "mini" under it. Writes icon/res, which sync.sh lays over the
resources copied from AVET. Needs Pillow."""
import math
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFont

OUT = Path(__file__).parent / 'res'
BLUE, WHITE, DARK, DOT = (47, 123, 255), (255, 255, 255), (21, 21, 21), (47, 47, 45)
SS = 4


def _thick(points, width):
    """The outline of a polyline of [width] with sharp (mitred) joints."""
    h = width / 2

    def side(sign):
        lines = []
        for (x1, y1), (x2, y2) in zip(points, points[1:]):
            dx, dy = x2 - x1, y2 - y1
            n = math.hypot(dx, dy)
            ox, oy = -dy / n * h * sign, dx / n * h * sign
            lines.append(((x1 + ox, y1 + oy), (dx, dy)))
        out = [lines[0][0]]
        for (p, d), (q, e) in zip(lines, lines[1:]):
            t = ((q[0] - p[0]) * e[1] - (q[1] - p[1]) * e[0]) / (d[0] * e[1] - d[1] * e[0])
            out.append((p[0] + d[0] * t, p[1] + d[1] * t))
        (p, d) = lines[-1]
        out.append((p[0] + d[0], p[1] + d[1]))
        return out

    return side(1) + side(-1)[::-1]


def mark(size, unit, origin):
    """The mark and the "mini" on a clear picture of [size] px: [unit] px to a unit of the 100-unit tile, whose corner
    is at [origin] px."""
    w = size * SS
    img = Image.new('RGBA', (w, w), (0, 0, 0, 0))

    def tile(x, y):
        return ((origin + x * unit) * SS, (origin + y * unit) * SS)

    def at(x, y):  # the mark's own coordinates
        return tile(50 + (x - 47.62) * .78, 41 + (y - 10) * .78)

    def mask():
        return Image.new('L', (w, w), 0)

    def poly(m, pts):
        ImageDraw.Draw(m).polygon([at(*p) for p in pts], fill=255)

    def paint(m, colour):
        img.paste(Image.new('RGBA', (w, w), colour + (255,)), (0, 0), m)

    stroke = mask()
    poly(stroke, _thick([(-3.16, 30.73), (16.82, 0), (29.82, 20), (49.79, -10.73)], 6.4))
    band = mask()
    poly(band, [(-50, 0), (350, 0), (350, 20), (-50, 20)])
    stroke = ImageChops.multiply(stroke, band)
    paint(stroke, WHITE)
    left = mask()
    poly(left, [(-50, 0), (16.82, 0), (16.82, 20), (-50, 20)])
    paint(ImageChops.multiply(stroke, left), BLUE)
    d = ImageDraw.Draw(img)
    d.ellipse([at(15.32, 12.5), at(18.32, 15.5)], fill=BLUE)
    skew = math.tan(math.radians(33.024))
    for x, y, bw, bh in [(37.43, 0, 7.63, 20), (37.43, 0, 19, 6.4), (37.43, 7.3, 15.2, 5.4), (37.43, 13.6, 19, 6.4),
                         (60.23, 0, 22, 6.4), (67.42, 0, 7.63, 20)]:
        corners = [(x, y), (x + bw, y), (x + bw, y + bh), (x, y + bh)]
        d.polygon([at(px - skew * (py - 20), py) for px, py in corners], fill=WHITE)
    d.rounded_rectangle([tile(29, 62), tile(71, 80)], radius=9 * unit * SS, fill=BLUE)
    font = ImageFont.truetype('C:/Windows/Fonts/arialbd.ttf', round(13.5 * unit * SS))
    d.text(tile(50, 70.6), 'mini', font=font, fill=WHITE, anchor='mm')
    return img.resize((size, size), Image.LANCZOS)


def sheet(size, unit, origin):
    """The dark dotted sheet."""
    w = size * SS
    img = Image.new('RGB', (w, w), DARK)
    d = ImageDraw.Draw(img)
    step, r = 4.6 * unit * SS, .5 * unit * SS
    y = (origin * SS) % step + step / 2
    while y < w + r:
        x = (origin * SS) % step + step / 2
        while x < w + r:
            d.ellipse([x - r, y - r, x + r, y + r], fill=DOT)
            x += step
        y += step
    return img.resize((size, size), Image.LANCZOS).convert('RGBA')


def save(path, img, **kw):
    path.parent.mkdir(parents=True, exist_ok=True)
    img.save(path, **kw)


# adaptive (Android 8 and later): 108 dp, of which the middle 72 are the tile
for d in ('drawable-nodpi', 'drawable-night-nodpi'):
    save(OUT / d / 'ic_launcher_bg.png', sheet(432, 2.88, 72))
    save(OUT / d / 'ic_launcher_foreground.png', mark(432, 2.88, 72))
# older Android: the whole picture is the tile
for name, size in (('mdpi', 48), ('hdpi', 72), ('xhdpi', 96), ('xxhdpi', 144), ('xxxhdpi', 192)):
    whole = sheet(size, size / 100, 0)
    whole.alpha_composite(mark(size, size / 100, 0))
    for file, radius in (('ic_launcher.webp', .22), ('ic_launcher_round.webp', .5)):
        m = Image.new('L', (size * SS, size * SS), 0)
        ImageDraw.Draw(m).rounded_rectangle([0, 0, size * SS - 1, size * SS - 1], radius=radius * size * SS, fill=255)
        cut = whole.copy()
        cut.putalpha(m.resize((size, size), Image.LANCZOS))
        save(OUT / f'mipmap-{name}' / file, cut, lossless=True)
