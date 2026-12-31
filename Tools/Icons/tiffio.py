# SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
"""Just enough PNG and TIFF for the icon pages, with nothing beyond the
Python standard library, so that building the icons needs no ImageMagick.

Pixels travel as (width, height, rgba) with rgba a bytes object of 8 bit
samples, the colour premultiplied by alpha ("associated" in TIFF terms),
which is how the theme's TIFFs store them.
"""
import struct
import zlib

# ------------------------------------------------------------------- PNG

def _paeth(a, b, c):
    p = a + b - c
    pa, pb, pc = abs(p - a), abs(p - b), abs(p - c)
    if pa <= pb and pa <= pc:
        return a
    return b if pb <= pc else c


def read_png(path):
    """An 8 bit RGB or RGBA PNG, as premultiplied RGBA."""
    data = open(path, 'rb').read()
    if data[:8] != b'\x89PNG\r\n\x1a\n':
        raise ValueError('%s: not a PNG' % path)
    pos, idat, ihdr = 8, [], None
    while pos < len(data):
        length, kind = struct.unpack('>I4s', data[pos:pos + 8])
        body = data[pos + 8:pos + 8 + length]
        pos += 12 + length
        if kind == b'IHDR':
            ihdr = struct.unpack('>IIBBBBB', body)
        elif kind == b'IDAT':
            idat.append(body)
        elif kind == b'IEND':
            break
    width, height, depth, ctype, _, _, interlace = ihdr
    if depth != 8 or ctype not in (2, 6) or interlace:
        raise ValueError('%s: only 8 bit, non-interlaced RGB(A) PNGs are read' % path)
    bpp = 4 if ctype == 6 else 3
    raw = zlib.decompress(b''.join(idat))
    stride = width * bpp
    out = bytearray(height * width * 4)
    prev = bytearray(stride)
    for y in range(height):
        f = raw[y * (stride + 1)]
        line = bytearray(raw[y * (stride + 1) + 1:(y + 1) * (stride + 1)])
        for i in range(stride):
            a = line[i - bpp] if i >= bpp else 0
            b = prev[i]
            c = prev[i - bpp] if i >= bpp else 0
            if f == 1:
                line[i] = (line[i] + a) & 255
            elif f == 2:
                line[i] = (line[i] + b) & 255
            elif f == 3:
                line[i] = (line[i] + ((a + b) >> 1)) & 255
            elif f == 4:
                line[i] = (line[i] + _paeth(a, b, c)) & 255
        prev = line
        for x in range(width):
            r, g, bl = line[x * bpp:x * bpp + 3]
            al = line[x * bpp + 3] if bpp == 4 else 255
            o = (y * width + x) * 4
            out[o:o + 4] = bytes(((r * al + 127) // 255, (g * al + 127) // 255,
                                  (bl * al + 127) // 255, al))
    return width, height, bytes(out)


def write_png(path, page):
    """A page of (width, height, premultiplied rgba, dpi) as an RGBA PNG, whose
    colour is not premultiplied."""
    width, height, rgba, dpi = page
    lines = bytearray()
    for y in range(height):
        lines.append(0)
        for i in range(y * width * 4, (y + 1) * width * 4, 4):
            al = rgba[i + 3]
            for c in rgba[i:i + 3]:
                lines.append(min(255, (c * 255 + al // 2) // al) if al else 0)
            lines.append(al)
    metre = round(dpi / 0.0254)
    with open(path, 'wb') as f:
        f.write(b'\x89PNG\r\n\x1a\n')
        for kind, body in ((b'IHDR', struct.pack('>IIBBBBB', width, height, 8, 6, 0, 0, 0)),
                           (b'pHYs', struct.pack('>IIB', metre, metre, 1)),
                           (b'IDAT', zlib.compress(bytes(lines), 9)), (b'IEND', b'')):
            f.write(struct.pack('>I', len(body)) + kind + body +
                    struct.pack('>I', zlib.crc32(kind + body)))

# ------------------------------------------------------------------ TIFF

_TYPES = {1: 'B', 2: 's', 3: 'H', 4: 'I', 5: 'II'}
_SIZES = {1: 1, 2: 1, 3: 2, 4: 4, 5: 8}


def read_tiff_page(path, index):
    """One page of a TIFF the theme ships: 8 bit RGB(A), contiguous samples,
    uncompressed or Deflate, with or without the horizontal predictor.
    Returns (width, height, premultiplied rgba, dpi)."""
    data = open(path, 'rb').read()
    e = {b'II': '<', b'MM': '>'}[data[:2]]
    (ifd,) = struct.unpack(e + 'I', data[4:8])
    for _ in range(index):
        (n,) = struct.unpack(e + 'H', data[ifd:ifd + 2])
        (ifd,) = struct.unpack(e + 'I', data[ifd + 2 + n * 12:ifd + 6 + n * 12])
        if ifd == 0:
            raise IndexError('%s has no page %d' % (path, index))
    (n,) = struct.unpack(e + 'H', data[ifd:ifd + 2])
    tags = {}
    for i in range(n):
        tag, typ, count = struct.unpack(e + 'HHI', data[ifd + 2 + i * 12:ifd + 10 + i * 12])
        size = _SIZES[typ] * count
        at = ifd + 10 + i * 12
        if size > 4:
            (at,) = struct.unpack(e + 'I', data[at:at + 4])
        if typ == 2:
            continue
        fmt = e + _TYPES[typ] * count
        tags[tag] = struct.unpack(fmt, data[at:at + struct.calcsize(fmt)])
    width, height = tags[256][0], tags[257][0]
    spp = tags.get(277, (1,))[0]
    if spp not in (3, 4) or set(tags.get(258, (8,))) != {8} or tags.get(284, (1,))[0] != 1:
        raise ValueError('%s: only 8 bit contiguous RGB(A) pages are read' % path)
    compression = tags.get(259, (1,))[0]
    raw = bytearray()
    for off, cnt in zip(tags[273], tags[279]):
        strip = data[off:off + cnt]
        if compression == 1:
            raw += strip
        elif compression in (8, 32946):
            raw += zlib.decompress(strip)
        else:
            raise ValueError('%s: compression %d is not read' % (path, compression))
    if tags.get(317, (1,))[0] == 2:
        stride = width * spp
        for y in range(height):
            for i in range(y * stride + spp, (y + 1) * stride):
                raw[i] = (raw[i] + raw[i - spp]) & 255
    associated = tags.get(338, (0,))[0] == 1
    out = bytearray(width * height * 4)
    for p in range(width * height):
        px = raw[p * spp:(p + 1) * spp]
        a = px[3] if spp == 4 else 255
        if spp == 4 and not associated:
            px = bytes((c * a + 127) // 255 for c in px[:3]) + bytes((a,))
        out[p * 4:p * 4 + 4] = bytes(px[:3]) + bytes((a,))
    dpi = 72
    if 282 in tags:
        num, den = tags[282]
        dpi = round(num / den * (2.54 if tags.get(296, (2,))[0] == 3 else 1))
    return width, height, bytes(out), dpi


def write_tiff(path, pages):
    """Pages of (width, height, premultiplied rgba, dpi), each Deflate
    compressed with the horizontal predictor, which packs these smooth
    gradients about a third smaller than LZW."""
    e = '<'
    out = bytearray(b'II*\x00\x00\x00\x00\x00')
    first_link = 4
    for width, height, rgba, dpi in pages:
        stride = width * 4
        pred = bytearray(rgba)
        for y in range(height):
            for i in range((y + 1) * stride - 1, y * stride + 3, -1):
                pred[i] = (rgba[i] - rgba[i - 4]) & 255
        strip = zlib.compress(bytes(pred), 9)
        strip_at = len(out)
        out += strip
        if len(out) % 2:
            out += b'\x00'
        extra_at = len(out)
        out += struct.pack(e + 'HHHH', 8, 8, 8, 8)
        res_at = len(out)
        out += struct.pack(e + 'II', dpi, 1)
        entries = [
            (256, 4, 1, width), (257, 4, 1, height), (258, 3, 4, extra_at),
            (259, 3, 1, 8), (262, 3, 1, 2), (273, 4, 1, strip_at), (277, 3, 1, 4),
            (278, 4, 1, height), (279, 4, 1, len(strip)), (282, 5, 1, res_at),
            (283, 5, 1, res_at), (284, 3, 1, 1), (296, 3, 1, 2), (317, 3, 1, 2),
            (338, 3, 1, 1)]
        ifd_at = len(out)
        struct.pack_into(e + 'I', out, first_link, ifd_at)
        out += struct.pack(e + 'H', len(entries))
        for tag, typ, count, value in entries:
            if typ == 3 and count == 1:
                out += struct.pack(e + 'HHIHH', tag, typ, count, value, 0)
            else:
                out += struct.pack(e + 'HHII', tag, typ, count, value)
        first_link = len(out)
        out += b'\x00\x00\x00\x00'
    open(path, 'wb').write(out)
