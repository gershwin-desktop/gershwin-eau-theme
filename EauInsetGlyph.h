/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <AppKit/AppKit.h>

/* A dark glyph disappears on the dark gray inset Eau draws under a selected
 * segment, so glyphs there are drawn white, as text there already is. */

/* Opacity of a white glyph on a disabled inset: still white, so the segment
 * still reads as selected, but faded like the other disabled content. */
#define EAU_INSET_GLYPH_DISABLED_FRACTION 0.5

/* The image to draw on the inset: a white copy of image when image is a
 * monochrome dark glyph, image itself otherwise (a full-color icon keeps its
 * colors).  The copy has the same size, so it lands on the same pixels as
 * the original would, and is rendered at device resolution, so a vector
 * glyph stays sharp at scale 1.5.  Cached on the image. */
NSImage *EauInsetImage(NSImage *image);
