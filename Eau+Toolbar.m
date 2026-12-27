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
 * Only the toolbar of the window being worked in has the gradient: the
 * key window's, or the main window's while an inspector or other panel
 * takes the keys, as its title bar keeps looking active then.  The others
 * are flat
 * window gray, as their title bars are, so the window being worked in
 * stands out from the ones behind it.  Their bordered controls and search
 * fields are faded toward that gray as well, lighter but still clearly
 * there: they still work, so they must not look disabled. */

#import "Eau.h"
#import "AppearanceMetrics.h"
#import <GNUstepGUI/GSToolbarView.h>
#import <objc/runtime.h>

/* the button (or view holder) an item shows in the toolbar */
@interface NSToolbarItem (EauToolbarBackView)
- (NSView *) _backView;
@end

/* the view a window shows its toolbar in */
@interface NSToolbar (EauToolbarView)
- (GSToolbarView *) _toolbarView;
@end

/* The toolbar's look follows whether its window is key or main, so it is
 * redrawn whenever either changes. */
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
  [nc addObserver: self
         selector: @selector(windowKeyStateChanged:)
             name: NSWindowDidBecomeMainNotification
           object: nil];
  [nc addObserver: self
         selector: @selector(windowKeyStateChanged:)
             name: NSWindowDidResignMainNotification
           object: nil];
}

/* The whole toolbar view, so the controls in it are redrawn too. */
+ (void) windowKeyStateChanged: (NSNotification *)notification
{
  NSToolbar *toolbar = [[notification object] toolbar];

  if (EauThemeIsActive() && [toolbar isVisible])
    {
      [[toolbar _toolbarView] setNeedsDisplay: YES];
    }
}

@end

/* How far a control in the toolbar of a window that is not key is faded
 * toward the toolbar: its label stays much darker than a disabled one. */
static const CGFloat EauInactiveToolbarControlFade = 0.35;

BOOL
EauToolbarWindowIsActive(NSWindow *window)
{
  return [window isKeyWindow] || [window isMainWindow];
}

void
EauFadeControlInInactiveToolbar(NSView *control, NSRect frame)
{
  NSWindow *window = [control window];
  NSView *ancestor;

  if (!EauThemeIsActive() || window == nil || EauToolbarWindowIsActive(window))
    {
      return;
    }
  for (ancestor = [control superview]; ancestor != nil; ancestor = [ancestor superview])
    {
      if ([ancestor isKindOfClass: [GSToolbarView class]])
        {
          /* The toolbar behind is flat in such a window, so the corners
           * around a rounded bezel take the same color they already have. */
          [[EauSafeCalibratedRGB([[GSTheme theme] toolbarBackgroundColor])
             colorWithAlphaComponent: EauInactiveToolbarControlFade] set];
          NSRectFillUsingOperation(frame, NSCompositeSourceOver);
          return;
        }
    }
}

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
  if (EauToolbarWindowIsActive([view window]))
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

/* The button of a toolbar item.  libs-gui makes one with a long label just 3
 * pixels wider than the label on each side: neighboring labels nearly touch,
 * and the last one lies against the window's border.
 *
 * TODO: Upstream to GNUstep - InsetItemTextX of NSToolbarItem.m should be 8. */
@interface NSButton (EauToolbarItemButton)
- (void) eau_layoutToolbarItem;
@end

@implementation NSButton (EauToolbarItemButton)

+ (void) load
{
  Class button = objc_getClass("GSToolbarButton");
  Method original = class_getInstanceMethod(button, @selector(layout));
  Method replacement = class_getInstanceMethod(self, @selector(eau_layoutToolbarItem));

  method_exchangeImplementations(original, replacement);
}

- (void) eau_layoutToolbarItem
{
  NSSize size;
  CGFloat labelWidth;

  [self eau_layoutToolbarItem];
  if (!EauThemeIsActive() || [self imagePosition] == NSImageOnly)
    {
      return;
    }
  size = [self frame].size;
  labelWidth = [[self title] sizeWithAttributes: @{ NSFontAttributeName: [self font] }].width;
  size.width = MAX(size.width, ceil(labelWidth) + 2 * METRICS_SPACE_8);
  [self setFrameSize: size];
}

@end

/* The text being typed into a search field in a toolbar is drawn by the
 * field editor, a text view over the field, after the field itself, so it
 * is faded here as the field is. */
@interface NSTextView (EauToolbarFieldEditor)
- (void) eau_drawRect: (NSRect)rect;
@end

@implementation NSTextView (EauToolbarFieldEditor)

+ (void) load
{
  Method original = class_getInstanceMethod(self, @selector(drawRect:));
  Method replacement = class_getInstanceMethod(self, @selector(eau_drawRect:));

  method_exchangeImplementations(original, replacement);
}

- (void) eau_drawRect: (NSRect)rect
{
  if (!EauThemeIsActive())
    {
      [self eau_drawRect: rect];
      return;
    }
  [self eau_drawRect: rect];
  if ([self isFieldEditor])
    {
      EauFadeControlInInactiveToolbar(self, rect);
    }
}

@end
