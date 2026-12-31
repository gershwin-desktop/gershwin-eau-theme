#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
"""Builds the 128 and 256 pixel pages of the theme's folder and document
icons and writes them, after the hand-drawn 48 pixel page each file already
has, into Resources/ThemeImages.

All drawing is SVG in the 48 unit space of the 48 pixel originals, scaled up.
It uses no SVG filters, so that svgconvert (gershwin-components), which
renders none, draws exactly what a full renderer does: shadows are stacked
outlines and the smart folder's tint is computed here.

    Tools/Icons/mkicons.py [--svg DIR] [--smart-folder FILE] [NAME ...]

--svg keeps the SVG sources in DIR; --smart-folder also writes the smart
folder icon, which Workspace ships (Workspace/Resources/Icons/SmartFolder.tiff
in gershwin-workspace).
"""
import argparse
import math
import os
import re
import shutil
import subprocess
import sys
import tempfile

# Run from the source tree; leave no bytecode cache in it.
sys.dont_write_bytecode = True
sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
import emblems  # noqa: E402
import tiffio  # noqa: E402

THEME_IMAGES = os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..',
                            'Resources', 'ThemeImages')
LOGO = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'Logo.png')
SIZES = (128, 256)
DPI = {48: 72, 128: 192, 256: 384}

DEFS = '''<defs>
  <linearGradient id="tab" gradientUnits="userSpaceOnUse" x1="0" y1="7" x2="0" y2="12.6">
    <stop offset="0" stop-color="#c2d3dc"/><stop offset="0.75" stop-color="#b6ccd8"/>
    <stop offset="1" stop-color="#a5c0cf"/>
  </linearGradient>
  <linearGradient id="back" gradientUnits="userSpaceOnUse" x1="3" y1="0" x2="45" y2="0">
    <stop offset="0" stop-color="#b6cbd8"/><stop offset="1" stop-color="#78bce0"/>
  </linearGradient>
  <linearGradient id="front" gradientUnits="userSpaceOnUse" x1="0" y1="12.5" x2="0" y2="42.5">
    <stop offset="0" stop-color="#8ac1de"/><stop offset="0.05" stop-color="#8cc8e9"/>
    <stop offset="0.25" stop-color="#81c3e6"/><stop offset="0.58" stop-color="#6fbae0"/>
    <stop offset="0.85" stop-color="#61b3dd"/><stop offset="1" stop-color="#5cb2dd"/>
  </linearGradient>
  <linearGradient id="frontSide" gradientUnits="userSpaceOnUse" x1="0" y1="0" x2="48" y2="0">
    <stop offset="0" stop-color="#ffffff" stop-opacity="0.09"/>
    <stop offset="0.5" stop-color="#ffffff" stop-opacity="0"/>
    <stop offset="0.5" stop-color="#0b88cc" stop-opacity="0"/>
    <stop offset="1" stop-color="#0b88cc" stop-opacity="0.11"/>
  </linearGradient>
  <linearGradient id="frontTop" x1="0" y1="0" x2="0" y2="1">
    <stop offset="0" stop-color="#90a8b4" stop-opacity="0.35"/>
    <stop offset="1" stop-color="#90a8b4" stop-opacity="0"/>
  </linearGradient>
  <linearGradient id="page" gradientUnits="userSpaceOnUse" x1="0" y1="2.3" x2="0" y2="30">
    <stop offset="0" stop-color="#e5e5e5"/><stop offset="0.35" stop-color="#ececec"/>
    <stop offset="0.65" stop-color="#f6f6f6"/><stop offset="1" stop-color="#ffffff"/>
  </linearGradient>
  <linearGradient id="flap" gradientUnits="userSpaceOnUse" x1="31" y1="9" x2="36" y2="4">
    <stop offset="0" stop-color="#fcfcfc"/><stop offset="0.5" stop-color="#d8d7d7"/>
    <stop offset="1" stop-color="#9a9898"/>
  </linearGradient>
  <radialGradient id="flapShade" gradientUnits="userSpaceOnUse" cx="30.4" cy="2.6" r="6">
    <stop offset="0" stop-color="#000000" stop-opacity="0.45"/>
    <stop offset="1" stop-color="#000000" stop-opacity="0"/>
  </radialGradient>
  <radialGradient id="tipShade" gradientUnits="userSpaceOnUse" cx="41" cy="14.4" r="6.5">
    <stop offset="0" stop-color="#000000" stop-opacity="0.38"/>
    <stop offset="1" stop-color="#000000" stop-opacity="0"/>
  </radialGradient>
</defs>'''


