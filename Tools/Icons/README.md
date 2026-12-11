# Large folder and document icons

The theme's folder and document icons (`Resources/ThemeImages/common_*.tiff`)
each hold three pages: the hand-drawn 48 pixel original, then 128 and 256
pixel pages drawn here as SVG in the original's 48 unit space and scaled up,
so that large icon views get sharp pictures instead of a blown-up 48 pixel
one.

    Tools/Icons/mkicons.py

rewrites the 128 and 256 pixel pages of every icon it draws and keeps each
file's 48 pixel page as it is. It needs Python 3 and an SVG renderer, nothing
else: `svgconvert` from gershwin-components, or, without it, ImageMagick with
`rsvg-convert`. ImageMagick's own SVG renderer is not used, as it draws these
gradients black. The TIFFs are written by `tiffio.py`, in the format the
theme ships: premultiplied RGBA, Deflate with the horizontal predictor, the
pages at 72, 192 and 384 dpi so that each is 48 points wide.

`--svg DIR` keeps the SVG sources; `--smart-folder FILE` also writes the
smart folder icon Workspace ships (`Workspace/Resources/Icons/SmartFolder.tiff`
in gershwin-workspace).

The drawings use no SVG filters, since `svgconvert` renders none: shadows are
outlines stacked a little wider and fainter each time, and the smart folder's
lavender is computed from the plain folder's colours.

## Emblems

The emblems pressed into the folders (`emblems.py`) are straight edges, true
arcs and ellipses. Each is a function of a few numbers, fitted to the
original's pixels by

    Tools/Icons/fit.py [NAME ...]

which writes the numbers and the emblem's strength back into `emblems.py`.
Run it after changing an emblem's shape; it needs numpy, scipy, Pillow and
cairosvg, none of which `mkicons.py` needs.
