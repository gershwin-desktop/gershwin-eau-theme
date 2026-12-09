/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "EauInsetGlyph.h"
#import "AppearanceMetrics.h"
#import <objc/runtime.h>

/* GNUstep's NSImage has no template flag, so whether an image is a glyph
 * is read from its pixels.  A glyph is drawn in one dark gray or black:
 * every visible pixel is nearly colorless and no brighter than mid gray.
 * Anything colored (an app icon, a color swatch) or light (a photo, a
 * bright symbol meant for dark backgrounds) is left as it is. */
static const CGFloat kVisibleAlpha = 0.1;
static const CGFloat kMaxGlyphChroma = 0.12;
static const CGFloat kMaxGlyphBrightness = 0.6;

static BOOL EauPixelsAreDarkGlyph(NSBitmapImageRep *pixels)
{
  NSInteger w = [pixels pixelsWide];
  NSInteger h = [pixels pixelsHigh];
  BOOL inked = NO;
  NSInteger x, y;

  for (y = 0; y < h; y++)
    {
      for (x = 0; x < w; x++)
        {
          NSColor *c = [[pixels colorAtX: x y: y]
                         colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
          CGFloat r, g, b, a, hi, lo;

          [c getRed: &r green: &g blue: &b alpha: &a];
          if (a < kVisibleAlpha)
            {
              continue;
            }
          hi = MAX(r, MAX(g, b));
          lo = MIN(r, MIN(g, b));
          if (hi - lo > kMaxGlyphChroma || hi > kMaxGlyphBrightness)
            {
              return NO;
            }
          inked = YES;
        }
    }
  return inked;
}

static char kInsetImagesKey;

NSImage *EauInsetImage(NSImage *image)
{
  NSMutableDictionary *cache;
  NSNumber *key;
  id cached;
  NSSize size;
  NSRect rect;
  NSImage *white;
  NSBitmapImageRep *pixels;
  BOOL glyph;

  if (image == nil)
    {
      return nil;
    }

  /* The copy is rendered at the device resolution in effect, so a scale
     change needs a new one. */
  key = [NSNumber numberWithDouble: GSWScaleFactor()];
  cache = objc_getAssociatedObject(image, &kInsetImagesKey);
  cached = [cache objectForKey: key];
  if (cached != nil)
    {
      return (cached == [NSNull null]) ? image : cached;
    }

  size = [image size];
  if (size.width <= 0 || size.height <= 0)
    {
      return image;
    }
  rect = NSMakeRect(0, 0, size.width, size.height);

  /* Drawing the original into an image of its own size and painting white
     through its alpha works for every kind of rep, bitmap or drawn on
     demand, and the cache rep of the new image is backed at device
     resolution. */
  white = [[NSImage alloc] initWithSize: size];
  [white lockFocus];
  [image drawInRect: rect
           fromRect: NSZeroRect
          operation: NSCompositeSourceOver
           fraction: 1.0];
  pixels = [[NSBitmapImageRep alloc] initWithFocusedViewRect: rect];
  glyph = EauPixelsAreDarkGlyph(pixels);
  if (glyph)
    {
      [[NSColor whiteColor] set];
      NSRectFillUsingOperation(rect, NSCompositeSourceIn);
    }
  [white unlockFocus];

  if (cache == nil)
    {
      cache = [NSMutableDictionary dictionary];
      objc_setAssociatedObject(image, &kInsetImagesKey, cache,
                               OBJC_ASSOCIATION_RETAIN);
    }
  [cache setObject: (glyph ? (id)white : (id)[NSNull null]) forKey: key];
  return glyph ? white : image;
}
