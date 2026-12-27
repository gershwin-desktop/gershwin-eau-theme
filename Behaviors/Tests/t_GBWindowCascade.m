/*
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for NSWindowController+GB: a new window of a window
 * controller opens a title bar down and right of the frontmost window of the
 * same kind, wherever the user has moved that one, starts again at the top
 * left of the screen when it would leave it, steps only to the right when it
 * is too tall to go down, and keeps a frame the user saved for it.  Needs an X
 * display with a window manager running: which window is frontmost comes from
 * the stacking order the window manager publishes, and without it every new
 * window cascades from the first one.  Run with
 * -GSTheme GNUstep so the Eau theme bundle is not loaded on top. */

#import "Testing.h"
#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>

@interface Doc : NSWindowController
@end

@implementation Doc
@end

@interface Other : NSWindowController
@end

@implementation Other
@end

static NSWindow *makeWindow(NSString *autosaveName)
{
  NSWindow *w = [[NSWindow alloc] initWithContentRect:NSMakeRect(600, 100, 300, 200)
                                            styleMask:NSTitledWindowMask
                                              backing:NSBackingStoreBuffered
                                                defer:NO];

  if (autosaveName != nil) {
    [w setFrameAutosaveName:autosaveName];
  }
  return w;
}

static NSWindowController *openController(Class cls, NSString *autosaveName)
{
  NSWindowController *c = [[cls alloc] initWithWindow:makeWindow(autosaveName)];

  [c showWindow:nil];
  [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.2]];
  return c;
}

static NSPoint topLeft(NSWindowController *c)
{
  NSRect f = [[c window] frame];

  return NSMakePoint(NSMinX(f), NSMaxY(f));
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindowController *a;
  NSWindowController *b;
  NSWindowController *c;
  NSRect screen;
  CGFloat step;

  [NSApplication sharedApplication];
  step = [[GSTheme theme] titlebarHeight];
  screen = [[NSScreen mainScreen] visibleFrame];

  START_SET("a new window opens down and right of the frontmost one")
  a = openController([Doc class], nil);
  [[a window] setFrameTopLeftPoint:NSMakePoint(200, 700)];
  openController([Other class], nil);
  b = openController([Doc class], nil);
  PASS(NSEqualPoints(topLeft(b), NSMakePoint(200 + step, 700 - step)),
       "b opens a title bar below a, where the user put it (%.0f, %.0f)", topLeft(b).x,
       topLeft(b).y);
  c = openController([Doc class], nil);
  PASS(NSEqualPoints(topLeft(c), NSMakePoint(200 + 2 * step, 700 - 2 * step)),
       "c below b (%.0f, %.0f)", topLeft(c).x, topLeft(c).y);
  [[c window] setFrameTopLeftPoint:NSMakePoint(NSMaxX(screen) - 310, 300)];
  c = openController([Doc class], nil);
  PASS(NSEqualPoints(topLeft(c), NSMakePoint(NSMinX(screen), NSMaxY(screen))),
       "a window that would leave the screen starts at its top left (%.0f, %.0f)", topLeft(c).x,
       topLeft(c).y);
  END_SET("a new window opens down and right of the frontmost one")

  START_SET("a tall window steps to the right only")
  {
    NSWindow *tall = makeWindow(nil);

    [[c window] setFrame:NSMakeRect(300, NSMinY(screen), 300, NSHeight(screen)) display:NO];
    [tall setFrame:[[c window] frame] display:NO];
    [[c window] orderFront:nil];
    c = [[Doc alloc] initWithWindow:tall];
    PASS(NSEqualPoints(topLeft(c), NSMakePoint(300 + step, NSMaxY(screen))),
         "a window as tall as the screen opens beside the one before it (%.0f, %.0f)",
         topLeft(c).x, topLeft(c).y);
  }
  END_SET("a tall window steps to the right only")

  START_SET("a saved frame is kept")
  [[NSUserDefaults standardUserDefaults] setObject:@"50 60 300 200 0 0 1280 800 "
                                            forKey:@"NSWindow Frame GBCascadeSaved"];
  {
    NSWindow *saved = makeWindow(@"GBCascadeSaved");
    NSRect frame = [saved frame];

    c = [[Doc alloc] initWithWindow:saved];
    PASS(NSEqualRects([saved frame], frame), "the window stays where it was saved (%s)",
         [NSStringFromRect([saved frame]) UTF8String]);
  }
  [[NSUserDefaults standardUserDefaults] removeObjectForKey:@"NSWindow Frame GBCascadeSaved"];
  END_SET("a saved frame is kept")

  [arp release];
  return 0;
}
