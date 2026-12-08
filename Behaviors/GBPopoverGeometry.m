/* GBPopoverGeometry.m - where an NSPopover goes and where its arrow points
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "GBPopoverGeometry.h"

NSRectEdge GBPopoverOppositeEdge(NSRectEdge edge)
{
  switch (edge) {
  case NSMinXEdge: return NSMaxXEdge;
  case NSMaxXEdge: return NSMinXEdge;
  case NSMinYEdge: return NSMaxYEdge;
  default: return NSMinYEdge;
  }
}

static BOOL GBPopoverVertical(NSRectEdge side)
{
  return side == NSMinYEdge || side == NSMaxYEdge;
}

NSRect GBPopoverBodyRect(NSSize frameSize, NSRectEdge side, NSSize arrow)
{
  NSRect body = NSMakeRect(0, 0, frameSize.width, frameSize.height);
  NSRect strip;
  /* The arrow strip is on the frame's edge that faces the anchor. */
  NSDivideRect(body, &strip, &body, arrow.height, GBPopoverOppositeEdge(side));
  return body;
}

/* Room between the anchor and the visible frame's edge on that side. */
static CGFloat GBPopoverRoom(NSRect anchor, NSRect visible, NSRectEdge side)
{
  switch (side) {
  case NSMinXEdge: return NSMinX(anchor) - NSMinX(visible) - GBPopoverScreenMargin;
  case NSMaxXEdge: return NSMaxX(visible) - NSMaxX(anchor) - GBPopoverScreenMargin;
  case NSMinYEdge: return NSMinY(anchor) - NSMinY(visible) - GBPopoverScreenMargin;
  default: return NSMaxY(visible) - NSMaxY(anchor) - GBPopoverScreenMargin;
  }
}

static CGFloat GBPopoverClamp(CGFloat v, CGFloat lo, CGFloat hi)
{
  /* A popover wider than the screen starts at the low end rather than off it. */
  return v > hi ? MAX(hi, lo) : (v < lo ? lo : v);
}

GBPopoverPlacement GBPopoverPlaceIn(NSRect anchor, NSSize body, NSRectEdge preferredSide, NSRect visible,
                                    NSRect slide, NSSize arrow, CGFloat radius)
{
  /* Along the edge it stays inside both. */
  NSRect along = NSIntersectionRect(visible, slide);
  if (NSIsEmptyRect(along)) {
    along = visible;
  }
  NSRectEdge opposite = GBPopoverOppositeEdge(preferredSide);
  NSRectEdge across = GBPopoverVertical(preferredSide) ? NSMaxXEdge : NSMaxYEdge;
  NSRectEdge order[4] = {preferredSide, opposite, across, GBPopoverOppositeEdge(across)};
  NSRectEdge side = preferredSide;
  int i;

  for (i = 0; i < 4; i++) {
    CGFloat depth = (GBPopoverVertical(order[i]) ? body.height : body.width) + arrow.height;
    CGFloat length = GBPopoverVertical(order[i]) ? body.width : body.height;
    CGFloat span = GBPopoverVertical(order[i]) ? NSWidth(visible) : NSHeight(visible);
    if (GBPopoverRoom(anchor, visible, order[i]) >= depth
        && span - 2 * GBPopoverScreenMargin >= length) {
      side = order[i];
      break;
    }
  }

  GBPopoverPlacement p;
  p.side = side;
  if (GBPopoverVertical(side)) {
    CGFloat w = body.width, h = body.height + arrow.height;
    CGFloat x = GBPopoverClamp(NSMidX(anchor) - w / 2, NSMinX(along) + GBPopoverScreenMargin,
                               NSMaxX(along) - GBPopoverScreenMargin - w);
    CGFloat y = side == NSMaxYEdge ? NSMaxY(anchor) : NSMinY(anchor) - h;
    p.frame = NSMakeRect(x, y, w, h);
    p.arrowPosition = NSMidX(anchor) - x;
  } else {
    CGFloat w = body.width + arrow.height, h = body.height;
    CGFloat y = GBPopoverClamp(NSMidY(anchor) - h / 2, NSMinY(along) + GBPopoverScreenMargin,
                               NSMaxY(along) - GBPopoverScreenMargin - h);
    CGFloat x = side == NSMaxXEdge ? NSMaxX(anchor) : NSMinX(anchor) - w;
    p.frame = NSMakeRect(x, y, w, h);
    p.arrowPosition = NSMidY(anchor) - y;
  }
  /* The arrow's base stays on the straight part of the edge, clear of the rounded corners. */
  CGFloat length = GBPopoverVertical(side) ? NSWidth(p.frame) : NSHeight(p.frame);
  p.arrowPosition = GBPopoverClamp(p.arrowPosition, radius + arrow.width / 2,
                                   length - radius - arrow.width / 2);
  return p;
}

GBPopoverPlacement GBPopoverPlace(NSRect anchor, NSSize body, NSRectEdge preferredSide,
                                  NSRect visible, NSSize arrow, CGFloat radius)
{
  return GBPopoverPlaceIn(anchor, body, preferredSide, visible, visible, arrow, radius);
}

GBPopoverPlacement GBPopoverPlaceScaled(NSRect anchor, NSSize content, CGFloat inset,
                                        NSRectEdge preferredSide, NSRect visible, NSRect window,
                                        NSSize arrow, CGFloat radius, CGFloat scale)
{
  NSSize body = NSMakeSize((content.width + 2 * inset) * scale, (content.height + 2 * inset) * scale);
  NSSize a = NSMakeSize(arrow.width * scale, arrow.height * scale);
  /* The side is decided against the screen first; then the popover slides along that edge to stay inside
     its window, unless the window is too small for it along that edge. */
  GBPopoverPlacement first = GBPopoverPlaceIn(anchor, body, preferredSide, visible, visible, a, radius * scale);
  BOOL vertical = first.side == NSMinYEdge || first.side == NSMaxYEdge;
  CGFloat length = vertical ? NSWidth(first.frame) : NSHeight(first.frame);
  CGFloat room = (vertical ? NSWidth(window) : NSHeight(window)) - 2 * GBPopoverScreenMargin;
  GBPopoverPlacement p = length <= room
      ? GBPopoverPlaceIn(anchor, body, first.side, visible, window, a, radius * scale)
      : first;
  p.arrowPosition /= scale;
  return p;
}
