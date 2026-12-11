#!/usr/bin/env python3
# SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
"""Fits the numbers of each emblem in emblems.py to its 48 pixel original and
writes them, with the emblem's strength, back into emblems.py.

    Tools/Icons/fit.py [NAME ...]

Only needed after an emblem's shape in emblems.py changes; mkicons.py needs
none of this.  Needs numpy, scipy, Pillow and cairosvg, which renders each trial in
memory far faster than a round trip through a file would.

The original's emblem is found as how far each pixel has moved from the
plain folder towards the emblem's gray; the fit makes the drawn emblem cover
the same pixels as much, its strength scales it to the original's darkness.
"""
import io
import os
import re
import sys

import cairosvg
import numpy as np
from PIL import Image
from scipy.optimize import minimize

HERE = os.path.dirname(os.path.abspath(__file__))
# Run from the source tree; leave no bytecode cache in it.
sys.dont_write_bytecode = True
sys.path.insert(0, HERE)
import emblems  # noqa: E402
import tiffio  # noqa: E402

THEME_IMAGES = os.path.join(HERE, '..', '..', 'Resources', 'ThemeImages')
GRAY = np.array([0x5c, 0x69, 0x6e], float)
# Supersampling, so that the box filtered result is the exact coverage.
SS = 8


def small_page(name):
    w, h, rgba, _ = tiffio.read_tiff_page(os.path.join(THEME_IMAGES, name + '.tiff'), 0)
    p = np.frombuffer(rgba, np.uint8).reshape(h, w, 4).astype(float)
    a = p[..., 3:]
    return np.where(a > 0, p[..., :3] * 255 / np.maximum(a, 1), 0)


def target(name):
    base, page = small_page('common_Folder'), small_page('common_' + name)
    d = base - GRAY
    a = np.clip(((base - page) * d).sum(-1) / (d * d).sum(-1), 0, 1)
    # Only the folder's face carries the emblem.
    a[:, :5] = 0
    a[:, 44:] = 0
    a[:14] = 0
    a[40:] = 0
    full = np.percentile(a[a > 0.12], 90)
    return np.clip(a / full, 0, 1), full


def coverage(frag):
    doc = ('<svg xmlns="http://www.w3.org/2000/svg" width="%d" height="%d" '
           'viewBox="0 0 48 48"><g fill="#000" stroke="#000">%s</g></svg>'
           % (48 * SS, 48 * SS, frag))
    png = cairosvg.svg2png(bytestring=doc.encode())
    a = np.asarray(Image.open(io.BytesIO(png)).convert('RGBA'), float)[..., 3] / 255
    return a.reshape(48, SS, 48, SS).mean((1, 3))


def fit(name):
    draw = emblems.EMBLEMS[name]
    want, full = target(name)
    def loss(v):
        return float(((coverage(draw(v)) - want) ** 2).sum())
    v = np.array(emblems.PARAMS[name], float)
    best = loss(v)
    print('%s: %.2f' % (name, best), end='', flush=True)
    # Powell stops at the first flat spot; a few restarts get past them.
    for _ in range(3):
        r = minimize(loss, v, method='Powell',
                     options={'xtol': 1e-3, 'ftol': 1e-5, 'maxfev': 4000})
        if r.fun >= best - 1e-3:
            break
        v, best = r.x, r.fun
        print(' -> %.2f' % best, end='', flush=True)
    print()
    ink = want.sum() / coverage(draw(v)).sum()
    return [round(float(x), 3) for x in v], round(float(full * ink), 4)


def main():
    names = sys.argv[1:] or list(emblems.EMBLEMS)
    path = os.path.join(HERE, 'emblems.py')
    source = open(path).read()
    for name in names:
        params, strength = fit(name)
        source = re.sub(r"(\n    '%s': )\[[^\]]*\]" % name,
                        lambda m: m.group(1) + '[%s]' % ', '.join('%.3f' % x for x in params),
                        source, count=1)
        source = re.sub(r"(\n    '%s': )[0-9.]+," % name,
                        lambda m: m.group(1) + '%.4f,' % strength, source, count=1)
    open(path, 'w').write(source)


if __name__ == '__main__':
    main()
