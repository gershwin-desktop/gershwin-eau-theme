/* GBPopoverOutline.h - the outline of a popover: rounded body and arrow
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 *
 * Header-only so a theme can draw the same outline the behavior bundle
 * shapes the window with, without linking against the bundle.
 */

#import <AppKit/AppKit.h>

/* One closed path around body with corners of radius and a triangular arrow
 * of arrow.width x arrow.height on the body's edge facing arrowEdge, its tip
 * at arrowPosition in the coordinates of the view body is in (an x for
 * NSMinYEdge and NSMaxYEdge, a y for the other two). */
static inline NSBezierPath *GBPopoverOutlinePath(NSRect body, NSRectEdge arrowEdge,
                                                 CGFloat arrowPosition, NSSize arrow,
                                                 CGFloat radius)
{
  NSBezierPath *p = [NSBezierPath bezierPath];
  CGFloat minX = NSMinX(body), maxX = NSMaxX(body), minY = NSMinY(body), maxY = NSMaxY(body);
  CGFloat half = arrow.width / 2;

  /* Counterclockwise from the bottom left corner; the arrow is inserted on
   * its edge as the path passes it. */
  [p moveToPoint:NSMakePoint(minX + radius, minY)];
  if (arrowEdge == NSMinYEdge) {
    [p lineToPoint:NSMakePoint(arrowPosition - half, minY)];
    [p lineToPoint:NSMakePoint(arrowPosition, minY - arrow.height)];
    [p lineToPoint:NSMakePoint(arrowPosition + half, minY)];
  }
  [p appendBezierPathWithArcFromPoint:NSMakePoint(maxX, minY)
                              toPoint:NSMakePoint(maxX, minY + radius)
                               radius:radius];
  if (arrowEdge == NSMaxXEdge) {
    [p lineToPoint:NSMakePoint(maxX, arrowPosition - half)];
    [p lineToPoint:NSMakePoint(maxX + arrow.height, arrowPosition)];
    [p lineToPoint:NSMakePoint(maxX, arrowPosition + half)];
  }
  [p appendBezierPathWithArcFromPoint:NSMakePoint(maxX, maxY)
                              toPoint:NSMakePoint(maxX - radius, maxY)
                               radius:radius];
  if (arrowEdge == NSMaxYEdge) {
    [p lineToPoint:NSMakePoint(arrowPosition + half, maxY)];
    [p lineToPoint:NSMakePoint(arrowPosition, maxY + arrow.height)];
    [p lineToPoint:NSMakePoint(arrowPosition - half, maxY)];
  }
  [p appendBezierPathWithArcFromPoint:NSMakePoint(minX, maxY)
                              toPoint:NSMakePoint(minX, maxY - radius)
                               radius:radius];
  if (arrowEdge == NSMinXEdge) {
    [p lineToPoint:NSMakePoint(minX, arrowPosition + half)];
    [p lineToPoint:NSMakePoint(minX - arrow.height, arrowPosition)];
    [p lineToPoint:NSMakePoint(minX, arrowPosition - half)];
  }
  [p appendBezierPathWithArcFromPoint:NSMakePoint(minX, minY)
                              toPoint:NSMakePoint(minX + radius, minY)
                               radius:radius];
  [p closePath];
  return p;
}
