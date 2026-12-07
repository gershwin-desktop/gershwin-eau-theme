/* Eau+Popover.m - Aqua look for popovers
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 *
 * Implements the optional hooks of Behaviors/GBThemeHooks+Popover.h; where a
 * popover goes, its arrow and when it closes live in GershwinBehaviors.bundle
 * (NSPopover+GB.m).
 */

#import <AppKit/AppKit.h>

#import "AppearanceMetrics.h"
#import "Behaviors/GBPopoverOutline.h"
#import "Behaviors/GBThemeHooks+Popover.h"
#import "Eau.h"

@implementation Eau (Popover)

- (NSSize)popoverArrowSize
{
  return NSMakeSize(METRICS_POPOVER_ARROW_WIDTH, METRICS_POPOVER_ARROW_HEIGHT);
}

- (CGFloat)popoverCornerRadius
{
  return METRICS_POPOVER_CORNER_RADIUS;
}

- (CGFloat)popoverContentInset
{
  return METRICS_POPOVER_CONTENT_INSET;
}

- (void)drawPopoverInRect:(NSRect)bounds
                     body:(NSRect)body
                arrowEdge:(NSRectEdge)arrowEdge
            arrowPosition:(CGFloat)arrowPosition
{
  NSSize arrow = [self popoverArrowSize];
  /* Half a pixel in, so the 1 pt rim lands on whole pixels and the arrow's tip stays inside the window. */
  NSRect inner = NSInsetRect(body, 0.5, 0.5);
  NSSize tip = NSMakeSize(arrow.width, arrow.height - 0.5);
  NSBezierPath *outline =
      GBPopoverOutlinePath(inner, arrowEdge, arrowPosition, tip, METRICS_POPOVER_CORNER_RADIUS);
  NSColor *surface = [NSColor windowBackgroundColor];

  /* The same surface as the window it belongs to, lit from above like every
   * Aqua panel: a touch lighter at the top. The arrow is part of the body. */
  NSGradient *fill = [[NSGradient alloc] initWithStartingColor:[surface highlightWithLevel:0.55]
                                                   endingColor:[surface highlightWithLevel:0.15]];
  [fill drawInBezierPath:outline angle:-90];

  /* A darker rim, as on a drawer, so the popover reads as lying on top. */
  [outline setLineWidth:1.0];
  [[surface shadowWithLevel:0.4] setStroke];
  [outline stroke];
}

@end
