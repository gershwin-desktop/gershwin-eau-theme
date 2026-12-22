/*
 * Eau+Path.m
 * Eau Theme - breadcrumbs: how one segment of a path control looks
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "Eau.h"
#import "Eau+Path.h"
#import "AppearanceMetrics.h"

/* A system color ignores a new alpha until it is an RGB color of its own. */
static NSColor *EauPathColor(CGFloat opacity)
{
  return [EauSafeCalibratedRGB([NSColor controlTextColor]) colorWithAlphaComponent: opacity];
}

/* Takes characters out of the middle until the title fits, since the start
 * and the end of a name tell similar names apart best.
 * TODO: Upstream to GNUstep - string drawing should honor
 * NSLineBreakByTruncatingMiddle; it only clips. */
static NSString *EauPathShortenedTitle(NSString *title, CGFloat width, NSDictionary *attributes)
{
  NSUInteger length = [title length], fits = 0, tooMany = length;
  NSString *best = @"\u2026";

  if ([title sizeWithAttributes: attributes].width <= width)
    {
      return title;
    }
  while (tooMany - fits > 1)
    {
      NSUInteger keep = (fits + tooMany) / 2;
      /* Whole characters only: half of an accent or emoji is a wrong name. */
      NSUInteger head = [title rangeOfComposedCharacterSequenceAtIndex: (keep + 1) / 2].location;
      NSUInteger tail = NSMaxRange([title rangeOfComposedCharacterSequenceAtIndex: length - keep / 2 - 1]);
      NSString *candidate = [NSString stringWithFormat: @"%@\u2026%@",
        [title substringToIndex: head], [title substringFromIndex: tail]];

      if ([candidate sizeWithAttributes: attributes].width <= width)
        {
          fits = keep;
          best = candidate;
        }
      else
        {
          tooMany = keep;
        }
    }
  return best;
}

@implementation Eau (EauPath)

- (void) drawPathComponentCellWithFrame: (NSRect)frame
                                 inView: (NSPathControl *)control
                               withCell: (NSPathComponentCell *)cell
                        isLastComponent: (BOOL)last
{
  if ([control pathStyle] == NSPathStylePopUp)
    {
      [super drawPathComponentCellWithFrame: frame
                                     inView: control
                                   withCell: cell
                            isLastComponent: last];
      return;
    }
  if (NSIsEmptyRect(frame))
    {
      return;
    }

  BOOL enabled = [control isEnabled];
  NSColor *color = last ? [NSColor controlTextColor] : EauPathColor(METRICS_PATH_PARENT_OPACITY);
  CGFloat left = NSMinX(frame) + EauPathTitleOffset(cell);
  CGFloat right = NSMaxX(frame) - (last ? 0.0 : EauPathSeparatorWidth());
  NSDictionary *attributes;
  NSString *title;
  NSSize size;

  if ([cell image] != nil)
    {
      NSRect icon = NSMakeRect(NSMinX(frame), NSMidY(frame) - METRICS_PATH_ICON_SIDE / 2,
                               METRICS_PATH_ICON_SIDE, METRICS_PATH_ICON_SIDE);

      [[cell image] drawInRect: [control centerScanRect: icon]
                      fromRect: NSZeroRect
                     operation: NSCompositeSourceOver
                      fraction: enabled ? 1.0 : METRICS_PATH_DISABLED_ICON_FRACTION
                respectFlipped: YES
                         hints: nil];
    }

  attributes = @{
    NSFontAttributeName: METRICS_FONT_SYSTEM_REGULAR_11,
    NSForegroundColorAttributeName: enabled ? color : [NSColor disabledControlTextColor]
  };
  title = EauPathShortenedTitle(EauPathComponentTitle(cell), right - left, attributes);
  size = [title sizeWithAttributes: attributes];
  [title drawAtPoint: NSMakePoint(left, NSMidY(frame) - size.height / 2) withAttributes: attributes];

  if (!last)
    {
      CGFloat x = right + METRICS_SPACE_8;
      CGFloat half = METRICS_PATH_CHEVRON_HEIGHT / 2;
      NSBezierPath *chevron = [NSBezierPath bezierPath];

      [chevron moveToPoint: NSMakePoint(x, NSMidY(frame) - half)];
      [chevron lineToPoint: NSMakePoint(x + METRICS_PATH_CHEVRON_WIDTH, NSMidY(frame))];
      [chevron lineToPoint: NSMakePoint(x, NSMidY(frame) + half)];
      [chevron setLineWidth: METRICS_PATH_CHEVRON_STROKE];
      [EauPathColor(METRICS_PATH_CHEVRON_OPACITY) set];
      [chevron stroke];
    }
}

@end
