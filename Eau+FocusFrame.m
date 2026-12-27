#import "Eau.h"
#import "Eau+Drawings.h"
#import "Eau+Stepper.h"
#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#import "Behaviors/GBThemeHooks+FocusRing.h"

/* Whether the focus ring is currently allowed to show.  The policy (rings
 * only after Tab, hidden again by the mouse) belongs to GershwinBehaviors,
 * which reports every change through -gbKeyboardFocusVisibilityChanged:inWindow:;
 * this only mirrors it for drawing. */
static BOOL eauKeyboardFocusVisible = NO;

/* A transparent view pinned on top of the window's content view.  Drawing the
 * focus ring here (instead of inside the focused control) means it is never
 * clipped to the control's cell-frame bounds, it sits on top of neighbouring
 * widgets, and it can be traced just outside the control so it composites. */
@interface EauFocusOverlay : NSView
@property (nonatomic, retain) NSBezierPath *ringPath;
@property (nonatomic, assign) NSView *focusedView;
@end

@implementation EauFocusOverlay
- (BOOL) isOpaque
{
  return NO;
}
/* The overlay is pinned on top of the whole content view so the ring can sit
 * outside the focused widget and over its neighbours.  A plain NSView accepts
 * hit-testing, so without this every mouse event would land on the overlay and
 * never reach the button beneath it - the dialog's OK button would do nothing.
 * Returning nil makes the overlay fully transparent to the event system so
 * clicks and tracking fall through to the real controls. */
- (NSView *) hitTest: (NSPoint)aPoint
{
  return nil;
}
- (void) drawRect: (NSRect) rect
{
  if (_ringPath == nil)
    return;
  /* The ring is only valid while its control is still the first responder;
   * drop it the moment focus moves elsewhere. */
  if ([[self window] firstResponder] != _focusedView)
    {
      _ringPath = nil;
      return;
    }
  /* A bright blue glow: solid next to the control and fading out to the
   * outside.  The path is traced 2px outside the widget (GNUstep only
   * composites this overlay's stroke when it stays in the margin, off the
   * opaque face).  Strokes of decreasing width are laid over each other, widest
   * and faintest first: a stroke of width w spans [2 - w/2, 2 + w/2] outward
   * from the widget outline, so the 4px stroke has its inner edge exactly on
   * the outline (flush, no gap) while the wider, fainter ones carry the glow
   * on to the neighbours. */
  static const CGFloat widths[] = { 10.0, 9.0, 8.0, 7.0, 6.0, 5.0, 4.0, 3.0 };
  static const CGFloat alphas[] = { 0.02, 0.035, 0.05, 0.065, 0.09, 0.13, 0.20, 0.34 };
  for (size_t i = 0; i < sizeof(widths) / sizeof(widths[0]); i++)
    {
      [[NSColor colorWithCalibratedRed: 0.45 green: 0.75 blue: 1.0 alpha: alphas[i]] setStroke];
      [_ringPath setLineWidth: widths[i]];
      [_ringPath stroke];
    }
}
@end

static const void *EauFocusOverlayKey = &EauFocusOverlayKey;

/* Clear any ring already painted for a window (used when navigation leaves
 * keyboard mode) and drop the overlay's cached path so it stops compositing.
 * Defined after EauFocusOverlay so the class and its associated-object key are
 * in scope. */
static void eauHideFocusRing(NSWindow *win)
{
  if (win == nil)
    return;
  EauFocusOverlay *ov = objc_getAssociatedObject(win, EauFocusOverlayKey);
  if (ov != nil && [ov ringPath] != nil)
    {
      NSRect old = [[ov ringPath] bounds];
      [ov setRingPath: nil];
      [ov setNeedsDisplayInRect: NSInsetRect(old, -10, -10)];
    }
}

/* Focus can leave a ringed control for one that draws no ring (a text field),
   and nothing then tells the overlay: the old ring stayed on screen, half
   repainted by whatever redrew inside its control.  Moving the first
   responder clears a ring that no longer belongs to it. */
@interface NSWindow (EauFocusRingFollowsResponder)
- (BOOL) EAU_makeFirstResponder: (NSResponder *)responder;
@end

@implementation NSWindow (EauFocusRingFollowsResponder)

+ (void) load
{
  Method orig = class_getInstanceMethod(self, @selector(makeFirstResponder:));
  Method swiz = class_getInstanceMethod(self, @selector(EAU_makeFirstResponder:));

  if (orig != NULL && swiz != NULL)
    {
      method_exchangeImplementations(orig, swiz);
    }
}

- (BOOL) EAU_makeFirstResponder: (NSResponder *)responder
{
  BOOL accepted = [self EAU_makeFirstResponder: responder];

  if (accepted && EauThemeIsActive())
    {
      EauFocusOverlay *ov = objc_getAssociatedObject(self, EauFocusOverlayKey);

      if (ov != nil && [ov ringPath] != nil && [ov focusedView] != (NSView *)responder)
        {
          eauHideFocusRing(self);
        }
    }
  return accepted;
}

