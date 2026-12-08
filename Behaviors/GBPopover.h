/* GBPopover.h - what the rest of the bundle needs to know about popovers
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <AppKit/AppKit.h>

/* The window of a shown NSPopover (NSPopover+GB.m). */
BOOL GBIsPopoverWindow(NSWindow *window);

/* The popover's outline, body and arrow, in the window manager's
 * _WM_SHAPE_PATH format (int32 items, version 1, pixels of the window, y
 * down); nil for any other window. */
NSData *GBPopoverShapePathOfWindow(NSWindow *window);

/* The same outline for a window of size (points) whose arrow sits on the edge facing
 * side's anchor at arrowPosition (GBPopoverGeometry.h), at scale pixels per
 * point. */
NSData *GBPopoverShapePath(NSSize size, NSRectEdge side, CGFloat arrowPosition, CGFloat scale);

/* Writes path as the window's _WM_SHAPE_PATH (GSDisplayServer+GB.m), before
 * a popover whose arrow moved is given its new frame: the window manager
 * reads the outline again with the configure request. */
void GBSetShapePathOfWindow(NSWindow *window, NSData *path);
