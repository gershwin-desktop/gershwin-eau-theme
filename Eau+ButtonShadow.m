/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "Eau.h"
#import <AppKit/AppKit.h>
#import <objc/runtime.h>

/* A button casts a soft shadow just below itself.  A control can only draw
   inside its own frame, so the shadow lives in a transparent view pinned over
   the window's content view, like the focus ring's overlay: it draws outside
   the buttons' bounds, never over their faces, and passes every mouse event
   through.  Each button registers its frame when it draws its bezel.  The
   shadow of a button in a scroll view is cut off where the button is, and
   follows it when it scrolls without being drawn again. */

static const void *EauShadowOverlayKey = &EauShadowOverlayKey;
static const CGFloat kEauShadowReach = 3.0;
/* Just ahead of the redisplay of the windows in a turn of the run loop, which
   NSWindow schedules with the order 600000. */
static const NSUInteger kEauSettleShadowsOrder = 599999;

/* One button's shadow.  touched is whether any of it has been painted into
   the window, painted whether all of it, as registered, is there or is going
   to be (a redraw of its place is pending). */
@interface EauShadowEntry : NSObject
{
@public
  NSRect rect;
  NSRect rectInButton;
  CGFloat radius;
  BOOL touched;
  BOOL painted;
}
@end

@implementation EauShadowEntry
@end

static NSRect EauShadowReach(NSRect body)
{
  return NSInsetRect(NSOffsetRect(body, 0, -kEauShadowReach), -1, -1);
}

@interface EauShadowOverlay : NSView
{
  NSMapTable *_entries;
  BOOL _settleScheduled;
  BOOL _settledOnce;
  BOOL _paintingUntouchedOnly;
}
- (void) registerButton: (NSView *)button frame: (NSRect)rectInButton radius: (CGFloat)radius;
- (void) shadowsPaintedOverInRect: (NSRect)rect;
- (void) cancelSettling;
@end

@implementation EauShadowOverlay

- (instancetype) initWithFrame: (NSRect)frame
{
  self = [super initWithFrame: frame];
  if (self != nil)
    {
      _entries = [NSMapTable weakToStrongObjectsMapTable];
    }
  return self;
}

- (BOOL) isOpaque
{
  return NO;
}

- (NSView *) hitTest: (NSPoint)aPoint
{
  return nil;
}

/* A button registers while it draws, and nothing is invalidated then: the
   overlay is the topmost view, so a display pass that covers the shadow's place
   draws it after the button, in the same pass.  Invalidating at once left
   that place dirty behind the pass and the window was drawn a second time for
   a shadow it already showed - the whole window after it opened, since its
   buttons lie all over it.  What a pass did not paint is settled on the next
   turn of the run loop, ahead of the windows' own redisplay there, so a
   shadow that does need a redraw gets it in the turn it always did.  A button
   that redraws every frame (the pulsing default button) registers nothing new
   and schedules nothing. */
- (void) registerButton: (NSView *)button frame: (NSRect)rectInButton radius: (CGFloat)radius
{
  NSRect rect = [button convertRect: rectInButton toView: self];
  EauShadowEntry *entry = [_entries objectForKey: button];

  if (entry != nil && NSEqualRects(entry->rect, rect) && entry->radius == radius)
    {
      return;
    }
  if (entry == nil)
    {
      entry = [[EauShadowEntry alloc] init];
      [_entries setObject: entry forKey: button];
    }
  entry->rect = rect;
  entry->rectInButton = rectInButton;
  entry->radius = radius;
  entry->painted = NO;
  [self scheduleSettling];
}

/* A scroll view that draws a part of itself again draws over the shadows in
   it, and the window does not always go on to the overlay then. */
- (void) shadowsPaintedOverInRect: (NSRect)rect
{
  for (NSView *button in NSAllMapTableKeys(_entries))
    {
      EauShadowEntry *entry = [_entries objectForKey: button];
      NSRect body;

      if ([button window] != [self window])
        {
          continue;
        }
      body = [button convertRect: entry->rectInButton toView: self];
      if (NSIntersectsRect(EauShadowReach(body), rect))
        {
          entry->painted = NO;
          [self scheduleSettling];
        }
    }
}

- (void) scheduleSettling
{
  if (!_settleScheduled)
    {
      _settleScheduled = YES;
      [[NSRunLoop currentRunLoop]
        performSelector: @selector(settleShadows)
                 target: self
               argument: nil
                  order: kEauSettleShadowsOrder
                  modes: [NSArray arrayWithObjects: NSDefaultRunLoopMode,
                    NSModalPanelRunLoopMode, NSEventTrackingRunLoopMode, nil]];
    }
}