@end

/* The ring is drawn over everything, shadows included: bring its overlay back
   to the top whenever another overlay has been attached over it. */
void EauRaiseFocusOverlayInWindow(NSWindow *win)
{
  EauFocusOverlay *ov = objc_getAssociatedObject(win, EauFocusOverlayKey);
  NSView *cv = [win contentView];

  if (ov != nil && cv != nil && [ov superview] == cv && [[cv subviews] lastObject] != ov)
    {
      [cv addSubview: ov positioned: NSWindowAbove relativeTo: nil];
    }
}

/* Called when another theme takes over: the overlay is Eau's view and has no
 * business sitting on top of a window the rest of the run. */
void EauRemoveFocusOverlayFromWindow(NSWindow *win)
{
  EauFocusOverlay *ov;

  if (win == nil)
    return;
  ov = objc_getAssociatedObject(win, EauFocusOverlayKey);
  if (ov == nil)
    return;
  [ov setRingPath: nil];
  [ov setFocusedView: nil];
  [ov removeFromSuperview];
  objc_setAssociatedObject(win, EauFocusOverlayKey, nil,
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

static EauFocusOverlay *eauOverlayForWindow(NSWindow *win)
{
  EauFocusOverlay *ov = objc_getAssociatedObject(win, EauFocusOverlayKey);
  if (ov == nil)
    {
      ov = [[EauFocusOverlay alloc] initWithFrame: NSZeroRect];
      [ov setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
      objc_setAssociatedObject(win, EauFocusOverlayKey, ov,
                               OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
  return ov;
}

/* The box of a check box or the circle of a radio button within its cell's
   frame.  Their view is as wide as the layout made it, usually far wider than
   the title, and a ring around all of that says nothing about the control it
   belongs to.  NSZeroRect for any other cell. */
static NSRect eauIndicatorRect(NSCell *cell, NSRect frame, BOOL *isRound)
{
  NSImage *image = [cell image];
  NSSize size = [image size];
  NSRect rect;

  /* -setButtonType: gives the cell one of these two images. */
  *isRound = image == [NSImage imageNamed: @"NSRadioButton"];
  if (image == nil || ![cell isKindOfClass: [NSButtonCell class]]
      || !(*isRound || image == [NSImage imageNamed: @"NSSwitch"]))
    return NSZeroRect;
  rect.size = size;
  rect.origin.y = NSMidY(frame) - size.height / 2.0;
  switch ([(NSButtonCell *)cell imagePosition])
    {
      case NSImageLeft:
        rect.origin.x = NSMinX(frame);
        break;
      case NSImageRight:
        rect.origin.x = NSMaxX(frame) - size.width;
        break;
      default:
        rect.origin.x = NSMidX(frame) - size.width / 2.0;
        break;
    }
  return rect;
}

@implementation Eau (EauFocusFrame)

- (void) drawFocusFrame: (NSRect) frame view: (NSView*) view
{
  /* Keyboard navigation not active yet (window just opened, or the user is
   * using the mouse): do not paint a focus ring, so nothing is outlined until
   * Tab is pressed.  Also clear any ring left over from a previous keyboard
   * session so it does not linger after the user clicks away. */
  /* Without GershwinBehaviors nobody would ever turn the flag on, so fall
   * back to stock GNUstep and always draw the ring. */
  if (!eauKeyboardFocusVisible && NSClassFromString(@"GBBehaviors") != Nil)
    {
      eauHideFocusRing([view window]);
      return;
    }
  NSBezierPath * path;
  /* Trace the ring 2px outside the control's outline ([view bounds] / selected
   * cell frame).  drawFocusFrame is handed the cell interior (a few px inset),
   * which would sit on the opaque face and not composite, so we use the view's
   * own bounds, where the face is drawn. */
  CGFloat m = 2.0;
  NSRect base;
  if([view class] == [NSMatrix class])
    {
      NSUInteger row = [(NSMatrix*)view selectedRow];
      NSUInteger col = [(NSMatrix*)view selectedColumn];
      base = [(NSMatrix*) view cellFrameAtRow:row column: col];
    }
  else
    {
      base = [view bounds];
    }
  BOOL isRound = NO;
  NSCell *cell = nil;
  if ([view class] == [NSMatrix class])
    {
      cell = [(NSMatrix *)view selectedCell];
    }
  else if ([view isKindOfClass: [NSButton class]])
    {
      cell = [(NSButton *)view cell];
    }
  NSRect indicator = eauIndicatorRect(cell, base, &isRound);
  if (!NSIsEmptyRect(indicator))
    {
      base = indicator;
    }
  NSRect fr = NSInsetRect(base, -m, -m);

  if (!NSIsEmptyRect(indicator))
    {
      path = isRound ? [NSBezierPath bezierPathWithOvalInRect: fr]
                     : [NSBezierPath bezierPathWithRoundedRect: fr xRadius: 3 yRadius: 3];
    }
  else if([view class] == [NSButton class])
    {
        NSButton *focusButton = (NSButton*)view;
        int bezel_style = [focusButton bezelStyle];
        switch (bezel_style)
          {
            case NSTexturedSquareBezelStyle:
            case NSSmallSquareBezelStyle:
            case NSRegularSquareBezelStyle:
            case NSShadowlessSquareBezelStyle:
            case NSThickSquareBezelStyle:
            case NSThickerSquareBezelStyle:
              path = [NSBezierPath bezierPathWithRect: fr];
              break;
            default:
              {
                CGFloat r = [self _eau_radiusForFrame: base];
                CGFloat leftR = r, rightR = r;
                [self _eau_adjacencyRadiiForView: view
                                      baseRadius: r
                                       leftRadius: &leftR
                                      rightRadius: &rightR];
                path = [self _eau_roundedPath: fr
                                       topLeft: leftR
                                      topRight: rightR
                                    bottomLeft: leftR
                                   bottomRight: rightR];
              }
              break;
          }
    }
  else if([view class] == [NSStepper class])
    {
      path = [self stepperBezierPathWithFrame: fr];
    }
  else if([view class] == [NSPopUpButton class])
    {
      path = [NSBezierPath bezierPathWithRoundedRect: fr xRadius: 3 yRadius: 3];
    }
  else if([view class] == [NSMatrix class])
    {
      path = [NSBezierPath bezierPathWithRoundedRect: fr xRadius: 3 yRadius: 3];
    }
  else
    {
      path = [NSBezierPath bezierPathWithRect: fr];
    }

  NSWindow *win = [view window];
  NSView *cv = [win contentView];
  if (cv == nil)
    return;
  NSRect vr = [view convertRect: base toView: cv];
  NSBezierPath *ring = [path copy];
  NSAffineTransform *t = [NSAffineTransform transform];
  [t translateXBy: vr.origin.x yBy: vr.origin.y];
  [ring transformUsingAffineTransform: t];

  EauFocusOverlay *ov = eauOverlayForWindow(win);
  /* Only repaint the overlay where the ring actually lives.  Marking the whole
   * overlay dirty (the old setNeedsDisplay: YES) forced a full-window composite
   * on every call - and drawFocusFrame runs on every redraw of the focused
   * control, including each frame of the pulsing default button - which starved
   * the run loop and made dialogs feel sluggish.  Confine the dirty rect to the
   * old and new ring bounds so the rest of the window is never touched. */
  NSRect oldBounds = NSZeroRect;
  if ([ov ringPath] != nil)
    oldBounds = [[ov ringPath] bounds];
  NSRect newBounds = [ring bounds];
  /* Skip the rest when the ring is unchanged: the pulsing default button
   * redraws every animation frame, but its focus ring geometry is identical, so
   * there is nothing new to paint.  This keeps the per-frame cost near zero. */
  /* The overlay must still cover the whole content view: one attached while
   * the content view was not autoresizing its subviews (a sheet sliding out
   * starts one pixel high) would otherwise keep clipping the ring. */
  if ([ov ringPath] != nil && [ov focusedView] == view
      && NSEqualRects(oldBounds, newBounds)
      && NSEqualRects([ov frame], [cv bounds]))
    {
      return;
    }
  [ov setRingPath: ring];
  [ov setFocusedView: view];
  [ov setFrame: [cv bounds]];
  /* Attach synchronously, guarded to once, to the live content view so the
   * overlay is actually in the window's view tree (a deferred add left it
   * detached, with [self window] nil, so it never composited). */
  if ([ov superview] != cv)
    {
      [cv addSubview: ov];
    }
  /* Expand by the stroke width (4) plus the 2px margin so the outline is fully
   * covered, then dirty both old and new ring rects to clear the previous trace. */
  NSRect dirty = NSUnionRect(oldBounds, newBounds);
  dirty = NSInsetRect(dirty, -10, -10);
  [ov setNeedsDisplayInRect: dirty];
}

- (void) gbKeyboardFocusVisibilityChanged: (BOOL)visible inWindow: (NSWindow *)window
{
  eauKeyboardFocusVisible = visible;
  /* A mouse click drops keyboard navigation: clear the ring already painted,
   * because the control will not redraw on its own to remove it. */
  if (!visible)
    {
      eauHideFocusRing(window);
    }
}

- (NSSize) sizeForBorderType: (NSBorderType) aType
{
  switch (aType)
    {
      case NSLineBorder:
        return NSMakeSize(4, 4);
      case NSGrooveBorder:
      case NSBezelBorder:
        return NSMakeSize(1, 1);
      case NSNoBorder:
      default:
        return NSZeroSize;
    }
}

@end
