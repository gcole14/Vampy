"""Builds vampy/assets/vampy.ico from vampy/assets/vampy.png.

Only needed when the artwork changes. Requires Pillow: python tools/icon.py [new-artwork.png]
"""
import io
import pathlib
import struct
import sys
from PIL import Image, ImageDraw, ImageFilter, ImageOps

ASSETS = pathlib.Path(__file__).parent.parent / "vampy" / "assets"
SIZES = (16, 20, 24, 32, 40, 48, 64, 96, 128, 256)
# Up to this size the face would be a smudge, so it is drawn larger.
SMALL = 32


def clean(art: Image.Image) -> Image.Image:
    """Drops stray specks, makes solid areas fully opaque, and crops to a square around the frame."""
    art = art.convert("RGBA")
    art.putalpha(art.getchannel("A").point(lambda a: 0 if a < 40 else min(255, round((a - 40) * 255 / 208))))
    left, top, right, bottom = art.getchannel("A").point(lambda a: 255 * (a > 200)).getbbox()
    side = max(right - left, bottom - top) + 8
    x, y = (left + right - side) // 2, (top + bottom - side) // 2
    return art.crop((x, y, x + side, y + side))


def big_face(art: Image.Image) -> Image.Image:
    """The same artwork with the face enlarged and centred on the screen."""
    w, h = art.size
    # The face is everything the bright parts enclose, searched for in the screen's top left. The
    # wide filter closes the gaps between the hair line and the ears.
    box = (int(w * 0.12), int(h * 0.13), int(w * 0.53), int(h * 0.51))
    part = art.crop(box).convert("RGB")
    mask = part.convert("L").point(lambda v: 255 * (v > 120)).filter(ImageFilter.MaxFilter(31))
    mask = ImageOps.expand(mask, 1, 0)
    ImageDraw.floodfill(mask, (0, 0), 128)
    mask = ImageOps.crop(mask.point(lambda v: 255 * (v != 128)), 1).filter(ImageFilter.MinFilter(31))
    edge = mask.getbbox()
    face, mask = part.crop(edge), mask.crop(edge)
    # Cover the original with the empty right side of the screen, mirrored.
    out = art.copy()
    half = art.crop((w // 2, int(h * 0.12), int(w * 0.88), int(h * 0.55)))
    out.paste(ImageOps.mirror(half), (w - int(w * 0.88), int(h * 0.12)))
    size = (int(w * 0.70), int(w * 0.70 * face.height / face.width))
    out.paste(face.resize(size, Image.LANCZOS), ((w - size[0]) // 2, (h - size[1]) // 2), mask.resize(size, Image.LANCZOS))
    return out


def resized(art: Image.Image, size: int) -> Image.Image:
    # Premultiplied, so that transparent pixels do not darken the edge.
    return art.convert("RGBa").resize((size, size), Image.LANCZOS, reducing_gap=3.0).convert("RGBA")


def write_ico(images: list[Image.Image], path: pathlib.Path) -> None:
    head, body, at = struct.pack("<HHH", 0, 1, len(images)), b"", 6 + 16 * len(images)
    for im in images:
        png = io.BytesIO()
        im.save(png, "PNG", optimize=True)
        head += struct.pack("<BBBBHHII", im.width % 256, im.height % 256, 0, 0, 1, 32, len(png.getvalue()), at + len(body))
        body += png.getvalue()
    path.write_bytes(head + body)


if __name__ == "__main__":
    if len(sys.argv) > 1:
        clean(Image.open(sys.argv[1])).save(ASSETS / "vampy.png", optimize=True)
    art = Image.open(ASSETS / "vampy.png")
    small = big_face(art)
    write_ico([resized(small if n <= SMALL else art, n) for n in SIZES], ASSETS / "vampy.ico")
    print("wrote", ASSETS / "vampy.ico")
