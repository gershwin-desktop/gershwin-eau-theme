/*
 * Copyright (c) 2026 Simon Peter
 * SPDX-License-Identifier: BSD-2-Clause
 */

/* ObjectTesting coverage for NSWindow+GBClickOrdering: a click into a
 * window behind, on a view that asks to delay window ordering, reaches the
 * view while the window stays where it is; the window comes forward and
 * becomes active when the button comes up, and stays behind when a drag
 * started.  Other views still bring their window forward on the press.  A
 * text view delays only a click into its selection.  Needs an X display;
 * run with -GSTheme GNUstep -GSAppKitUserBundles '()' so neither the theme
 * nor the installed behaviors load on top. */

#import "../GBClickOrdering.h"
#import "Testing.h"
#import <AppKit/AppKit.h>

static BOOL buttonDown = NO;
static int activationRequests = 0;

static BOOL fakeButtonDown(NSWindow *window)
{
  return buttonDown;
}

static void fakeRequestActivation(NSWindow *window)
{
  activationRequests++;
}

@interface OrderWindow : NSWindow
@property int orderedFront;
@end

@implementation OrderWindow
- (void)makeKeyAndOrderFront:(id)sender
{
  self.orderedFront++;
  [super makeKeyAndOrderFront:sender];
}
@end

/* A view that may start a drag, as an icon or a selection can. */
@interface DragSourceView : NSView
@property BOOL delays;
@property BOOL drags;
@property BOOL tracks;
@property int downs;
@property int ups;
@end

@implementation DragSourceView
- (BOOL)shouldDelayWindowOrderingForEvent:(NSEvent *)event
{
  return self.delays;
}

- (void)mouseDown:(NSEvent *)event
{
  self.downs++;
  if (self.drags)
    {
      /* What starting a drag does. */
      [NSApp preventWindowOrdering];
    }
  if (self.tracks)
    {
      /* A view that follows the mouse returns once the button is up. */
      buttonDown = NO;
    }
}

- (void)mouseUp:(NSEvent *)event
{
  self.ups++;
}
@end

static OrderWindow *makeWindow(CGFloat x)
{
  OrderWindow *w = [[OrderWindow alloc] initWithContentRect:NSMakeRect(x, 200, 300, 200)
                                                  styleMask:NSTitledWindowMask
                                                    backing:NSBackingStoreBuffered
                                                      defer:NO];
  [w setReleasedWhenClosed:NO];
  return w;
}

static void mouse(NSWindow *w, NSEventType type, NSPoint p)
{
  NSEvent *e = [NSEvent mouseEventWithType:type
                                  location:p
                             modifierFlags:0
                                 timestamp:0
                              windowNumber:[w windowNumber]
                                   context:nil
                               eventNumber:0
                                clickCount:1
                                  pressure:1.0];
  [w sendEvent:e];
}

/* Hands the events of the display to the application for a moment, or
 * until done says the state it waits for has come. */
static void runUntil(BOOL (^done)(void))
{
  NSDate *limit = [NSDate dateWithTimeIntervalSinceNow:0.5];
  while (!done() && [limit timeIntervalSinceNow] > 0)
    {
      NSEvent *e = [NSApp nextEventMatchingMask:NSAnyEventMask
                                      untilDate:[NSDate dateWithTimeIntervalSinceNow:0.05]
                                         inMode:NSDefaultRunLoopMode
                                        dequeue:YES];
      if (e != nil)
        {
          [NSApp sendEvent:e];
        }
    }
}

/* The window in front is key; the other one is behind.  The focus the
 * last case gave arrives from the display server first; what each case
 * needs is a window behind that is not key. */
static void bringForward(NSWindow *front, NSWindow *behind)
{
  runUntil(^BOOL{ return NO; });
  [front makeKeyAndOrderFront:nil];
  runUntil(^BOOL{ return [front isKeyWindow] && ![behind isKeyWindow]; });
  if ([behind isKeyWindow])
    {
      [behind resignKeyWindow];
    }
}

/* A window point inside character index of tv. */
static NSPoint pointOfCharacter(NSTextView *tv, NSUInteger index)
{
  NSLayoutManager *lm = [tv layoutManager];
  NSRange glyphs = [lm glyphRangeForCharacterRange:NSMakeRange(index, 1)
                              actualCharacterRange:NULL];
  NSRect r = [lm boundingRectForGlyphRange:glyphs inTextContainer:[tv textContainer]];
  NSPoint origin = [tv textContainerOrigin];
  NSPoint p = NSMakePoint(NSMidX(r) + origin.x, NSMidY(r) + origin.y);
  return [tv convertPoint:p toView:nil];
}