def svg(body, size):
    return ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" '
            'viewBox="0 0 48 48">%s%s</svg>' % (size, size, DEFS, body))


def shadow(outline, dy, sigma, alpha):
    """A soft shadow under the shapes in outline, as a blur of sigma would
    cast it: the outline drawn a few times, each a little wider and fainter,
    so that the edge fades off like the blurred one."""
    radii = [k * sigma for k in (0.0, 0.5, 1.0, 1.6, 2.4)]
    def falloff(d):
        return 0.5 * math.erfc(d / sigma / math.sqrt(2))
    # How dark it must be inside the outline and between each two widths;
    # each band is covered by the layers at least that wide.
    want = [falloff(-0.5 * sigma)] + [falloff((radii[i - 1] + radii[i]) / 2)
                                      for i in range(1, len(radii))]
    want.append(0.0)
    layers = []
    for i, r in enumerate(radii):
        o = 1 - (1 - want[i]) / (1 - want[i + 1])
        stroke = ('stroke="#000" stroke-width="%.3f" stroke-linejoin="round"' % (2 * r)
                  if r > 0 else 'stroke="none"')
        layers.append('<g opacity="%.4f" fill="#000" %s>%s</g>' % (o, stroke, outline))
    return '<g transform="translate(0,%.3f)" opacity="%.3f">%s</g>' % (dy, alpha, ''.join(layers))


FRONT = ('M2.2 12.5 L45.8 12.5 Q47.75 12.5 47.7 14.4 L46.8 40.4 Q46.75 42.15 44.9 42.15 '
         'L3.1 42.15 Q1.25 42.15 1.2 40.4 L0.3 14.4 Q0.25 12.5 2.2 12.5 Z')
BACK = '<rect x="3" y="10.5" width="42.4" height="4.8" rx="1.4"/>'
TAB = '<path d="M6.1 9 Q6.1 7.15 8.1 7.15 L22 7.15 Q23.9 7.15 24 9 L24.1 13 L6.1 13 Z"/>'

FOLDER = (shadow(BACK + TAB + '<path d="%s"/>' % FRONT, 0.7, 0.5, 0.14) +
          '<rect x="3" y="10.5" width="42.4" height="4.8" rx="1.4" fill="url(#back)"/>' +
          TAB.replace('/>', ' fill="url(#tab)"/>') +
          '<path d="%s" fill="url(#front)"/>' % FRONT +
          '<path d="%s" fill="url(#frontSide)"/>' % FRONT +
          '<rect x="0.4" y="12.5" width="47.2" height="1.4" rx="1" fill="url(#frontTop)"/>'
          '<path d="M1.25 41.3 Q1.3 41.75 3.1 41.75 L44.9 41.75 Q46.7 41.75 46.75 41.3" '
          'fill="none" stroke="#3f7b9a" stroke-opacity="0.75" stroke-width="0.8"/>' +
          '<path d="%s" fill="none" stroke="#2d6f96" stroke-opacity="0.25" '
          'stroke-width="0.7"/>' % FRONT)


def pressed(emblem, opacity):
    """An emblem as it lies in the folder, with the light edge below it."""
    # Group opacity, so that where the emblem's parts overlap it is not darker.
    return ('<g transform="translate(0,0.6)" fill="#33464f" stroke="#33464f" '
            'opacity="0.07">%s</g>'
            '<g fill="#5c696e" stroke="#5c696e" opacity="%.3f">%s</g>'
            % (emblem, opacity, emblem))


def folder(emblem='', opacity=0.42):
    return FOLDER + pressed(emblem, opacity) if emblem else FOLDER


