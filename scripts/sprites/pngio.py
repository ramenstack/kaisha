"""Minimal, dependency-free PNG reading and writing for Kaisha's sprite tools.

Writes 8-bit RGBA PNGs (sRGB, deterministic bytes). Reads any PNG's header, and decodes the pixels
of non-interlaced 8-bit RGBA ones, which is the only format the art spec allows (PNG-32).
"""

import struct
import zlib

SIGNATURE = b"\x89PNG\r\n\x1a\n"
PLACEHOLDER_MARK = b"kaisha-placeholder-generator"
COLOR_TYPES = {0: "grayscale", 2: "RGB", 3: "indexed", 4: "grayscale+alpha", 6: "RGBA"}


class PNGError(ValueError):
    pass


class Image:
    """`pixels[y][x]` is an (r, g, b, a) tuple, y = 0 at the top. None when not decodable."""

    def __init__(self, width, height, bit_depth, color_type, interlaced, pixels, placeholder):
        self.width = width
        self.height = height
        self.bit_depth = bit_depth
        self.color_type = color_type
        self.interlaced = interlaced
        self.pixels = pixels
        self.placeholder = placeholder

    @property
    def is_rgba8(self):
        return self.color_type == 6 and self.bit_depth == 8 and not self.interlaced

    def describe(self):
        kind = COLOR_TYPES.get(self.color_type, f"color type {self.color_type}")
        return f"{self.bit_depth}-bit {kind}{', interlaced' if self.interlaced else ''}"


def _chunk(kind, data):
    return struct.pack(">I", len(data)) + kind + data + struct.pack(">I", zlib.crc32(kind + data) & 0xFFFFFFFF)


def encode(pixels, placeholder=False):
    """PNG bytes for `pixels[y][x]` = (r, g, b, a) or None (transparent)."""
    height = len(pixels)
    width = len(pixels[0]) if height else 0
    raw = bytearray()
    for row in pixels:
        raw.append(0)  # filter: none
        for pixel in row:
            raw.extend(pixel if pixel is not None else (0, 0, 0, 0))
    out = SIGNATURE + _chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 6, 0, 0, 0))
    out += _chunk(b"sRGB", b"\x00")
    if placeholder:
        out += _chunk(b"tEXt", b"Software\x00" + PLACEHOLDER_MARK)
    out += _chunk(b"IDAT", zlib.compress(bytes(raw), 9))
    return out + _chunk(b"IEND", b"")


def write(path, pixels, placeholder=False):
    with open(path, "wb") as handle:
        handle.write(encode(pixels, placeholder))


def read(path):
    with open(path, "rb") as handle:
        return decode(handle.read())


def decode(data):
    if not data.startswith(SIGNATURE):
        raise PNGError("not a PNG file")
    offset = len(SIGNATURE)
    header = None
    idat = bytearray()
    placeholder = False
    while offset + 8 <= len(data):
        length, kind = struct.unpack(">I4s", data[offset:offset + 8])
        body = data[offset + 8:offset + 8 + length]
        if len(body) != length:
            raise PNGError("truncated chunk")
        offset += 12 + length
        if kind == b"IHDR":
            header = struct.unpack(">IIBBBBB", body)
        elif kind == b"IDAT":
            idat.extend(body)
        elif kind == b"tEXt" and body.split(b"\x00", 1)[-1] == PLACEHOLDER_MARK:
            placeholder = True
        elif kind == b"IEND":
            break
    if header is None:
        raise PNGError("missing IHDR")
    width, height, bit_depth, color_type, _compression, _filter, interlace = header
    image = Image(width, height, bit_depth, color_type, interlace == 1, None, placeholder)
    if image.is_rgba8:
        image.pixels = _unfilter(zlib.decompress(bytes(idat)), width, height)
    return image


def _unfilter(raw, width, height):
    stride = width * 4
    if len(raw) < height * (stride + 1):
        raise PNGError("image data too short")
    rows = []
    previous = bytearray(stride)
    for y in range(height):
        start = y * (stride + 1)
        kind = raw[start]
        line = bytearray(raw[start + 1:start + 1 + stride])
        for i in range(stride):
            left = line[i - 4] if i >= 4 else 0
            up = previous[i]
            corner = previous[i - 4] if i >= 4 else 0
            if kind == 1:
                line[i] = (line[i] + left) & 0xFF
            elif kind == 2:
                line[i] = (line[i] + up) & 0xFF
            elif kind == 3:
                line[i] = (line[i] + (left + up) // 2) & 0xFF
            elif kind == 4:
                line[i] = (line[i] + _paeth(left, up, corner)) & 0xFF
            elif kind != 0:
                raise PNGError(f"unknown filter type {kind}")
        rows.append([tuple(line[x * 4:x * 4 + 4]) for x in range(width)])
        previous = line
    return rows


def _paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    return b if pb <= pc else c
