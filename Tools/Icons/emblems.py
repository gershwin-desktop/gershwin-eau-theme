# SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
"""The emblems pressed into the large folder icons, as clean geometry:
straight edges, true arcs and ellipses in the 48 unit space of the 48 pixel
originals.  Each emblem is a function of a few numbers; fit.py fits them to
the original's pixels, and PARAMS holds the result.  An emblem drawn this way
stays sharp at any size, where one traced from the pixels keeps their steps.
"""
import glob
import math
import os
import re


def poly(*pts):
    return 'M' + ' L'.join('%.3f %.3f' % p for p in pts) + ' Z'


def rect(x0, y0, x1, y1):
    return poly((x0, y0), (x1, y0), (x1, y1), (x0, y1))


def fill(d, evenodd=False):
    return '<path stroke="none"%s d="%s"/>' % (' fill-rule="evenodd"' if evenodd else '', d)


def ellipse(cx, cy, rx, ry, rot=0.0, sweep=1):
    """A closed ellipse path; sweep 0 runs the other way round for holes."""
    c, s = math.cos(math.radians(rot)), math.sin(math.radians(rot))
    x0, y0 = cx + rx * c, cy + rx * s
    x1, y1 = cx - rx * c, cy - rx * s
    return ('M%.3f %.3f A%.3f %.3f %.2f 1 %d %.3f %.3f A%.3f %.3f %.2f 1 %d %.3f %.3f Z'
            % (x0, y0, rx, ry, rot, sweep, x1, y1, rx, ry, rot, sweep, x0, y0))


def band(p, q, w):
    """A straight bar of width w along p..q with square ends."""
    dx, dy = q[0] - p[0], q[1] - p[1]
    l = math.hypot(dx, dy)
    nx, ny = -dy / l * w / 2, dx / l * w / 2
    return poly((p[0] + nx, p[1] + ny), (q[0] + nx, q[1] + ny),
                (q[0] - nx, q[1] - ny), (p[0] - nx, p[1] - ny))


def lerp(p, q, t):
    return (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t)


def x_at(p, q, y):
    return p[0] + (q[0] - p[0]) * (y - p[1]) / (q[1] - p[1])


# ---------------------------------------------------------------- emblems

def docs(v):
    L, T, R, B, F, w = v
    d = 'M%.3f %.3f L%.3f %.3f L%.3f %.3f L%.3f %.3f L%.3f %.3f Z' % (
        L, T, F, T, R, T + (R - F), R, B, L, B)
    return ('<path fill="none" stroke-width="%.3f" stroke-linejoin="miter" d="%s"/>' % (w, d))


def application(v):
    lax, lay, lfx, lfy, rax, ray, rfx, rfy, w, bx0, bx1, by0, by1, g, ty, tg = v
    la, lf, ra, rf = (lax, lay), (lfx, lfy), (rax, ray), (rfx, rfy)
    out = []
    # Each leg breaks a little above its foot: the tip of the pencil and the
    # end of the ruler.
    for a, f in ((la, lf), (ra, rf)):
        t0 = (ty - a[1]) / (f[1] - a[1])
        t1 = (ty + tg - a[1]) / (f[1] - a[1])
        out.append(fill(band(a, lerp(a, f, t0), w)))
        out.append(fill(band(lerp(a, f, t1), f, w)))
    # The cross bar stops short of each leg, with slanted ends along it.
    hw = w / 2
    def cut(p, q, y, side):
        cosang = abs(q[1] - p[1]) / math.hypot(q[0] - p[0], q[1] - p[1])
        return x_at(p, q, y) + side * (hw + g) / cosang
    xs = [(bx0, bx0), (cut(la, lf, by0, -1), cut(la, lf, by1, -1)),
          (cut(la, lf, by0, 1), cut(la, lf, by1, 1)),
          (cut(ra, rf, by0, -1), cut(ra, rf, by1, -1)),
          (cut(ra, rf, by0, 1), cut(ra, rf, by1, 1)), (bx1, bx1)]
    for i in range(0, 6, 2):
        (a0, a1), (b0, b1) = xs[i], xs[i + 1]
        out.append(fill(poly((a0, by0), (b0, by0), (b1, by1), (a1, by1))))
    return ''.join(out)


def download(v):
    sx0, sx1, sy0, hy, hx0, hx1, tx, ty = v
    return fill(poly((sx0, sy0), (sx1, sy0), (sx1, hy), (hx1, hy), (tx, ty),
                     (hx0, hy), (sx0, hy)))


def image(v):
    (x0, y0, x1, y1, ix0, iy0, ix1, iy1, vx0, vy0, vx1, fx0, fy0, fx1, fy1,
     cx, cy, ro, ri, rd) = v
    body = rect(x0, y0, x1, y1) + ' ' + rect(ix0, iy0, ix1, iy1)
    return (fill(body, True) +
            fill(poly((vx0, vy0), (vx1, vy0), (vx1 + 0.4, y0 + 0.1), (vx0 - 0.4, y0 + 0.1))) +
            fill(rect(fx0, fy0, fx1, fy1)) +
            fill(ellipse(cx, cy, ro, ro) + ' ' + ellipse(cx, cy, ri, ri, 0, 0)) +
            fill(ellipse(cx, cy, rd, rd)))


def music(v):
    (lx, ly0, rx, ry0, sw, bt, hlx, hly, hrx, hry, hrx_, hry_, rot, sy1l, sy1r) = v
    out = []
    # Two stems joined by a slanting beam of thickness bt.
    out.append(fill(rect(lx, ly0, lx + sw, sy1l)))
    out.append(fill(rect(rx, ry0, rx + sw, sy1r)))
    out.append(fill(poly((lx, ly0), (rx + sw, ry0), (rx + sw, ry0 + bt), (lx, ly0 + bt))))
    out.append(fill(ellipse(hlx, hly, hrx_, hry_, rot)))
    out.append(fill(ellipse(hrx, hry, hrx_, hry_, rot)))
    return ''.join(out)


