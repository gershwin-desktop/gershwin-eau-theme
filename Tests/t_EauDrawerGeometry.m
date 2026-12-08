/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* Where the theme puts an NSDrawer's window and how it outlines it.
 * Headless: pure geometry. */

#import <Foundation/Foundation.h>
#import "Testing.h"
#import "EauDrawerGeometry.h"

/* libs-gui's content rect at a scale: origin in pixels, size in points. */
static NSRect pts(NSRect r, double scale)
{
  return NSMakeRect(NSMinX(r), NSMinY(r), NSWidth(r) / scale, NSHeight(r) / scale);
}

static BOOL near(double a, double b)
{
  return fabs(a - b) < 1e-9;
}

/* 16.16 fixed point, as _WM_SHAPE_PATH stores it. */
static int32_t fx(double v)
{
  return (int32_t)lround(v * 65536.0);
}

/* Is (fx, ox, fy, oy) one of the path's points? */
static BOOL hasPoint(NSData *path, double f1, double o1, double f2, double o2)
{
  const int32_t *v = [path bytes];
  NSUInteger n = [path length] / 4;
  NSUInteger i;
  for (i = 1; i + 3 < n; i++)
    {
      if (v[i] == fx(f1) && v[i + 1] == fx(o1) && v[i + 2] == fx(f2) && v[i + 3] == fx(o2))
        return YES;
    }
  return NO;
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  /* A parent with its content 22 below the frame's top (y up). */
  NSRect frame = NSMakeRect(200, 100, 600, 422);
  NSRect content = NSMakeRect(200, 100, 600, 400);
  NSSize size = NSMakeSize(160, 120);

  START_SET("frame")
    NSRect r = [EauDrawerGeometry frameForEdge: NSMaxXEdge parentFrame: frame
                                 parentContent: content contentSize: size
                                       leading: 0 trailing: 10 margin: 6];
    PASS(near(NSMinX(r), NSMaxX(frame)) && near(NSWidth(r), 160 + 12),
         "a right drawer is flush with the right edge, content plus two margins wide");
    PASS(near(NSMaxY(r), NSMaxY(content)) && near(NSMinY(r), NSMinY(content) + 10),
         "its top is the content's top less leading, its bottom the trailing offset up");

    NSRect l = [EauDrawerGeometry frameForEdge: NSMinXEdge parentFrame: frame
                                 parentContent: content contentSize: size
                                       leading: 5 trailing: 10 margin: 6];
    PASS(near(NSMaxX(l), NSMinX(frame)) && near(NSHeight(l), 400 - 15),
         "a left drawer ends at the left edge");

    NSRect b = [EauDrawerGeometry frameForEdge: NSMinYEdge parentFrame: frame
                                 parentContent: content contentSize: size
                                       leading: 10 trailing: 20 margin: 6];
    PASS(near(NSMaxY(b), NSMinY(frame)) && near(NSHeight(b), 120 + 12),
         "a bottom drawer hangs below the frame, content plus two margins high");
    PASS(near(NSMinX(b), NSMinX(content) + 10) && near(NSWidth(b), 600 - 30),
         "it spans the content's width less the offsets");

    NSRect t = [EauDrawerGeometry frameForEdge: NSMaxYEdge parentFrame: frame
                                 parentContent: content contentSize: size
                                       leading: 10 trailing: 20 margin: 6];
    PASS(near(NSMinY(t), NSMaxY(frame)), "a top drawer sits above the frame");

    NSRect tiny = [EauDrawerGeometry frameForEdge: NSMaxXEdge parentFrame: frame
                                    parentContent: content contentSize: size
                                          leading: 300 trailing: 300 margin: 6];
    PASS(NSHeight(tiny) >= 1, "offsets longer than the parent never make it vanish");
  END_SET("frame")

  START_SET("content and seam")
    NSRect c = [EauDrawerGeometry contentRectForBounds: NSMakeRect(0, 0, 172, 390) margin: 6];
    PASS(NSEqualRects(c, NSMakeRect(6, 6, 160, 378)), "the content is inset by the margin");
    PASS([EauDrawerGeometry seamEdgeForEdge: NSMaxXEdge] == NSMinXEdge
         && [EauDrawerGeometry seamEdgeForEdge: NSMinXEdge] == NSMaxXEdge
         && [EauDrawerGeometry seamEdgeForEdge: NSMinYEdge] == NSMaxYEdge
         && [EauDrawerGeometry seamEdgeForEdge: NSMaxYEdge] == NSMinYEdge,
         "the seam is the drawer's side facing the parent");
  END_SET("content and seam")

  START_SET("outline")
    NSData *right = [EauDrawerGeometry shapePathForEdge: NSMaxXEdge radius: 5];
    const int32_t *v = [right bytes];
    PASS([right length] > 8 && v[0] == 1, "a version 1 path");
    PASS(hasPoint(right, 0, 0, 0, 0) && hasPoint(right, 0, 0, 1, 0),
         "a right drawer keeps square corners at the parent (left) side");
    PASS(!hasPoint(right, 1, 0, 0, 0) && !hasPoint(right, 1, 0, 1, 0),
         "its outer corners are cut");
    PASS(hasPoint(right, 1, -5, 0, 0) && hasPoint(right, 1, 0, 0, 5),
         "and rounded with the radius at the top right");
    PASS(hasPoint(right, 1, 0, 1, -5) && hasPoint(right, 1, -5, 1, 0),
         "and at the bottom right");

    NSData *bottom = [EauDrawerGeometry shapePathForEdge: NSMinYEdge radius: 5];
    PASS(hasPoint(bottom, 0, 0, 0, 0) && hasPoint(bottom, 1, 0, 0, 0)
         && !hasPoint(bottom, 0, 0, 1, 0) && !hasPoint(bottom, 1, 0, 1, 0),
         "a bottom drawer is rounded at its lower corners (y down), square at the top");

    NSData *left = [EauDrawerGeometry shapePathForEdge: NSMinXEdge radius: 5];
    PASS(hasPoint(left, 1, 0, 0, 0) && !hasPoint(left, 0, 0, 0, 0),
         "a left drawer is rounded on its left");
  END_SET("outline")

  [arp release];
  /* Near the screen's edges and too wide, at scales 1.0 and 1.5. Frames are device pixels; the content
     size, offsets and margin points; libs-gui's content rect has its size in points. */
  {
    const CGFloat scales[2] = {1.0, 1.5};
    int k;
    for (k = 0; k < 2; k++)
      {
        CGFloat sc = scales[k];
        NSRect screen = NSMakeRect(0, 0, 1600 * sc, 1000 * sc);
        NSSize content = NSMakeSize(200, 300);
        NSRect parent = NSMakeRect(300 * sc, 200 * sc, 800 * sc, 500 * sc);
        NSRect inside = NSMakeRect(300 * sc, 200 * sc, 800 * sc, 478 * sc);
        NSRect r = [EauDrawerGeometry frameForEdge: NSMaxXEdge parentFrame: parent parentContent: pts(inside, sc)
                                       contentSize: content leading: 0 trailing: 0 margin: 6 scale: sc];
        PASS(near(NSWidth(r), 212 * sc) && near(NSMinX(r), NSMaxX(parent)),
             "scale %g: as thick as content and margins, in pixels: %g", sc, NSWidth(r));
        PASS(near(NSHeight(r), NSHeight(inside)) && near(NSMinY(r), NSMinY(inside)),
             "scale %g: as long as the content in pixels: %g", sc, NSHeight(r));
        NSPoint shift = NSMakePoint(99, 99);
        PASS([EauDrawerGeometry shift: &shift forDrawerFrame: r onEdge: NSMaxXEdge parentFrame: parent
                              visible: screen] && shift.x == 0 && shift.y == 0,
             "scale %g: room on the screen: the window stays", sc);

        /* Near the right edge: the window moves left just far enough. */
        NSRect nearRight = NSMakeRect(700 * sc, 200 * sc, 800 * sc, 500 * sc);
        NSRect nr = [EauDrawerGeometry frameForEdge: NSMaxXEdge parentFrame: nearRight parentContent: pts(nearRight, sc)
                                        contentSize: content leading: 0 trailing: 0 margin: 6 scale: sc];
        PASS([EauDrawerGeometry shift: &shift forDrawerFrame: nr onEdge: NSMaxXEdge parentFrame: nearRight
                              visible: screen]
             && near(shift.x, NSMaxX(screen) - NSMaxX(nr)) && shift.y == 0,
             "scale %g: near the right edge the window moves left by %g", sc, shift.x);

        /* Near the left edge with a drawer on the left: it moves right. */
        NSRect nearLeft = NSMakeRect(50 * sc, 200 * sc, 800 * sc, 500 * sc);
        NSRect nl = [EauDrawerGeometry frameForEdge: NSMinXEdge parentFrame: nearLeft parentContent: pts(nearLeft, sc)
                                        contentSize: content leading: 0 trailing: 0 margin: 6 scale: sc];
        PASS([EauDrawerGeometry shift: &shift forDrawerFrame: nl onEdge: NSMinXEdge parentFrame: nearLeft
                              visible: screen]
             && near(shift.x, NSMinX(screen) - NSMinX(nl)) && near(NSMinX(nearLeft) + shift.x - 212 * sc, 0),
             "scale %g: near the left edge the window moves right by %g", sc, shift.x);

        /* Too wide for the screen with the drawer: the window is not moved. */
        NSRect wide = NSMakeRect(50 * sc, 200 * sc, 1500 * sc, 500 * sc);
        NSRect wr = [EauDrawerGeometry frameForEdge: NSMaxXEdge parentFrame: wide parentContent: pts(wide, sc)
                                        contentSize: content leading: 0 trailing: 0 margin: 6 scale: sc];
        PASS(![EauDrawerGeometry shift: &shift forDrawerFrame: wr onEdge: NSMaxXEdge parentFrame: wide
                               visible: screen],
             "scale %g: a window too wide for its drawer is not moved", sc);
        /* No room even with the window moved: a floating panel beside the window, on the screen. */
        NSSize panel = NSMakeSize(212 * sc, 400 * sc);
        NSRect fr = [EauDrawerGeometry floatingFrameOfSize: panel besideParent: wide onEdge: NSMaxXEdge
                                                   visible: screen];
        PASS(NSContainsRect(screen, fr) && near(NSMaxX(fr), NSMaxX(screen)) && near(NSMaxY(fr), NSMaxY(wide))
             && near(NSWidth(fr), panel.width),
             "scale %g: the panel stays on the screen at the right, level with the window's top", sc);
        NSRect fl = [EauDrawerGeometry floatingFrameOfSize: panel besideParent: wide onEdge: NSMinXEdge
                                                   visible: screen];
        PASS(NSContainsRect(screen, fl) && near(NSMinX(fl), NSMinX(screen)), "scale %g: and at the left", sc);
        NSRect free = [EauDrawerGeometry floatingFrameOfSize: panel besideParent: parent onEdge: NSMaxXEdge
                                                     visible: screen];
        PASS(near(NSMinX(free), NSMaxX(parent)), "scale %g: beside the window where there is room", sc);
      }
  }

  return 0;
}
