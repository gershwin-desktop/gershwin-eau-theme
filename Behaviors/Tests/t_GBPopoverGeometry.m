/* t_GBPopoverGeometry.m - where a popover goes and where its arrow points.
 * Headless.
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
#include <math.h>
#include "../GBPopoverGeometry.m"

static const NSRect kScreen = {{0, 0}, {1000, 800}};
static const NSSize kArrow = {18, 9};
static const CGFloat kRadius = 6;
/* One literal longer than a small object, so the constant string section exists and the tool links. */
static NSString *const kSuite = @"popover geometry";

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSSize body = NSMakeSize(200, 100);

  /* Room on the preferred side: above the anchor, centered, arrow down to its middle. */
  {
    NSRect anchor = NSMakeRect(400, 300, 40, 20);
    GBPopoverPlacement p = GBPopoverPlace(anchor, body, NSMaxYEdge, kScreen, kArrow, kRadius);
    PASS(p.side == NSMaxYEdge, "above when there is room above");
    PASS(NSMinY(p.frame) == NSMaxY(anchor), "the arrow tip touches the anchor's top");
    PASS(NSHeight(p.frame) == 100 + 9 && NSWidth(p.frame) == 200, "frame is body plus arrow");
    PASS(NSMidX(p.frame) == NSMidX(anchor), "centered on the anchor");
    PASS(p.arrowPosition == 100, "arrow at the middle: %g", p.arrowPosition);
    NSRect b = GBPopoverBodyRect(p.frame.size, p.side, kArrow);
    PASS(NSEqualRects(b, NSMakeRect(0, 9, 200, 100)), "body above the arrow strip");
  }

  /* No room above: below, the arrow on top pointing up. */
  {
    NSRect anchor = NSMakeRect(400, 720, 40, 20);
    GBPopoverPlacement p = GBPopoverPlace(anchor, body, NSMaxYEdge, kScreen, kArrow, kRadius);
    PASS(p.side == NSMinYEdge, "flips below the anchor near the top of the screen");
    PASS(NSMaxY(p.frame) == NSMinY(anchor), "hangs from the anchor's bottom");
    NSRect b = GBPopoverBodyRect(p.frame.size, p.side, kArrow);
    PASS(NSEqualRects(b, NSMakeRect(0, 0, 200, 100)), "body below the arrow strip");
  }

  /* Near the left edge: kept on screen, the arrow still at the anchor. */
  {
    NSRect anchor = NSMakeRect(10, 300, 40, 20);
    GBPopoverPlacement p = GBPopoverPlace(anchor, body, NSMaxYEdge, kScreen, kArrow, kRadius);
    PASS(NSMinX(p.frame) == GBPopoverScreenMargin, "kept a margin inside the screen: %g", NSMinX(p.frame));
    PASS(p.arrowPosition == NSMidX(anchor) - NSMinX(p.frame), "arrow follows the anchor: %g",
         p.arrowPosition);
  }

  /* Anchor at the very edge: the arrow stops clear of the corner. */
  {
    NSRect anchor = NSMakeRect(0, 300, 4, 20);
    GBPopoverPlacement p = GBPopoverPlace(anchor, body, NSMaxYEdge, kScreen, kArrow, kRadius);
    PASS(p.arrowPosition == kRadius + kArrow.width / 2, "arrow clear of the corner: %g", p.arrowPosition);
  }

  /* Sideways: to the right of the anchor, the arrow on the left measured along y. */
  {
    NSRect anchor = NSMakeRect(400, 300, 40, 20);
    GBPopoverPlacement p = GBPopoverPlace(anchor, body, NSMaxXEdge, kScreen, kArrow, kRadius);
    PASS(p.side == NSMaxXEdge && NSMinX(p.frame) == NSMaxX(anchor), "right of the anchor");
    PASS(NSWidth(p.frame) == 200 + 9 && NSHeight(p.frame) == 100, "arrow adds to the width");
    PASS(NSMidY(p.frame) == NSMidY(anchor) && p.arrowPosition == 50, "arrow at the anchor's middle");
    NSRect b = GBPopoverBodyRect(p.frame.size, p.side, kArrow);
    PASS(NSEqualRects(b, NSMakeRect(9, 0, 200, 100)), "body right of the arrow strip");
  }

  /* Neither above nor below fits: beside it. */
  {
    NSSize tall = NSMakeSize(200, 500);
    NSRect anchor = NSMakeRect(400, 380, 40, 20);
    GBPopoverPlacement p = GBPopoverPlace(anchor, tall, NSMaxYEdge, kScreen, kArrow, kRadius);
    PASS(p.side == NSMaxXEdge || p.side == NSMinXEdge, "beside the anchor when it fits neither above nor below");
    PASS(NSContainsRect(kScreen, p.frame), "and on the screen");
  }

  /* Fits nowhere: the preferred side, still on the screen along the edge. */
  {
    NSSize huge = NSMakeSize(990, 790);
    NSRect anchor = NSMakeRect(400, 380, 40, 20);
    GBPopoverPlacement p = GBPopoverPlace(anchor, huge, NSMaxYEdge, kScreen, kArrow, kRadius);
    PASS(p.side == NSMaxYEdge, "the preferred side when nothing fits");
  }

  /* Scaled: the frame in device pixels holds the content in points times the scale; the arrow position
     comes back in points. At 1.5 the popover was cut short when this mixed the units. */
  {
    const CGFloat scales[3] = {1.0, 1.25, 1.5};
    int i;
    for (i = 0; i < 3; i++) {
      CGFloat sc = scales[i];
      NSRect anchor = NSMakeRect(400 * sc, 300 * sc, 40 * sc, 20 * sc);
      NSRect screen = NSMakeRect(0, 0, 1000 * sc, 800 * sc);
      GBPopoverPlacement p = GBPopoverPlaceScaled(anchor, NSMakeSize(220, 70), 6, NSMaxYEdge, screen,
                                                  screen, kArrow, kRadius, sc);
      PASS(p.side == NSMaxYEdge, "scale %g: above", sc);
      PASS(fabs(NSWidth(p.frame) - 232 * sc) < 0.01 && fabs(NSHeight(p.frame) - (82 + 9) * sc) < 0.01,
           "scale %g: frame %gx%g holds content and arrow in pixels", sc, NSWidth(p.frame), NSHeight(p.frame));
      PASS(fabs(p.arrowPosition - 116) < 0.01, "scale %g: arrow at %g points, the middle", sc, p.arrowPosition);
      PASS(fabs(NSMinY(p.frame) - NSMaxY(anchor)) < 0.01, "scale %g: tip on the anchor", sc);
    }
  }

  /* Near the window's edge it slides along the chosen edge to stay inside the window; the arrow moves
     within it to keep pointing at the anchor (window 853x511, button 60..88 x 20..36, content 300x400). */
  {
    const CGFloat scales[2] = {1.0, 1.5};
    int i;
    for (i = 0; i < 2; i++) {
      CGFloat sc = scales[i];
      NSRect screen = NSMakeRect(0, 0, 1600 * sc, 1000 * sc);
      NSRect window = NSMakeRect(100 * sc, 100 * sc, 853 * sc, 511 * sc);
      NSRect anchor = NSMakeRect(160 * sc, 120 * sc, 28 * sc, 16 * sc);
      GBPopoverPlacement p = GBPopoverPlaceScaled(anchor, NSMakeSize(300, 400), 6, NSMaxYEdge, screen, window,
                                                  kArrow, kRadius, sc);
      PASS(p.side == NSMaxYEdge, "scale %g: keeps the chosen edge", sc);
      PASS(NSMinX(p.frame) >= NSMinX(window) && NSMaxX(p.frame) <= NSMaxX(window),
           "scale %g: inside the window along the edge: %g..%g", sc, NSMinX(p.frame), NSMaxX(p.frame));
      PASS(fabs(NSMinX(p.frame) + p.arrowPosition * sc - NSMidX(anchor)) < 0.01,
           "scale %g: arrow tip at the anchor's middle", sc);
    }
    /* A window narrower than the popover: the screen keeps it, not the window. */
    NSRect narrow = NSMakeRect(100, 100, 200, 511);
    GBPopoverPlacement p = GBPopoverPlaceScaled(NSMakeRect(160, 120, 28, 16), NSMakeSize(300, 400), 6,
                                                NSMaxYEdge, kScreen, narrow, kArrow, kRadius, 1);
    PASS(NSMinX(p.frame) >= NSMinX(kScreen) && fabs(NSMinX(p.frame) + p.arrowPosition - 174) < 0.01,
         "a window smaller than the popover: on the screen, arrow at the anchor");
  }

  PASS(GBPopoverOppositeEdge(NSMinXEdge) == NSMaxXEdge && GBPopoverOppositeEdge(NSMaxYEdge) == NSMinYEdge,
       "%s: opposite edges", [kSuite UTF8String]);

  [arp release];
  return 0;
}