PAGE = 'M7.35 2.3 L29.5 2.3 L41.35 14.15 L41.35 46.7 L7.35 46.7 Z'


def page(transform=''):
    """The blank page at the place it has in the 48 pixel original."""
    return ('<g transform="%s">'
            '<path d="%s" fill="url(#page)"/>'
            '<path d="M7.85 2.8 L7.85 46.2" stroke="#b7b5b5" stroke-width="1"/>'
            '<path d="M7.35 2.8 L29.3 2.8" stroke="#aeacac" stroke-width="1"/>'
            '<path d="M40.5 14.5 L40.5 45.9" stroke="#d7d6d6" stroke-width="0.7"/>'
            '<path d="M40.95 14.1 L40.95 46.3" stroke="#858383" stroke-width="0.8"/>'
            '<path d="M7.35 46.25 L41.35 46.25" stroke="#8d8b8b" stroke-width="0.9"/>'
            '<path d="M29.5 2.3 L41.35 14.15" stroke="#8c8a8a" stroke-width="0.7"/>'
            '<path d="M24.5 2.8 L30.4 2.8 L30.4 9.5 L24.5 9.5 Z" fill="url(#flapShade)"/>'
            '<path d="M33 14.6 L41 14.6 L41 22 L33 22 Z" fill="url(#tipShade)"/>'
            '<path d="M30.45 3.2 L30.45 12.9 L40.1 12.9 Z" fill="url(#flap)"/>'
            '<path d="M30.3 3.3 L30.3 13.1 L40.1 13.1" fill="none" stroke="#c9c8c8" '
            'stroke-width="0.8"/>'
            '</g>') % (transform, PAGE)


def page_outline(transform=''):
    return '<path transform="%s" d="%s"/>' % (transform, PAGE)


# Where the three pages of the selection stack lie in its original, fitted
# once by eye and least squares against the 48 pixel page.
STACK = [
    'translate(3.887 -5.798) rotate(-9.596 24 44) translate(24 44) scale(0.8204) '
    'translate(-24 -44)',
    'translate(4.712 -6.275) rotate(-17.884 24 44) translate(24 44) scale(0.8204) '
    'translate(-24 -44)',
    'translate(3.129 -6.153) rotate(-1.484 24 44) translate(24 44) scale(0.8204) '
    'translate(-24 -44)',
]


def gear(cx=24, cy=27.2, teeth=8, r_out=8.6, r_in=6.6, hole=2.9):
    """A gear: teeth with flat tops on a ring around a round hole."""
    pts = []
    step = 2 * math.pi / teeth
    for i in range(teeth):
        a = i * step - math.pi / 2
        for da, r in ((-0.30, r_in), (-0.17, r_out), (0.17, r_out), (0.30, r_in)):
            pts.append((cx + r * math.cos(a + da * step), cy + r * math.sin(a + da * step)))
    d = 'M' + ' L'.join('%.3f %.3f' % p for p in pts) + ' Z'
    d += ' ' + emblems.ellipse(cx, cy, hole, hole)
    return '<path fill-rule="evenodd" stroke="none" d="%s"/>' % d


def lavender(document):
    """The smart folder's colours: every colour of the plain folder turned 52
    degrees round the hue circle and brought to 62 percent saturation, the
    feColorMatrix hueRotate and saturate operations, in sRGB."""
    c, s = math.cos(math.radians(52)), math.sin(math.radians(52))
    hue = [[0.213 + c * 0.787 - s * 0.213, 0.715 - c * 0.715 - s * 0.715,
            0.072 - c * 0.072 + s * 0.928],
           [0.213 - c * 0.213 + s * 0.143, 0.715 + c * 0.285 + s * 0.140,
            0.072 - c * 0.072 - s * 0.283],
           [0.213 - c * 0.213 - s * 0.787, 0.715 - c * 0.715 + s * 0.715,
            0.072 + c * 0.928 + s * 0.072]]
    k = 0.62
    sat = [[0.213 + 0.787 * k, 0.715 - 0.715 * k, 0.072 - 0.072 * k],
           [0.213 - 0.213 * k, 0.715 + 0.285 * k, 0.072 - 0.072 * k],
           [0.213 - 0.213 * k, 0.715 - 0.715 * k, 0.072 + 0.928 * k]]
    def apply(m, v):
        return [min(max(sum(m[i][j] * v[j] for j in range(3)), 0.0), 1.0) for i in range(3)]
    def turn(match):
        h = match.group(1)
        v = [int(h[i:i + 2], 16) / 255 for i in (0, 2, 4)]
        return '#%02x%02x%02x' % tuple(round(x * 255) for x in apply(sat, apply(hue, v)))
    return re.sub(r'#([0-9a-fA-F]{6})\b', turn, document)


