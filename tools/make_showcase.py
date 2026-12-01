"""The pictures of the README in Atlas's look: phones in a frame over a deep blue sheet with a faint map grid.

Usage:
  python make_showcase.py pair <dark.png> <light.png> <out.jpg>      two phones side by side (dark left, light right)
  python make_showcase.py hero <wordmark.png> <out.jpg> <a.png> ...  the README's head: the wordmark, the words, phones
  python make_showcase.py row <out.jpg> <a.png> <b.png> ...           phones in a row (the looks side by side)
  python make_showcase.py gif <video.mp4> <out.gif> [out.mp4]          the home screen's motion in a phone, as a GIF

The screenshots are the phone's own (1080 wide); the status bar is cut off (its time and icons say nothing here)."""
import sys

from PIL import Image, ImageDraw, ImageFilter, ImageFont

FONTS = 'C:/dev/avet/app/assets/fonts/'
STATUS = 110  # the status bar's height in a 1080-wide screenshot


def sheet(w, h):
    """Atlas's sheet: a deep navy, a soft blue light from the top right and the bottom left, a faint grid of
    meridians and parallels like the map's."""
    import numpy as np
    yy, xx = np.mgrid[0:h, 0:w].astype('float32')
    t = (yy / max(1, h - 1))[..., None]
    top, bottom = np.array([6, 11, 26], 'float32'), np.array([13, 27, 60], 'float32')
    img = top + (bottom - top) * t
    for cx, cy, r, col, k in [
        (w * .86, h * .12, max(w, h) * .6, (47, 107, 255), .42),
        (w * .08, h * .95, max(w, h) * .5, (30, 70, 190), .30),
    ]:
        dist = np.sqrt((xx - cx) ** 2 + (yy - cy) ** 2) / r
        a = np.clip(1 - dist, 0, 1) ** 2 * k
        img = img + np.array(col, 'float32') * a[..., None]
    img = Image.fromarray(np.clip(img, 0, 255).astype('uint8')).convert('RGBA')
    # the map's grid: parallels as gentle arcs, meridians leaning a little to the middle
    lines = Image.new('RGBA', (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(lines)
    step = max(w, h) / 11
    for i in range(-2, 16):
        y0 = i * step * .8
        d.line([(x, y0 + (x - w / 2) ** 2 / (w * 3.2)) for x in range(-20, w + 21, 20)],
               fill=(120, 160, 255, 18), width=1)
    for i in range(-3, 16):
        x0 = i * step
        d.line([(x0 + (x0 - w / 2) * (y / h) * .18, y) for y in range(-20, h + 21, 20)],
               fill=(120, 160, 255, 13), width=1)
    return Image.alpha_composite(img, lines)


def phone(shot, width):
    """The screenshot in a phone's frame (status bar cut off), with its shadow: RGBA, a little larger than [width]."""
    screen = shot.convert('RGB').crop((0, STATUS, shot.width, shot.height))
    sw = width
    sh = round(screen.height * sw / screen.width)
    screen = screen.resize((sw, sh), Image.LANCZOS)
    bezel = round(sw * .032)
    r_in = round(sw * .085)
    r_out = r_in + bezel
    fw, fh = sw + 2 * bezel, sh + 2 * bezel
    pad = round(sw * .12)
    out = Image.new('RGBA', (fw + 2 * pad, fh + 2 * pad), (0, 0, 0, 0))
    # the shadow
    sh_mask = Image.new('L', out.size, 0)
    ImageDraw.Draw(sh_mask).rounded_rectangle(
        (pad, pad + round(sw * .05), pad + fw, pad + fh + round(sw * .05)), r_out, fill=170)
    sh_mask = sh_mask.filter(ImageFilter.GaussianBlur(sw * .06))
    out.paste((0, 0, 8, 255), (0, 0), sh_mask)
    # the frame: dark metal, a thin light rim
    frame = ImageDraw.Draw(out)
    frame.rounded_rectangle((pad, pad, pad + fw, pad + fh), r_out, fill=(18, 19, 24, 255))
    frame.rounded_rectangle((pad, pad, pad + fw, pad + fh), r_out, outline=(70, 76, 92, 255), width=max(2, sw // 260))
    frame.rounded_rectangle((pad + 3, pad + 3, pad + fw - 3, pad + fh - 3), r_out - 3,
                            outline=(8, 8, 12, 255), width=max(1, sw // 400))
    # the screen
    m = Image.new('L', (sw, sh), 0)
    ImageDraw.Draw(m).rounded_rectangle((0, 0, sw - 1, sh - 1), r_in, fill=255)
    out.paste(screen, (pad + bezel, pad + bezel), m)
    return out


def pair(dark, light, out):
    w, h = 1300, 1250
    bg = sheet(w, h)
    pw = 470
    a = phone(Image.open(dark), pw)
    b = phone(Image.open(light), pw)
    gap = 70
    x0 = (w - (a.width + b.width - 2 * round(pw * .12) + gap)) // 2
    y0 = (h - a.height) // 2
    bg.alpha_composite(a, (x0, y0))
    bg.alpha_composite(b, (x0 + a.width - 2 * round(pw * .12) + gap, y0))
    bg.convert('RGB').save(out, quality=92)


def hero(wordmark, out, *shots):
    w, h = 1800, 800
    bg = sheet(w, h)
    mark = Image.open(wordmark).convert('RGBA')
    mark = mark.crop(mark.getbbox())
    mw = 470
    mark = mark.resize((mw, round(mark.height * mw / mark.width)), Image.LANCZOS)
    bg.alpha_composite(mark, (110, 170))
    d = ImageDraw.Draw(bg)
    big = ImageFont.truetype(FONTS + 'GolosText-800.ttf', 46)
    small = ImageFont.truetype(FONTS + 'GolosText-500.ttf', 27)
    y = 170 + mark.height + 70
    for line, col in [
        ('Ваш VPN не знает,', (255, 255, 255)),
        ('что вы вышли из дома.', (255, 255, 255)),
        ('AVET знает.', (92, 146, 255)),
    ]:
        d.text((110, y), line, font=big, fill=col)
        y += 58
    y += 26
    for line in ['Свои серверы для Wi-Fi и LTE', 'и автоматическое переключение между ними']:
        d.text((110, y), line, font=small, fill=(190, 204, 232))
        y += 38
    # the phones: a fan at the right, the middle ones in front
    n = len(shots)
    pw = 236 if n <= 4 else 220
    # spread from the words' edge to the right one, as many as there are
    left, right = 820, w - pw - 70
    xs = [round(left + (right - left) * i / max(1, n - 1)) for i in range(n)]
    order = sorted(range(n), key=lambda i: -abs(i - (n - 1) / 2))
    for i in order:
        p = phone(Image.open(shots[i]), pw)
        lift = 110 if i % 2 == 0 else 50
        bg.alpha_composite(p, (xs[i] - round(pw * .12), lift - round(pw * .12)))
    bg.convert('RGB').save(out, quality=92)


def row(out, *shots):
    """Phones side by side, all the same size (the looks next to each other)."""
    w, h = 1700, 900
    bg = sheet(w, h)
    n = len(shots)
    pw = 300 if n <= 3 else 270
    pad = round(pw * .12)
    ps = [phone(Image.open(s), pw) for s in shots]
    gap = 46
    total = sum(p.width - 2 * pad for p in ps) + gap * (n - 1)
    x = (w - total) // 2 - pad
    for p in ps:
        bg.alpha_composite(p, (x, (h - p.height) // 2))
        x += p.width - 2 * pad + gap
    bg.convert('RGB').save(out, quality=92)


def gif(video, out, mp4=None):
    import cv2
    import numpy as np
    cap = cv2.VideoCapture(video, cv2.CAP_FFMPEG)
    fps = cap.get(cv2.CAP_PROP_FPS) or 30
    frames = []
    i = 0
    take = fps / 12.5
    nxt = 0.0
    while True:
        ok, f = cap.read()
        if not ok:
            break
        if i >= nxt:
            frames.append(Image.fromarray(cv2.cvtColor(f, cv2.COLOR_BGR2RGB)))
            nxt += take
        i += 1
    w, h = 460, 835
    bg = sheet(w, h)
    pw = 330
    out_frames = []
    for f in frames:
        f = f.resize((1080, round(f.height * 1080 / f.width)), Image.LANCZOS)
        p = phone(f, pw)
        c = bg.copy()
        c.alpha_composite(p, ((w - p.width) // 2, 30 - round(pw * .12)))
        out_frames.append(c.convert('RGB'))
    pal = out_frames[len(out_frames) // 2].quantize(colors=255, method=Image.Quantize.MEDIANCUT)
    q = [fr.quantize(palette=pal, dither=Image.Dither.NONE) for fr in out_frames]
    q[0].save(out, save_all=True, append_images=q[1:], duration=80, loop=0, optimize=True)
    if mp4:
        vw = cv2.VideoWriter(mp4, cv2.VideoWriter_fourcc(*'mp4v'), 12.5, (w, h))
        for fr in out_frames:
            vw.write(cv2.cvtColor(np.asarray(fr), cv2.COLOR_RGB2BGR))
        vw.release()
    print(out, len(q), 'frames')


if __name__ == '__main__':
    {'pair': pair, 'hero': hero, 'row': row, 'gif': gif}[sys.argv[1]](*sys.argv[2:])
