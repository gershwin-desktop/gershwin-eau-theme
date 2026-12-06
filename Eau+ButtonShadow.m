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
   through.  Each button registers its frame when it draws its bezel. */

static const void *EauShadowOverlayKey = &EauShadowOverlayKey;
static const CGFloat kEauShadowReach = 3.0;

@interface EauShadowOverlay : NSView
{
  NSMapTable *_entries;
}
- (BOOL) registerButton: (NSView *)button rect: (NSRect)rect radius: (CGFloat)radius;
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

/* Returns whether anything changed, so a button that redraws every frame (the
   pulsing default button) does not make the overlay repaint every frame. */
- (BOOL) registerButton: (NSView *)button rect: (NSRect)rect radius: (CGFloat)radius
{
  NSValue *entry = [NSValue valueWithRect: NSMakeRect(rect.origin.x, rect.origin.y,
                                                      rect.size.width, rect.size.height)];
  NSDictionary *old = [_entries objectForKey: button];
  NSValue *oldRect = [old objectForKey: @"rect"];
  NSNumber *oldRadius = [old objectForKey: @"radius"];

  if (oldRect != nil && NSEqualRects([oldRect rectValue], rect)
      && [oldRadius doubleValue] == radius)
    {
      return NO;
    }
  [_entries setObject: @{ @"rect": entry, @"radius": @(radius) } forKey: button];
  return YES;
}

- (void) drawRect: (NSRect)dirtyRect
{
  NSArray *buttons = NSAllMapTableKeys(_entries);

  for (NSView *button in buttons)
    {
      if ([button window] != [self window] || [button isHiddenOrHasHiddenAncestor])
        {
          [_entries removeObjectForKey: button];
          continue;
        }
      NSDictionary *entry = [_entries objectForKey: button];
      NSRect body = [[entry objectForKey: @"rect"] rectValue];
      CGFloat radius = [[entry objectForKey: @"radius"] doubleValue];
      NSRect reach = NSInsetRect(NSOffsetRect(body, 0, -kEauShadowReach), -1, -1);

      if (!NSIntersectsRect(reach, dirtyRect))
        {
          continue;
        }

      /* Everything but the button's own face. */
      NSBezierPath *outside = [NSBezierPath bezierPathWithRect: NSInsetRect(reach, -2, -2)];
      [outside appendBezierPath: [NSBezierPath bezierPathWithRoundedRect: body
                                                                 xRadius: radius
                                                                 yRadius: radius]];
      [outside setWindingRule: NSEvenOddWindingRule];

      [NSGraphicsContext saveGraphicsState];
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
      [overlay setFrame: [content bounds]];
      [content addSubview: overlay];
      EauRaiseFocusOverlayInWindow(window);
    }
  else if (!NSEqualRects([overlay frame], [content bounds]))
    {
      [overlay setFrame: [content bounds]];
    }

  NSRect rect = [button convertRect: frameInButton toView: overlay];
  if ([overlay registerButton: button rect: rect radius: radius])
    {
      [overlay setNeedsDisplayInRect:
        NSInsetRect(NSOffsetRect(rect, 0, -kEauShadowReach), -3, -3)];
    }
}

/* Take the overlay out of a window when another theme takes over. */
void EauRemoveShadowOverlayFromWindow(NSWindow *window)
{
  EauShadowOverlay *overlay = objc_getAssociatedObject(window, EauShadowOverlayKey);

  if (overlay == nil)
    {
      return;
    }
  [overlay removeFromSuperview];
  objc_setAssociatedObject(window, EauShadowOverlayKey, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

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
