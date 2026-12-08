/* GBPopoverGeometry.h - where an NSPopover goes and where its arrow points
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 *
 * Pure geometry, kept apart from the window so it can be tested without a
 * display.  All rects are in screen coordinates (y up).
 */

#import <Foundation/Foundation.h>

/* Room kept between a popover and the edge of the screen's visible frame. */
static const CGFloat GBPopoverScreenMargin = 4.0;

typedef struct {
  /* The popover window: body plus arrow. */
  NSRect frame;
  /* The side of the anchor the popover sits on (NSMaxYEdge: above it). The
   * arrow is on the opposite edge of the frame, pointing at the anchor. */
  NSRectEdge side;
  /* Where the arrow's tip is along that edge, from the frame's left (or
   * bottom, for NSMinXEdge and NSMaxXEdge). */
  CGFloat arrowPosition;
} GBPopoverPlacement;

/* anchor: the positioning rect on screen; body: the popover without arrow;
 * preferredSide: the side of the anchor wanted, in screen orientation;
 * visible: the screen's visible frame; arrow: its width along the edge and
 * its height away from it; radius: the body's corner radius, which the
 * arrow keeps clear of.
 *
 * The preferred side is used when the popover fits there, else the
 * opposite one, else either of the other two, else the preferred one
 * anyway.  Along the edge the popover is centered on the anchor and kept
 * on the screen; the arrow still points at the anchor's middle as far as
 * the body's corners allow. */
GBPopoverPlacement GBPopoverPlace(NSRect anchor, NSSize body, NSRectEdge preferredSide,
                                  NSRect visible, NSSize arrow, CGFloat radius);

/* As GBPopoverPlace, but along the edge the popover slides to stay inside
 * slide (as well as visible), the arrow still pointing at the anchor. */
GBPopoverPlacement GBPopoverPlaceIn(NSRect anchor, NSSize body, NSRectEdge preferredSide, NSRect visible,
                                    NSRect slide, NSSize arrow, CGFloat radius);

/* The same for a window at scale device pixels per point: screen rects
 * (anchor, visible) and the returned frame are device pixels, as GNUstep's
 * window frames are, while the content, inset, arrow and radius are points,
 * as views are.  The returned arrowPosition is in points, for the view.
 * window is the frame of the window the anchor is in: the popover slides
 * along its edge to stay inside it, as AppKit's does, or inside the
 * visible frame when the window is too small for it. */
GBPopoverPlacement GBPopoverPlaceScaled(NSRect anchor, NSSize content, CGFloat inset,
                                        NSRectEdge preferredSide, NSRect visible, NSRect window,
                                        NSSize arrow, CGFloat radius, CGFloat scale);

/* The edge opposite to edge. */
NSRectEdge GBPopoverOppositeEdge(NSRectEdge edge);

/* The body inside a placed frame of the given size: the frame less the
 * arrow on the edge that faces the anchor (opposite to side). */
NSRect GBPopoverBodyRect(NSSize frameSize, NSRectEdge side, NSSize arrow);