def video(v):
    x0, y0, x1, y1, t, wx0, wx1, bw, hy0, hp, hh = v
    # The holes run from the frame to the inner bar.
    d = [rect(x0, y0, x1, y1), rect(wx0, y0 + t, wx1, y1 - t)]
    for i in range(4):
        y = hy0 + i * hp
        d.append(rect(x0 + t, y, wx0 - bw, y + hh))
        d.append(rect(wx1 + bw, y, x1 - t, y + hh))
    return fill(' '.join(d), True)


def desktop(v):
    x0, y0, x1, y1, ix0, iy0, ix1, iy1, dx1, dy0, sx0, sy0, sy1 = v
    return (fill(rect(x0, y0, x1, y1) + ' ' + rect(ix0, iy0, ix1, iy1), True) +
            fill(rect(ix0 - 0.01, dy0, dx1, iy1 + 0.01)) +
            fill(rect(sx0, sy0, ix1 + 0.01, sy1)))


def home(v):
    ax, ay, ex0, ex1, ey, eb, cx0, cx1, cy0, wx0, wx1, wt, fy0, y1 = v
    return (fill(poly((ax, ay), (ex1, ey), (ex1, eb), (ex0, eb), (ex0, ey))) +
            fill(rect(cx0, cy0, cx1, ey)) +
            fill(rect(wx0, eb - 0.01, wx0 + wt, y1) + ' ' + rect(wx1 - wt, eb - 0.01, wx1, y1)) +
            fill(rect(wx0, fy0, wx1, y1)))


def library(v):
    ax, ay, x0, x1, py, by1, c0, cw, cp, ty0, y1 = v
    out = [fill(poly((ax, ay), (x1, py), (x0, py))), fill(rect(x0, py + 0.6, x1, by1)),
           fill(rect(x0, ty0, x1, y1))]
    for i in range(4):
        out.append(fill(rect(c0 + i * cp, by1 - 0.01, c0 + i * cp + cw, ty0 + 0.01)))
    return ''.join(out)


EMBLEMS = {'DocsFolder': docs, 'ApplicationFolder': application, 'DownloadFolder': download,
           'ImageFolder': image, 'MusicFolder': music, 'VideoFolder': video,
           'Desktop': desktop, 'HomeDirectory': home, 'LibraryFolder': library}

# Fitted by fit.py to the 48 pixel originals.
PARAMS = {
    'DocsFolder': [17.220, 18.589, 30.782, 36.358, 26.454, 1.710],
    'ApplicationFolder': [24.730, 16.939, 12.335, 37.696, 25.623, 19.800, 34.623, 37.719, 2.588, 11.255, 36.799, 27.798, 31.850, 1.054, 35.331, 0.921],
    'DownloadFolder': [27.485, 34.506, 17.280, 30.717, 22.791, 39.118, 30.969, 37.629],
    'ImageFolder': [9.078, 18.558, 38.943, 37.119, 12.325, 21.448, 35.246, 34.292, 13.063, 16.646, 16.589, 14.140, 22.812, 17.091, 24.570, 24.021, 27.827, 6.066, 3.658, 2.264],
    'MusicFolder': [19.204, 19.885, 30.317, 17.148, 1.834, 4.090, 16.962, 34.058, 28.450, 31.204, 3.692, 3.117, 2.695, 35.314, 32.250],
    'VideoFolder': [9.809, 17.889, 38.142, 36.868, 1.389, 16.641, 31.252, 1.374, 19.406, 4.417, 2.507],
    'Desktop': [9.872, 17.723, 38.270, 37.372, 11.729, 19.628, 36.344, 35.469, 21.590, 32.573, 33.463, 22.550, 33.281],
    'HomeDirectory': [24.073, 15.976, 10.331, 37.834, 23.914, 24.743, 30.117, 33.929, 16.372, 14.149, 33.907, 3.880, 33.719, 37.280],
    'LibraryFolder': [23.627, 17.648, 9.774, 37.879, 21.920, 25.543, 12.988, 3.399, 6.140, 34.354, 37.269],
}

# How strongly each emblem darkens its folder in the original.
OPACITY = {
    'DocsFolder': 0.3582,
    'ApplicationFolder': 0.3848,
    'DownloadFolder': 0.4115,
    'ImageFolder': 0.3400,
    'MusicFolder': 0.4898,
    'VideoFolder': 0.6326,
    'Desktop': 0.4229,
    'HomeDirectory': 0.4053,
    'LibraryFolder': 0.4332,
}


# ----------------------------------------------------------- drawn emblems

# Emblems with no original to fit are SVG files, drawn on the 48 pixel grid
# with one stroke width, so that they are sharp at every size.
DRAWN_DIR = os.path.join(os.path.dirname(os.path.abspath(__file__)), 'Emblems')
DRAWN_OPACITY = 0.43


def drawn():
    """Name to emblem of every file in Emblems."""
    out = {}
    for path in glob.glob(os.path.join(DRAWN_DIR, '*.svg')):
        with open(path) as f:
            attributes, body = re.search(r'<svg([^>]*)>(.*)</svg>', f.read(), re.S).groups()
        # The folder gives the colour; the rest of the line's look is the file's.
        look = ' '.join(re.findall(r'(?:fill|stroke-[a-z]+)="[^"]*"', attributes))
        name = os.path.splitext(os.path.basename(path))[0]
        out[name] = '<g %s>%s</g>' % (look, body)
    return out