- (void) cancelSettling
{
  [[NSRunLoop currentRunLoop] cancelPerformSelector: @selector(settleShadows)
                                             target: self
                                           argument: nil];
  _settleScheduled = NO;
}

- (void) settleShadows
{
  NSView *content = [self superview];

  _settleScheduled = NO;
  if (content == nil)
    {
      return;
    }

  /* The overlay is attached while the first button of a window draws, when
     the pass under way has already chosen the views it draws, so that pass
     shows no shadow at all.  A shadow of which nothing is in the window yet
     lies over pixels that pass has just drawn: painting it alone, on top of
     them, gives the pixels a second pass over the whole window would, without
     drawing the window again.  Only this once, while the overlay is new and
     nothing it painted can have been left behind anywhere, and not when a
     view lies over the overlay (the focus ring): the shadows belong under
     it. */
  if (!_settledOnce && [[content subviews] lastObject] == self)
    {
      _paintingUntouchedOnly = YES;
      [self displayRectIgnoringOpacity: [self bounds]];
      _paintingUntouchedOnly = NO;
    }
  _settledOnce = YES;

  for (NSView *button in NSAllMapTableKeys(_entries))
    {
      EauShadowEntry *entry = [_entries objectForKey: button];

      if (!entry->painted)
        {
          NSRect body = [button convertRect: entry->rectInButton toView: self];

          entry->painted = YES;
          [self setNeedsDisplayInRect: NSInsetRect(EauShadowReach(body), -2, -2)];
        }
    }
}

- (void) drawRect: (NSRect)dirtyRect
{
  NSArray *buttons = NSAllMapTableKeys(_entries);
  BOOL inWindow = ([NSGraphicsContext currentContext] == [[self window] graphicsContext]);

  for (NSView *button in buttons)
    {
      if ([button window] != [self window] || [button isHiddenOrHasHiddenAncestor])
        {
          [_entries removeObjectForKey: button];
          continue;
        }
      EauShadowEntry *entry = [_entries objectForKey: button];
      NSRect body = [button convertRect: entry->rectInButton toView: self];
      CGFloat radius = entry->radius;
      NSRect reach = EauShadowReach(body);

      if (!NSIntersectsRect(reach, dirtyRect) || (_paintingUntouchedOnly && entry->touched))
        {
          continue;
        }
      if (inWindow)
        {
          entry->touched = YES;
          /* Painted in part only, the rest still needs its redraw.  What
             lies outside the overlay never shows. */
          if (NSContainsRect(dirtyRect, NSIntersectionRect(reach, [self visibleRect])))
            {
              entry->painted = YES;
            }
        }

      /* Everything but the button's own face. */
      NSBezierPath *outside = [NSBezierPath bezierPathWithRect: NSInsetRect(reach, -2, -2)];
      [outside appendBezierPath: [NSBezierPath bezierPathWithRoundedRect: body
                                                                 xRadius: radius
                                                                 yRadius: radius]];
      [outside setWindingRule: NSEvenOddWindingRule];

      NSClipView *clipView = [[button enclosingScrollView] contentView];

      [NSGraphicsContext saveGraphicsState];
      if (clipView != nil && [button isDescendantOf: clipView])
        {
          NSRectClip([self convertRect: [clipView visibleRect] fromView: clipView]);
        }
      [outside addClip];
      /* A blur standing in as layers: the nearer, the darker. */
      CGFloat alphas[3] = { 0.04, 0.07, 0.10 };
      for (int layer = 0; layer < 3; layer++)
        {
          CGFloat offset = kEauShadowReach - layer;
          [[NSColor colorWithCalibratedWhite: 0.0 alpha: alphas[layer]] setFill];
          [[NSBezierPath bezierPathWithRoundedRect: NSOffsetRect(body, 0, -offset)
                                           xRadius: radius
                                           yRadius: radius] fill];
        }
      [NSGraphicsContext restoreGraphicsState];
    }
}

@end