int main(void)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  [NSApplication sharedApplication];
  GBClickOrderingPrimaryButtonDown = fakeButtonDown;
  GBClickOrderingRequestActivation = fakeRequestActivation;

  OrderWindow *behind = makeWindow(100);
  OrderWindow *front = makeWindow(250);
  DragSourceView *source = [[[DragSourceView alloc]
      initWithFrame:NSMakeRect(0, 0, 300, 200)] autorelease];
  [behind setContentView:source];
  [behind orderFront:nil];
  bringForward(front, behind);
  [NSApp activateIgnoringOtherApps:YES];
  NSPoint inside = NSMakePoint(150, 100);

  PASS(GBWindowOrdersItselfOnClick(behind),
       "a document window is ordered by the application on a click");
  NSPanel *panel = [[[NSPanel alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100)
                                               styleMask:NSTitledWindowMask
                                                 backing:NSBackingStoreBuffered
                                                   defer:YES] autorelease];
  PASS(!GBWindowOrdersItselfOnClick(panel), "a panel is left to the window manager");
  NSWindow *bare = [[[NSWindow alloc] initWithContentRect:NSMakeRect(0, 0, 100, 100)
                                                styleMask:NSBorderlessWindowMask
                                                  backing:NSBackingStoreBuffered
                                                    defer:YES] autorelease];
  PASS(!GBWindowOrdersItselfOnClick(bare), "a window without a title bar is left to it too");

  /* A click that may become a drag, released without one. */
  source.delays = YES;
  behind.orderedFront = 0;
  activationRequests = 0;
  buttonDown = YES;
  mouse(behind, NSLeftMouseDown, inside);
  PASS(source.downs == 1, "the view behind gets the press");
  PASS(behind.orderedFront == 0 && activationRequests == 0 && ![behind isKeyWindow],
       "the window behind stays where it is while the button is down");
  PASS(GBClickOrderingDelayedWindow() == behind, "its ordering waits for the release");
  buttonDown = NO;
  mouse(behind, NSLeftMouseUp, inside);
  PASS(source.ups == 1, "the view gets the release");
  PASS(behind.orderedFront == 1 && activationRequests == 1,
       "the window comes forward and becomes active when the button comes up");
  PASS(GBClickOrderingDelayedWindow() == nil, "nothing waits any more");

  /* The same click turned into a drag. */
  bringForward(front, behind);
  source.drags = YES;
  behind.orderedFront = 0;
  activationRequests = 0;
  buttonDown = YES;
  mouse(behind, NSLeftMouseDown, inside);
  buttonDown = NO;
  mouse(behind, NSLeftMouseUp, inside);
  PASS(behind.orderedFront == 0 && activationRequests == 0 && ![behind isKeyWindow],
       "a window a drag started from stays behind");
  PASS(GBClickOrderingDelayedWindow() == nil, "and nothing waits after the drag");

  /* A view that follows the mouse sees the release itself. */
  bringForward(front, behind);
  source.drags = NO;
  source.tracks = YES;
  behind.orderedFront = 0;
  activationRequests = 0;
  buttonDown = YES;
  mouse(behind, NSLeftMouseDown, inside);
  PASS(behind.orderedFront == 1 && activationRequests == 1,
       "a window comes forward when the view it delayed for has tracked the release");

  /* A view that does not delay. */
  bringForward(front, behind);
  source.tracks = NO;
  source.delays = NO;
  behind.orderedFront = 0;
  activationRequests = 0;
  buttonDown = YES;
  mouse(behind, NSLeftMouseDown, inside);
  PASS(behind.orderedFront == 1 && activationRequests == 1,
       "any other click brings the window forward on the press");
  buttonDown = NO;
  mouse(behind, NSLeftMouseUp, inside);

  /* A click into the window that is active already. */
  [NSApp activateIgnoringOtherApps:YES];
  activationRequests = 0;
  behind.orderedFront = 0;
  mouse(behind, NSLeftMouseDown, inside);
  mouse(behind, NSLeftMouseUp, inside);
  PASS(behind.orderedFront == 0 && activationRequests == 0,
       "a click into the active window orders nothing");

  /* Text: the selection can be dragged, the rest cannot. */
  NSTextView *tv = [[[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)] autorelease];
  [behind setContentView:tv];
  [tv setString:@"hello world"];
  [tv setSelectedRange:NSMakeRange(6, 5)];
  NSEvent *inSelection = [NSEvent mouseEventWithType:NSLeftMouseDown
                                            location:pointOfCharacter(tv, 8)
                                       modifierFlags:0
                                           timestamp:0
                                        windowNumber:[behind windowNumber]
                                             context:nil
                                         eventNumber:0
                                          clickCount:1
                                            pressure:1.0];
  NSEvent *outside = [NSEvent mouseEventWithType:NSLeftMouseDown
                                        location:pointOfCharacter(tv, 1)
                                   modifierFlags:0
                                       timestamp:0
                                    windowNumber:[behind windowNumber]
                                         context:nil
                                     eventNumber:0
                                      clickCount:1
                                        pressure:1.0];
  PASS([tv shouldDelayWindowOrderingForEvent:inSelection],
       "a click into the selected text waits for the release");
  PASS(![tv shouldDelayWindowOrderingForEvent:outside],
       "a click beside the selection does not");
  [tv setSelectedRange:NSMakeRange(0, 0)];
  PASS(![tv shouldDelayWindowOrderingForEvent:inSelection],
       "nor does a click when nothing is selected");

  [behind close];
  [front close];
  [pool release];
  return 0;
}
