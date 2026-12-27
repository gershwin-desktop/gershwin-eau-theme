/*
 * NSWindowController+GB.m
 *
 * A window controller's new window opens one title bar down and right of the
 * frontmost window of the same kind, wherever the user has moved that one, as
 * new documents do in the classic desktop; the first window opens where the
 * app put it.  A window that would leave the screen at the right starts again
 * at its top left; one too tall to go down keeps to the top and steps only to
 * the right, or it would cover the window it cascades from.  libs-gui cascades
 * from a point it keeps for the whole process: it ignores where the windows
 * are now, steps on for windows of every kind, and moves a window off the
 * frame the user saved for it.
 *
 * TODO: Upstream to GNUstep - -[NSWindowController _windowDidLoad] should
 * cascade from the frontmost window of the same kind and leave windows with a
 * saved frame alone.
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "GBRuntime.h"
#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>

/* libs-gui's step after a controller's window is set or loaded, which
 * cascades it. */
@interface NSWindowController (GBLoad)
- (void)_windowDidLoad;
@end

@interface NSWindowController (GB)
- (void)gb_cascadeWindowDidLoad;
@end

static BOOL GBHasSavedFrame(NSWindow *window)
{
  NSString *name = [window frameAutosaveName];

  return [name length] > 0 &&
         [[NSUserDefaults standardUserDefaults]
             objectForKey:[@"NSWindow Frame " stringByAppendingString:name]] != nil;
}

/* The frontmost window the user can see whose controller is of kind. */
static NSWindow *GBFrontmostWindowOfKind(Class kind, NSWindow *except)
{
  NSWindow *window;

  for (window in [NSApp orderedWindows]) {
    if (window != except && [window isVisible] && [window isMiniaturized] == NO &&
        [[window windowController] isKindOfClass:kind]) {
      return window;
    }
  }
  return nil;
}

static void GBCascade(NSWindow *window, Class kind)
{
  NSWindow *front = GBFrontmostWindowOfKind(kind, window);
  NSRect screen;
  NSPoint topLeft;
  /* One title bar, as libs-gui's own cascade steps. */
  CGFloat step = [[GSTheme theme] titlebarHeight];

  if (front == nil || GBHasSavedFrame(window)) {
    return;
  }
  topLeft = NSMakePoint(NSMinX([front frame]) + step, NSMaxY([front frame]) - step);
  screen = [[front screen] visibleFrame];
  if (NSIsEmptyRect(screen) == NO) {
    if (topLeft.x + NSWidth([window frame]) > NSMaxX(screen)) {
      topLeft = NSMakePoint(NSMinX(screen), NSMaxY(screen));
    }
    else if (topLeft.y - NSHeight([window frame]) < NSMinY(screen)) {
      topLeft.y = NSMaxY(screen);
    }
  }
  [window setFrameTopLeftPoint:topLeft];
}

@implementation NSWindowController (GB)

+ (void)load
{
  GBSwizzleMethod(objc_getClass("NSWindowController"), @selector(_windowDidLoad),
                  @selector(gb_cascadeWindowDidLoad));
}

- (void)gb_cascadeWindowDidLoad
{
  BOOL cascades = [self shouldCascadeWindows];

  if (cascades == NO) {
    [self gb_cascadeWindowDidLoad];
    return;
  }
  /* -window does not load anything here: the window is already set. */
  GBCascade([self window], [self class]);
  [self setShouldCascadeWindows:NO];
  @try {
    [self gb_cascadeWindowDidLoad];
  }
  @finally {
    [self setShouldCascadeWindows:YES];
  }
}

@end
