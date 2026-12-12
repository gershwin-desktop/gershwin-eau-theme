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
 * content area rather than of the window.
 * Only the key window's toolbar has the gradient: the others are flat
 * window gray, as their title bars are, so the window being worked in
 * stands out from the ones behind it. */

#import "Eau.h"
#import <GNUstepGUI/GSToolbarView.h>

/* the button (or view holder) an item shows in the toolbar */
@interface NSToolbarItem (EauToolbarBackView)
- (NSView *) _backView;
@end

/* the view a window shows its toolbar in */
@interface NSToolbar (EauToolbarView)
- (GSToolbarView *) _toolbarView;
@end

/* The toolbar's look follows whether its window is key, so it is redrawn
 * whenever that changes. */
@interface EauToolbarRedrawer : NSObject
@end

@implementation EauToolbarRedrawer

+ (void) load
{
  NSNotificationCenter *nc = [NSNotificationCenter defaultCenter];

  [nc addObserver: self
         selector: @selector(windowKeyStateChanged:)
             name: NSWindowDidBecomeKeyNotification
           object: nil];
  [nc addObserver: self
         selector: @selector(windowKeyStateChanged:)
             name: NSWindowDidResignKeyNotification
           object: nil];
}

+ (void) windowKeyStateChanged: (NSNotification *)notification
{
  NSToolbar *toolbar = [[notification object] toolbar];

  if (EauThemeIsActive() && [toolbar isVisible])
    {
      [[toolbar _toolbarView] setNeedsDisplay: YES];
    }
}

@end

/* A toolbar whose items are selectable (a preferences window's panes) shows
 * the chosen one sunk into the bar: a darker well the bar's full height,
 * edged by a hairline on either side.  The stock button only changes its
 * state, which a borderless button does not draw, so nothing told the panes
 * apart. */
static void
EauDrawSelectedToolbarItem(GSToolbarView *view, CGFloat height)
{
  NSToolbar *toolbar = [view toolbar];
  NSString *selected = [toolbar selectedItemIdentifier];
  if (selected == nil)
    {
      return;
    }
  NSEnumerator *e = [[toolbar items] objectEnumerator];
  NSToolbarItem *item;
  while ((item = [e nextObject]) != nil)
    {
      if (![[item itemIdentifier] isEqualToString: selected]
          || ![item respondsToSelector: @selector(_backView)])
        {
          continue;
        }
      NSView *back = [item _backView];
      if ([back window] != [view window] || [back isHiddenOrHasHiddenAncestor])
        {
          continue;
        }
      NSRect r = [view convertRect: [back bounds] fromView: back];
      NSRect well = NSMakeRect(floor(NSMinX(r)), 1, ceil(NSWidth(r)), height - 1);
      [[NSColor colorWithCalibratedWhite: 0.0 alpha: 0.10] set];
      NSRectFillUsingOperation(well, NSCompositeSourceOver);
      [[NSColor colorWithCalibratedWhite: 0.0 alpha: 0.22] set];
      NSRectFillUsingOperation(NSMakeRect(NSMinX(well), NSMinY(well), 1, NSHeight(well)), NSCompositeSourceOver);
      NSRectFillUsingOperation(NSMakeRect(NSMaxX(well) - 1, NSMinY(well), 1, NSHeight(well)), NSCompositeSourceOver);
    }
}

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
  NSView *view = [NSView focusView];

  /* Over the whole toolbar, clipped to what is redrawn: a gradient spread
   * over only the redrawn part would show a seam where it meets the rest. */
  [NSGraphicsContext saveGraphicsState];
  NSRectClip(aRect);
  if ([[view window] isKeyWindow])
    {
      NSGradient *gradient =
        [[NSGradient alloc] initWithStartingColor: [NSColor colorWithCalibratedWhite: 0.82 alpha: 1.0]
                                      endingColor: [NSColor colorWithCalibratedWhite: 0.92 alpha: 1.0]];
      [gradient drawInRect: NSMakeRect(0, 0, width, height) angle: 90.0];
    }
  else
    {
      [[self toolbarBackgroundColor] set];
      NSRectFill(aRect);
    }
  if ([view isKindOfClass: [GSToolbarView class]])
    {
      EauDrawSelectedToolbarItem((GSToolbarView *)view, height);
    }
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
