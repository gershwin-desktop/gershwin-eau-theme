/* NSWindow+GBClickOrdering.m - a window behind comes forward when the click ends
 *
 * A click into a window behind others normally brings it forward and makes
 * it active right away.  The view under the pointer may ask for that to
 * wait (-shouldDelayWindowOrderingForEvent:): the view then gets the click
 * while its window stays where it is, and the window comes forward and
 * becomes active only when the button comes up.  If a drag starts in the
 * meantime, the drag calls -[NSApplication preventWindowOrdering] and the
 * window stays behind for good.  That is how an item is dragged out of a
 * window behind into the one in front without the one behind covering it.
 *
 * The window manager raises and focuses a window on the press, before the
 * application sees it; a window ordered here carries
 * GBOrdersOnClickProperty so that the window manager leaves its content
 * clicks to the application.  Every other click on such a window is then
 * ordered here as well, on the press, as the window manager did.
 *
 * Copyright (c) 2026 Simon Peter
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>
#import <X11/Xlib.h>
#import <X11/Xatom.h>
#import "GBClickOrdering.h"
#import "GBRuntime.h"

NSString *const GBOrdersOnClickProperty = @"_GW_ORDERS_ON_CLICK";

static NSWindow *gbDelayedWindow = nil;
static BOOL gbOrderingPrevented = NO;

static BOOL GBXWindowOf(NSWindow *window, Display **dpy, Window *xwin)
{
  Class xgServer = NSClassFromString(@"XGServer");
  int num = (int)[window windowNumber];
  GSDisplayServer *srv;

  if (window == nil || num == 0 || xgServer == Nil)
    {
      return NO;
    }
  srv = GSServerForWindow(window);
  if (srv == nil || [srv isKindOfClass: xgServer] == NO)
    {
      return NO;
    }
  *dpy = (Display *)[srv serverDevice];
  *xwin = (Window)(uintptr_t)[srv windowDevice: num];
  return (*dpy != NULL && *xwin != 0);
}

static BOOL GBQueryPrimaryButtonDown(NSWindow *window)
{
  Display *dpy;
  Window xwin, root, child;
  int rx, ry, wx, wy;
  unsigned int mask = 0;

  if (!GBXWindowOf(window, &dpy, &xwin))
    {
      return NO;
    }
  if (!XQueryPointer(dpy, xwin, &root, &child, &rx, &ry, &wx, &wy, &mask))
    {
      return NO;
    }
  return (mask & Button1Mask) != 0;
}

static void GBSendActiveWindowRequest(NSWindow *window)
{
  Display *dpy;
  Window xwin;
  XEvent ev;

  if (!GBXWindowOf(window, &dpy, &xwin))
    {
      return;
    }
  memset(&ev, 0, sizeof(ev));
  ev.xclient.type = ClientMessage;
  ev.xclient.window = xwin;
  ev.xclient.message_type = XInternAtom(dpy, "_NET_ACTIVE_WINDOW", False);
  ev.xclient.format = 32;
  /* Source 1: a request from an application, on a click the user made. */
  ev.xclient.data.l[0] = 1;
  ev.xclient.data.l[1] = CurrentTime;
  XSendEvent(dpy, DefaultRootWindow(dpy), False,
             SubstructureRedirectMask | SubstructureNotifyMask, &ev);
  XFlush(dpy);
}

BOOL (*GBClickOrderingPrimaryButtonDown)(NSWindow *window) = GBQueryPrimaryButtonDown;
void (*GBClickOrderingRequestActivation)(NSWindow *window) = GBSendActiveWindowRequest;

BOOL GBWindowOrdersItselfOnClick(NSWindow *window)
{
  if (window == nil || [window isKindOfClass: [NSPanel class]])
    {
      return NO;
    }
  if ([window level] != NSNormalWindowLevel)
    {
      return NO;
    }
  if (([window styleMask] & NSTitledWindowMask) == 0)
    {
      return NO;
    }
  return [window canBecomeKeyWindow];
}

void GBClickOrderingMarkWindow(id server, int winNum)
{
  NSWindow *window = GSWindowWithNumber(winNum);
  Display *dpy;
  Window xwin;
  Atom property;

  if (window == nil || !GBXWindowOf(window, &dpy, &xwin))
    {
      return;
    }
  property = XInternAtom(dpy, [GBOrdersOnClickProperty UTF8String], False);
  if (GBWindowOrdersItselfOnClick(window))
    {
      long one = 1;
      XChangeProperty(dpy, xwin, property, XA_CARDINAL, 32, PropModeReplace,
                      (unsigned char *)&one, 1);
    }
  else
    {
      /* Its level or style changed since: the window manager orders it. */
      XDeleteProperty(dpy, xwin, property);
    }
}

