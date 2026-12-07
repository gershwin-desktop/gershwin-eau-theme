/* t_GBPopoverGeometry.m - where a popover goes and where its arrow points.
 * Headless.
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <Foundation/Foundation.h>
#import "Testing.h"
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

  PASS(GBPopoverOppositeEdge(NSMinXEdge) == NSMaxXEdge && GBPopoverOppositeEdge(NSMaxYEdge) == NSMinYEdge,
       "%s: opposite edges", [kSuite UTF8String]);

  [arp release];
  return 0;
}