static EauShadowOverlay *EauShadowOverlayForWindow(NSWindow *window)
{
  EauShadowOverlay *overlay = objc_getAssociatedObject(window, EauShadowOverlayKey);

  if (overlay == nil)
    {
      overlay = [[EauShadowOverlay alloc] initWithFrame: NSZeroRect];
      [overlay setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      objc_setAssociatedObject(window, EauShadowOverlayKey, overlay,
                               OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
  return overlay;
}

void EauRegisterButtonShadow(NSView *button, NSRect frameInButton, CGFloat radius)
{
  NSWindow *window = [button window];
  NSView *content = [window contentView];

  if (!EauThemeIsActive() || window == nil || content == nil)
    {
      return;
    }

  EauShadowOverlay *overlay = EauShadowOverlayForWindow(window);
  if ([overlay superview] != content)
    {
      /* A view is marked for display over its whole frame when it is added.
         Added empty and sized afterwards, the overlay leaves the content view
         as it is: this runs while the window draws, and what it dirtied here
         was the whole window, drawn again right after the pass. */
      [overlay setFrame: NSZeroRect];
      [content addSubview: overlay];
      [overlay setFrame: [content bounds]];
      EauRaiseFocusOverlayInWindow(window);
    }
  else if (!NSEqualRects([overlay frame], [content bounds]))
    {
      [overlay setFrame: [content bounds]];
    }

  [overlay registerButton: button
                    frame: frameInButton
                   radius: radius];
}

/* Take the overlay out of a window when another theme takes over. */
void EauRemoveShadowOverlayFromWindow(NSWindow *window)
{
  EauShadowOverlay *overlay = objc_getAssociatedObject(window, EauShadowOverlayKey);

  if (overlay == nil)
    {
      return;
    }
  [overlay cancelSettling];
  [overlay removeFromSuperview];
  objc_setAssociatedObject(window, EauShadowOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@interface NSClipView (EauShadowInvalidation)
- (void) EAU_drawRect: (NSRect)rect;
@end

@implementation NSClipView (EauShadowInvalidation)

+ (void) load
{
  method_exchangeImplementations(class_getInstanceMethod(self, @selector(drawRect:)),
                                 class_getInstanceMethod(self, @selector(EAU_drawRect:)));
}

- (void) EAU_drawRect: (NSRect)rect
{
  EauShadowOverlay *overlay = objc_getAssociatedObject([self window], EauShadowOverlayKey);

  [self EAU_drawRect: rect];
  [overlay shadowsPaintedOverInRect: [self convertRect: rect toView: overlay]];
}

@end

/* A button that goes away or moves leaves its shadow behind in the margin the
   superview would not repaint, so those changes dirty the margin too. */
@interface NSButton (EauShadowInvalidation)
- (void) EAU_setHidden: (BOOL)flag;
- (void) EAU_removeFromSuperview;
- (void) EAU_setFrame: (NSRect)frame;
@end

@implementation NSButton (EauShadowInvalidation)

+ (void) load
{
  struct { SEL original; SEL replacement; } pairs[] = {
    { @selector(setHidden:), @selector(EAU_setHidden:) },
    { @selector(removeFromSuperview), @selector(EAU_removeFromSuperview) },
    { @selector(setFrame:), @selector(EAU_setFrame:) },
  };

  for (size_t i = 0; i < sizeof(pairs) / sizeof(pairs[0]); i++)
    {
      Method orig = class_getInstanceMethod(self, pairs[i].original);
      Method swiz = class_getInstanceMethod(self, pairs[i].replacement);

      if (orig == NULL || swiz == NULL)
        {
          continue;
        }
      /* Inherited from NSView: add-then-replace so only buttons are affected. */
      if (class_addMethod(self, pairs[i].original, method_getImplementation(swiz),
                          method_getTypeEncoding(swiz)))
        {
          class_replaceMethod(self, pairs[i].replacement, method_getImplementation(orig),
                              method_getTypeEncoding(orig));
        }
      else
        {
          method_exchangeImplementations(orig, swiz);
        }
    }
}

- (void) EAU_dirtyShadowMargin
{
  NSView *parent = [self superview];

  if (EauThemeIsActive() && parent != nil)
    {
      [parent setNeedsDisplayInRect:
        NSInsetRect(NSOffsetRect([self frame], 0, [parent isFlipped] ? kEauShadowReach : -kEauShadowReach),
                    -3, -3)];
    }
}

- (void) EAU_setHidden: (BOOL)flag
{
  [self EAU_dirtyShadowMargin];
  [self EAU_setHidden: flag];
}

- (void) EAU_removeFromSuperview
{
  [self EAU_dirtyShadowMargin];
  [self EAU_removeFromSuperview];
}

- (void) EAU_setFrame: (NSRect)frame
{
  [self EAU_dirtyShadowMargin];
  [self EAU_setFrame: frame];
}

@end