NSWindow *GBClickOrderingDelayedWindow(void)
{
  return gbDelayedWindow;
}

/* The click that waited is over: the window comes forward and becomes
 * active, unless a drag kept it where it was. */
static void GBFinishDelayedOrdering(NSWindow *window)
{
  BOOL prevented = gbOrderingPrevented;

  gbDelayedWindow = nil;
  gbOrderingPrevented = NO;
  if (prevented || ![window isVisible])
    {
      return;
    }
  if (![NSApp isActive])
    {
      [NSApp activateIgnoringOtherApps: YES];
    }
  [window makeKeyAndOrderFront: window];
  GBClickOrderingRequestActivation(window);
}

@interface NSWindow (GBClickOrdering)
- (void) gb_clickOrderingSendEvent: (NSEvent *)event;
@end

@implementation NSWindow (GBClickOrdering)

+ (void) load
{
  GBSwizzleMethod(objc_getClass("NSWindow"), @selector(sendEvent:),
                  @selector(gb_clickOrderingSendEvent:));
}

- (void) gb_clickOrderingSendEvent: (NSEvent *)event
{
  NSEventType type = [event type];

  if (type == NSLeftMouseUp && gbDelayedWindow == self)
    {
      [self gb_clickOrderingSendEvent: event];
      GBFinishDelayedOrdering(self);
      return;
    }
  if (type != NSLeftMouseDown || !GBWindowOrdersItselfOnClick(self)
      || ([self isKeyWindow] && [NSApp isActive]))
    {
      [self gb_clickOrderingSendEvent: event];
      return;
    }

  NSView *frameView = [[self contentView] superview];
  NSView *view = [frameView hitTest: [event locationInWindow]];
  if (view != nil && [view shouldDelayWindowOrderingForEvent: event])
    {
      gbDelayedWindow = self;
      gbOrderingPrevented = NO;
      /* The view gets the press although its window is not key, as a
       * click into an active window would reach it, and the release is
       * sent to it as well. */
      _lastLeftMouseDownView = view;
      [view mouseDown: event];
      /* A view that tracks the mouse has seen the release already. */
      if (gbDelayedWindow == self && !GBClickOrderingPrimaryButtonDown(self))
        {
          GBFinishDelayedOrdering(self);
        }
      return;
    }

  /* Ordered on the press, as the window manager would have done. */
  [self gb_clickOrderingSendEvent: event];
  if ([self isVisible])
    {
      GBClickOrderingRequestActivation(self);
    }
}

@end

@interface NSApplication (GBClickOrdering)
- (void) gb_preventWindowOrdering;
@end

@implementation NSApplication (GBClickOrdering)

+ (void) load
{
  GBSwizzleMethod(objc_getClass("NSApplication"), @selector(preventWindowOrdering),
                  @selector(gb_preventWindowOrdering));
}

/* GNUstep leaves this empty; a drag started from a click that waited keeps
 * the window where it is. */
- (void) gb_preventWindowOrdering
{
  if (gbDelayedWindow != nil)
    {
      gbOrderingPrevented = YES;
    }
  [self gb_preventWindowOrdering];
}

@end

@interface NSTextView (GBClickOrdering)
@end

@implementation NSTextView (GBClickOrdering)

/* A single click into the selection may start dragging the selected text,
 * so its window waits for the end of the click. */
- (BOOL) shouldDelayWindowOrderingForEvent: (NSEvent *)event
{
  NSRange selection = [self selectedRange];
  NSLayoutManager *layout = [self layoutManager];
  NSTextContainer *container = [self textContainer];

  if (![self isSelectable] || selection.length == 0 || layout == nil
      || container == nil || [event clickCount] > 1
      || ([event modifierFlags] & NSShiftKeyMask) != 0)
    {
      return NO;
    }
  NSPoint point = [self convertPoint: [event locationInWindow] fromView: nil];
  NSPoint origin = [self textContainerOrigin];
  point.x -= origin.x;
  point.y -= origin.y;
  CGFloat fraction = 0;
  NSUInteger glyph = [layout glyphIndexForPoint: point
                                inTextContainer: container
                 fractionOfDistanceThroughGlyph: &fraction];
  if (glyph >= [layout numberOfGlyphs])
    {
      return NO;
    }
  NSRect glyphRect = [layout boundingRectForGlyphRange: NSMakeRange(glyph, 1)
                                       inTextContainer: container];
  if (!NSPointInRect(point, glyphRect))
    {
      return NO;
    }
  NSUInteger index = [layout characterIndexForGlyphAtIndex: glyph];
  return NSLocationInRange(index, selection);
}

@end
