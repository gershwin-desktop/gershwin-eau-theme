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

The logo, wherever the toolkit or the theme shows one, is the command sign.
The theme's icon and the icon of an application that has none are Filer's icon
(`Logo.png`, the picture `Filer/Resources/Filer.png` of gershwin-filer), scaled
down. The menu picture and the frames of the spinning progress indicator are
the sign of the System folder alone (`logos` in `mkicons.py`).

## Emblems

The emblems pressed into the folders (`emblems.py`) are straight edges, true
arcs and ellipses. Each is a function of a few numbers, fitted to the
original's pixels by

    Tools/Icons/fit.py [NAME ...]

which writes the numbers and the emblem's strength back into `emblems.py`.
Run it after changing an emblem's shape; it needs numpy, scipy, Pillow and
cairosvg, none of which `mkicons.py` needs.

The emblems of Developer, Local, Network, System (`GSFolder`) and Volumes have
no original. They are the SVG files in `Emblems`, which are the sources to
edit: lines on the 48 pixel grid, all of the same stroke width, no more than
20 units tall. Their 48 pixel page is the emblem on the plain folder's
hand-drawn page. After changing one, draw it alone with

    Tools/Icons/mkicons.py common_LocalFolder
