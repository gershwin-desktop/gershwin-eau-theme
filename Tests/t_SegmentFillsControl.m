/* t_SegmentFillsControl.m - ObjectTesting coverage for the segments of a
 * segmented control that is wider than its segments, under the Eau theme.
 *
 * The rules proven here (behavioral spec, gershwin-eau-theme):
 *
 *  1. The last segment reaches the control's right edge, so a selected
 *     last segment's dark fill meets the border instead of leaving a light
 *     gap before it.
 *  2. Whichever end segment is selected, the control keeps its rounded
 *     corners: the dark fill stays inside the rounded outline.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_SegmentFillsControl -GSTheme $PWD/../Eau.theme
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <AppKit/AppKit.h>
#import "Testing.h"

static const NSInteger kSegmentWidth = 40;
static const NSInteger kSlack = 6;
static const NSInteger kHeight = 24;

/* Longer than a tagged small string: a file whose string literals all fit
 * into tagged pointers emits no constant string section, and the runtime's
 * section bounds then fail to link. */
static NSString * const kWindowTitle = @"Segments filling their control";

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

  [control setSelectedSegment: selected];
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
  NSBitmapImageRep *last, *first;
  NSInteger width = 2 * kSegmentWidth + kSlack;
  NSInteger mid = kHeight / 2;
  int background;

  [NSApplication sharedApplication];

  START_SET("segments fill their control")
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
  [[control cell] setTrackingMode: NSSegmentSwitchTrackingSelectOne];
  [[window contentView] addSubview: control];
  [window orderFront: nil];
  background = (int)lround([[[NSColor windowBackgroundColor]
    colorUsingColorSpaceName: NSCalibratedWhiteColorSpace] whiteComponent] * 255.0);

  last = capture(control, 1);
  first = capture(control, 0);

  PASS(grayAt(last, width - 3, mid) == grayAt(last, 2 * kSegmentWidth - 3, mid),
    "a selected last segment's fill reaches the border (%d, inside %d)",
    grayAt(last, width - 3, mid), grayAt(last, 2 * kSegmentWidth - 3, mid));
  PASS(grayAt(first, width - 3, mid) == grayAt(first, 2 * kSegmentWidth - 3, mid),
    "an unselected last segment's fill reaches the border too (%d, inside %d)",
    grayAt(first, width - 3, mid), grayAt(first, 2 * kSegmentWidth - 3, mid));
  PASS(grayAt(last, width - 1, 0) >= background - 8 && grayAt(last, width - 1, kHeight - 1) >= background - 8,
    "with the last segment selected the right corners stay round (%d, %d)",
    grayAt(last, width - 1, 0), grayAt(last, width - 1, kHeight - 1));
  PASS(grayAt(first, 0, 0) >= background - 8 && grayAt(first, 0, kHeight - 1) >= background - 8,
    "with the first segment selected the left corners stay round (%d, %d)",
    grayAt(first, 0, 0), grayAt(first, 0, kHeight - 1));
  END_SET("segments fill their control")

  [arp release];
  return 0;
}
