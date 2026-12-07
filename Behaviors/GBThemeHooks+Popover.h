/* GBThemeHooks+Popover.h - optional theme hooks for NSPopover
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <GNUstepGUI/GSTheme.h>

/* Called through GBThemeIfResponds(): a theme implements only what it wants
 * to style.  Without them a popover is a plain white rounded panel with a
 * gray edge and an arrow (NSPopover+GB.m). */
@interface GSTheme (GBThemeHooksPopover)

/* The arrow (callout): its width along the edge and its height away from it. */
- (NSSize)popoverArrowSize;

/* Radius of the body's corners; the arrow never sits on them. */
- (CGFloat)popoverCornerRadius;

/* Room between the body's outline and the content view, on every side. */
- (CGFloat)popoverContentInset;

/* Draw the whole popover into its window's root view: the body with its
 * corners and the arrow.  bounds is that view's bounds; body is the part
 * without the arrow strip; the arrow sits on the body's edge facing
 * arrowEdge (NSMinYEdge: below the body, pointing down) with its tip at
 * arrowPosition along that edge, from the left or the bottom.  Whatever is
 * drawn with an alpha of more than about 60 % becomes the window's shape, so
 * draw the outline solid; the content is drawn on top afterwards. */
- (void)drawPopoverInRect:(NSRect)bounds
                     body:(NSRect)body
                arrowEdge:(NSRectEdge)arrowEdge
            arrowPosition:(CGFloat)arrowPosition;

@end