def icons():
    """Name to SVG body of every icon whose large pages are drawn here."""
    out = {'common_Folder': folder()}
    for name, draw in emblems.EMBLEMS.items():
        out['common_' + name] = folder(draw(emblems.PARAMS[name]), emblems.OPACITY[name])
    for name, emblem in emblems.drawn().items():
        out['common_' + name] = folder(emblem, emblems.DRAWN_OPACITY)
    out['common_Unknown'] = shadow(page_outline(), 0.45, 0.45, 0.2) + page()
    out['common_MultipleSelection'] = (
        shadow(''.join(page_outline(t) for t in STACK), 0.5, 0.6, 0.45) +
        ''.join(page(t) for t in STACK))
    return out


# ------------------------------------------------------------ the logo

SPINNER_FRAMES = 8


def command(scale, colour, turn=0.0, cx=24, cy=24):
    """The command sign of the System folder around cx, cy."""
    return ('<g transform="translate(%.3f %.3f) rotate(%.3f) scale(%.3f) translate(-24 -28)" '
            'stroke="%s">%s</g>' % (cx, cy, turn, scale, colour, emblems.drawn()['GSFolder']))


def app_icon(size, dpi):
    """Filer's icon (Logo.png) at size, each pixel the mean of the area of the
    picture it covers."""
    side, height, rgba = tiffio.read_png(LOGO)
    if side != height or side < size:
        sys.exit('mkicons: %s is not a square of at least %d pixels' % (LOGO, size))
    # The part of each source row or column that falls into each target one.
    spans = []
    for i in range(size):
        lo, hi = i * side / size, (i + 1) * side / size
        spans.append([(p, min(p + 1, hi) - max(p, lo)) for p in range(int(lo), math.ceil(hi))])
    area = (side / size) ** 2
    out = bytearray()
    for rows in spans:
        for columns in spans:
            total = [0.0] * 4
            for y, high in rows:
                for x, wide in columns:
                    at = (y * side + x) * 4
                    for c in range(4):
                        total[c] += rgba[at + c] * high * wide
            out += bytes(min(255, round(t / area)) for t in total)
    return (size, size, bytes(out), dpi)


def logos():
    """The pictures in which the toolkit shows its logo, by the names it asks
    the theme for: name to (body, sizes, the first at 72 dpi)."""
    out = {
        'GNUstepMenuImage': (command(2.4, '#404040'), (14, 28)),
        'LogoGNUstep': (command(2.2, '#c8c8c8'), (128,)),
    }
    # The sign looks the same after a quarter turn, so the frames share one.
    for i in range(SPINNER_FRAMES):
        out['common_ProgressSpinning_%d' % (i + 1)] = (
            command(2.0, '#5c696e', 90.0 * i / SPINNER_FRAMES), (32, 64))
    return out


