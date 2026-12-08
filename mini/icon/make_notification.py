"""Mini's notification and tile icon: AVET's mark, made narrower, with a small dot after it.

Reads ../app's icon and writes icon/res/drawable-*/ic_notification.png.
"""
from pathlib import Path

from PIL import Image, ImageDraw

HERE = Path(__file__).resolve().parent
APP = HERE.parent.parent / 'app/android/app/src/main/res'
K = 8  # drawn this many times larger, then scaled down


def icon():
    """The icon on a 96 x 96 field, K times larger: its alpha."""
    mark = Image.open(APP / 'drawable-xxxhdpi/ic_notification.png').convert('RGBA').getchannel('A')
    mark = mark.crop(mark.getbbox())
    width = 76 * K
    height = round(width * mark.height / mark.width)
    mark = mark.resize((width, height), Image.LANCZOS)
    field = Image.new('L', (96 * K, 96 * K), 0)
    bottom = 48 * K + height // 2
    field.paste(mark, (3 * K, bottom - height))

    # a small dot after it, on the bottom line
    dot = 10 * K
    right = 94 * K
    ImageDraw.Draw(field).ellipse((right - dot, bottom - dot, right, bottom), fill=255)
    return field


def main():
    field = icon()
    for name, size in (('mdpi', 24), ('hdpi', 36), ('xhdpi', 48), ('xxhdpi', 72), ('xxxhdpi', 96)):
        out = HERE / f'res/drawable-{name}/ic_notification.png'
        out.parent.mkdir(parents=True, exist_ok=True)
        white = Image.new('RGBA', (size, size), (255, 255, 255, 0))
        white.putalpha(field.resize((size, size), Image.LANCZOS))
        white.save(out)


if __name__ == '__main__':
    main()
