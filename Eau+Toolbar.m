/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* Eau+Toolbar.m - a window's toolbar is a surface the window's frame
 * continues into: a subtle vertical gradient, lighter at the top, over a
 * hairline that sets it off from the content.  It is the same bar apps
 * draw themselves at the top of their windows (AppGarden's, Player's), so
 * the top of every app's window looks alike.
 * GSTheme's default toolbar background is clear, which let the white
 * behind the toolbar show through, so a toolbar looked like part of the
 * content area rather than of the window. */

#import "Eau.h"
#import <GNUstepGUI/GSToolbarView.h>

@implementation Eau (EauToolbar)

/* Opaque, so GSToolbarView reports itself opaque and nothing behind it is
 * drawn first. */
- (NSColor *) toolbarBackgroundColor
{
  return [NSColor windowBackgroundColor];
}

- (NSColor *) toolbarBorderColor
{
  return [NSColor gridColor];
}

/* GSToolbarView is not flipped: y grows upwards, as in the stock drawing. */
- (void) drawToolbarRect: (NSRect)aRect
                   frame: (NSRect)viewFrame
              borderMask: (unsigned int)borderMask
{
  CGFloat width = NSWidth(viewFrame);
  CGFloat height = NSHeight(viewFrame);
  NSGradient *gradient =
    [[NSGradient alloc] initWithStartingColor: [NSColor colorWithCalibratedWhite: 0.82 alpha: 1.0]
                                  endingColor: [NSColor colorWithCalibratedWhite: 0.92 alpha: 1.0]];

  /* Over the whole toolbar, clipped to what is redrawn: a gradient spread
   * over only the redrawn part would show a seam where it meets the rest. */
  [NSGraphicsContext saveGraphicsState];
  NSRectClip(aRect);
  [gradient drawInRect: NSMakeRect(0, 0, width, height) angle: 90.0];
  [NSGraphicsContext restoreGraphicsState];

  [[self toolbarBorderColor] set];
  if (borderMask & GSToolbarViewBottomBorder)
    {
      NSRectFill(NSMakeRect(0, 0, width, 1));
    }
  if (borderMask & GSToolbarViewTopBorder)
    {
      NSRectFill(NSMakeRect(0, height - 1, width, 1));
    }
  if (borderMask & GSToolbarViewLeftBorder)
    {
      NSRectFill(NSMakeRect(0, 0, 1, height));
    }
  if (borderMask & GSToolbarViewRightBorder)
    {
      NSRectFill(NSMakeRect(width - 1, 0, 1, height));
    }
}

@end