def over(top, below):
    """The page top laid over the page below, both premultiplied."""
    w, h, a, _ = top
    _, _, b, dpi = below
    out = bytearray(len(b))
    for i in range(0, len(b), 4):
        rest = 255 - a[i + 3]
        for c in range(i, i + 4):
            out[c] = min(255, a[c] + (b[c] * rest + 127) // 255)
    return (w, h, bytes(out), dpi)


def renderer():
    """svgconvert where it is installed: it is what Gershwin ships.  Without
    it, ImageMagick, but only where it hands SVG to rsvg-convert: its own
    SVG renderer draws these gradients black."""
    tool = shutil.which('svgconvert')
    if tool is None and os.access('/System/Library/Tools/svgconvert', os.X_OK):
        tool = '/System/Library/Tools/svgconvert'
    if tool is not None:
        return lambda src, dst: subprocess.run([tool, src, '-background', 'none', dst],
                                               check=True)
    convert = shutil.which('magick') or shutil.which('convert')
    if convert is not None and shutil.which('rsvg-convert') is not None:
        return lambda src, dst: subprocess.run([convert, '-background', 'none', src, dst],
                                               check=True)
    sys.exit('mkicons: needs svgconvert (gershwin-components), or ImageMagick with '
             'rsvg-convert')


def main():
    ap = argparse.ArgumentParser(description=__doc__.split('\n\n')[0])
    ap.add_argument('names', nargs='*', metavar='NAME',
                    help='draw only these, such as common_LocalFolder')
    ap.add_argument('--svg', help='also keep the SVG sources in this directory')
    ap.add_argument('--smart-folder', help='also write the smart folder icon to this file')
    args = ap.parse_args()
    render = renderer()
    work = tempfile.mkdtemp(prefix='mkicons.')
    try:
        def draw(name, document, size, dpi=None):
            src = os.path.join(args.svg or work, '%s_%d.svg' % (name, size))
            dst = os.path.join(work, '%s_%d.png' % (name, size))
            with open(src, 'w') as f:
                f.write(document)
            render(src, dst)
            w, h, rgba = tiffio.read_png(dst)
            if (w, h) != (size, size):
                sys.exit('mkicons: %s came out %dx%d' % (dst, w, h))
            return (w, h, rgba, dpi or DPI[size])

        if args.svg:
            os.makedirs(args.svg, exist_ok=True)
        plain = tiffio.read_tiff_page(os.path.join(THEME_IMAGES, 'common_Folder.tiff'), 0)
        drawn = {'common_' + name: emblem for name, emblem in emblems.drawn().items()}
        for name, body in sorted(icons().items()):
            if args.names and name not in args.names:
                continue
            path = os.path.join(THEME_IMAGES, name + '.tiff')
            if name in drawn:
                # The hand-drawn plain folder with the emblem on it.
                emblem = pressed(drawn[name], emblems.DRAWN_OPACITY)
                small = over(draw(name, svg(emblem, 48), 48), plain)
            else:
                # The 48 pixel page is the hand-drawn original and stays as it is.
                small = tiffio.read_tiff_page(path, 0)
            if small[:2] != (48, 48):
                sys.exit('mkicons: the first page of %s is not 48 pixels' % path)
            tiffio.write_tiff(path, [small] + [draw(name, svg(body, s), s) for s in SIZES])
            print(path)
        for name, (body, sizes) in sorted(logos().items()):
            if args.names and name not in args.names:
                continue
            path = os.path.join(THEME_IMAGES, name + '.tiff')
            tiffio.write_tiff(path, [draw(name, svg(body, s), s, 72 * s // sizes[0])
                                     for s in sizes])
            print(path)
        if not args.names or 'ThemeIcon' in args.names:
            path = os.path.join(THEME_IMAGES, '..', 'ThemeIcon.png')
            tiffio.write_png(path, app_icon(48, DPI[48]))
            print(path)
        # What an application without an icon of its own gets.
        if not args.names or 'GNUstep' in args.names:
            path = os.path.join(THEME_IMAGES, 'GNUstep.tiff')
            tiffio.write_tiff(path, [app_icon(s, DPI[s]) for s in (48,) + SIZES])
            print(path)
        if args.smart_folder:
            # A new icon: no original to keep, so all three pages are drawn.
            body = folder(gear(), 0.40)
            tiffio.write_tiff(args.smart_folder, [draw('SmartFolder', lavender(svg(body, s)), s)
                                                  for s in (48,) + SIZES])
            print(args.smart_folder)
    finally:
        shutil.rmtree(work)


if __name__ == '__main__':
    main()
