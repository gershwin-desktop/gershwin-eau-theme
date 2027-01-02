/* t_SegmentMomentary.m - a momentary segmented control (Back and Forward)
 * is a pair of push buttons: once clicked, no segment stays drawn pressed,
 * although -selectedSegment still tells which one it was.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_SegmentMomentary -GSTheme $PWD/../Eau.theme
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <AppKit/AppKit.h>
#import "Testing.h"

static const NSInteger kSegmentWidth = 40;
static const NSInteger kHeight = 24;

/* Longer than a tagged small string: a file whose string literals all fit
 * into tagged pointers emits no constant string section, and the runtime's
 * section bounds then fail to link. */
static NSString * const kWindowTitle = @"A momentary segmented control";

/* Gray level, 0-255, at x, y counted from the top left of the control. */
static int grayAt(NSBitmapImageRep *rep, NSInteger x, NSInteger y)
{
  NSColor *c = [[rep colorAtX: x y: y]
    colorUsingColorSpaceName: NSCalibratedWhiteColorSpace];
  return (int)lround([c whiteComponent] * 255.0);
}

static NSBitmapImageRep *capture(NSSegmentedControl *control, NSInteger selected)
{
  NSBitmapImageRep *rep;

  if (selected >= 0)
    {
      [control setSelectedSegment: selected];
    }
  [control setNeedsDisplay: YES];
  [control display];
  rep = [control bitmapImageRepForCachingDisplayInRect: [control bounds]];
  [control cacheDisplayInRect: [control bounds] toBitmapImageRep: rep];
  return rep;
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  NSSegmentedControl *control;
  NSBitmapImageRep *none, *back, *forward;
  NSInteger width = 2 * kSegmentWidth;
  NSInteger mid = kHeight / 2;

  [NSApplication sharedApplication];

  START_SET("momentary segments")
  window = [[NSWindow alloc]
    initWithContentRect: NSMakeRect(100, 100, 200, 60)
              styleMask: NSBorderlessWindowMask
                backing: NSBackingStoreBuffered
                  defer: NO];
  [window setTitle: kWindowTitle];
  control = [[NSSegmentedControl alloc]
    initWithFrame: NSMakeRect(10, 10, width, kHeight)];
  [control setSegmentCount: 2];
  [control setLabel: @"A" forSegment: 0];
  [control setLabel: @"B" forSegment: 1];
  [control setWidth: kSegmentWidth forSegment: 0];
  [control setWidth: kSegmentWidth forSegment: 1];
  [[control cell] setTrackingMode: NSSegmentSwitchTrackingMomentary];
  [[window contentView] addSubview: control];
  [window orderFront: nil];
  none = capture(control, -1);
  back = capture(control, 0);
  forward = capture(control, 1);

  PASS([control selectedSegment] == 1, "the clicked segment is still reported");
  PASS(grayAt(back, 3, mid) == grayAt(none, 3, mid),
    "a clicked first segment does not stay pressed (%d, normal %d)",
    grayAt(back, 3, mid), grayAt(none, 3, mid));
  PASS(grayAt(forward, width - 4, mid) == grayAt(none, width - 4, mid),
    "a clicked last segment does not stay pressed (%d, normal %d)",
    grayAt(forward, width - 4, mid), grayAt(none, width - 4, mid));
  END_SET("momentary segments")

  [arp release];
  return 0;
}
