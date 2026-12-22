/*
 * NSPathCell+Eau.m
 * Eau Theme - breadcrumbs: how the segments of a path control share the row
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

#import "Eau.h"
#import "Eau+Path.h"
#import "AppearanceMetrics.h"

#import <objc/runtime.h>

/* GNUstep gives every component the same width and has no theme hook for the
 * layout, so the cell's two geometry methods are wrapped here; the drawing
 * itself uses the GSTheme hook (Eau+Path.m).
 *
 * There is no right-to-left variant: GNUstep's NSCell and NSView always
 * answer left to right and ignore the setter. */

NSString *EauPathComponentTitle(NSPathComponentCell *cell)
{
  NSString *title = [cell stringValue];

  if ([title length] == 0)
    {
      title = [[[cell URL] path] lastPathComponent];
    }
  return title ? title : @"";
}

CGFloat EauPathTitleOffset(NSPathComponentCell *cell)
{
  return [cell image] ? METRICS_PATH_ICON_SIDE + METRICS_SPACE_8 : 0.0;
}

CGFloat EauPathSeparatorWidth(void)
{
  return METRICS_SPACE_8 + METRICS_PATH_CHEVRON_WIDTH + METRICS_SPACE_8;
}

/* Takes "excess" away from the titles in range, always from the widest, so
 * that short names stay whole as long as possible.  Returns what the titles
 * could not give. */
static CGFloat EauShortenTitles(CGFloat *titles, NSRange range, CGFloat excess)
{
  while (excess > 0.0)
    {
      CGFloat widest = 0.0, next = METRICS_PATH_MIN_TITLE_WIDTH, level;
      NSUInteger count = 0, i;

      for (i = range.location; i < NSMaxRange(range); i++)
        {
          widest = MAX(widest, titles[i]);
        }
      if (widest <= METRICS_PATH_MIN_TITLE_WIDTH)
        {
          break;
        }
      for (i = range.location; i < NSMaxRange(range); i++)
        {
          if (titles[i] == widest)
            {
              count++;
            }
          else
            {
              next = MAX(next, titles[i]);
            }
        }
      /* Whole points, as the full widths are, so names stay crisp. */
      level = MAX(next, floor(widest - excess / count));
      for (i = range.location; i < NSMaxRange(range); i++)
        {
          if (titles[i] == widest)
            {
              titles[i] = level;
            }
        }
      excess -= (widest - level) * count;
    }
  return excess;
}

/* Fills in one rect per cell; an empty one means there is no room for it. */
static void EauLayoutPath(NSArray *cells, NSRect frame, NSRect *rects)
{
  NSUInteger count = [cells count], first = 0, i;
  NSDictionary *attributes = @{ NSFontAttributeName: METRICS_FONT_SYSTEM_REGULAR_11 };
  CGFloat titles[count], fixed[count];
  CGFloat excess = -NSWidth(frame), x = NSMinX(frame);

  for (i = 0; i < count; i++)
    {
      NSPathComponentCell *cell = [cells objectAtIndex: i];

      titles[i] = ceil([EauPathComponentTitle(cell) sizeWithAttributes: attributes].width);
      fixed[i] = EauPathTitleOffset(cell) + (i + 1 < count ? EauPathSeparatorWidth() : 0.0);
      excess += titles[i] + fixed[i];
    }

  /* The folders in the middle tell the least about where the path starts and
   * where it ends, so they are shortened first, the outermost one next. */
  if (count > 2)
    {
      excess = EauShortenTitles(titles, NSMakeRange(1, count - 2), excess);
    }
  if (count > 1)
    {
      excess = EauShortenTitles(titles, NSMakeRange(0, 1), excess);
    }
  while (excess > 0.0 && first + 1 < count)
    {
      excess -= titles[first] + fixed[first];
      rects[first++] = NSZeroRect;
    }

  for (i = first; i < count; i++)
    {
      CGFloat width = MIN(titles[i] + fixed[i], NSMaxX(frame) - x);

      rects[i] = NSMakeRect(x, NSMinY(frame), MAX(width, 0.0), NSHeight(frame));
      x += width;
    }
}

static void EauExchange(Class cls, SEL original, SEL replacement)
{
  method_exchangeImplementations(class_getInstanceMethod(cls, original),
                                 class_getInstanceMethod(cls, replacement));
}

@interface NSPathCell (Eau)
- (NSRect) eau_rectOfPathComponentCell: (NSPathComponentCell *)cell
                             withFrame: (NSRect)frame
                                inView: (NSView *)view;
- (NSPathComponentCell *) eau_pathComponentCellAtPoint: (NSPoint)point
                                             withFrame: (NSRect)frame
                                                inView: (NSView *)view;
@end

@implementation NSPathCell (Eau)

+ (void) load
{
  Class cls = objc_getClass("NSPathCell");

  EauExchange(cls, @selector(rectOfPathComponentCell:withFrame:inView:),
              @selector(eau_rectOfPathComponentCell:withFrame:inView:));
  EauExchange(cls, @selector(pathComponentCellAtPoint:withFrame:inView:),
              @selector(eau_pathComponentCellAtPoint:withFrame:inView:));
}

- (NSRect) eau_rectOfPathComponentCell: (NSPathComponentCell *)cell
                             withFrame: (NSRect)frame
                                inView: (NSView *)view
{
  NSArray *cells = [self pathComponentCells];
  NSUInteger index;

  if (!EauThemeIsActive() || [self pathStyle] == NSPathStylePopUp)
    {
      return [self eau_rectOfPathComponentCell: cell withFrame: frame inView: view];
    }

  index = cells ? [cells indexOfObjectIdenticalTo: cell] : NSNotFound;
  if (index == NSNotFound)
    {
      return NSZeroRect;
    }

  NSRect rects[[cells count]];

  EauLayoutPath(cells, frame, rects);
  return rects[index];
}

- (NSPathComponentCell *) eau_pathComponentCellAtPoint: (NSPoint)point
                                             withFrame: (NSRect)frame
                                                inView: (NSView *)view
{
  NSArray *cells = [self pathComponentCells];
  NSUInteger count = [cells count], i;

  if (!EauThemeIsActive() || [self pathStyle] == NSPathStylePopUp)
    {
      return [self eau_pathComponentCellAtPoint: point withFrame: frame inView: view];
    }
  if (count == 0)
    {
      return nil;
    }

  NSRect rects[count];

  EauLayoutPath(cells, frame, rects);
  for (i = 0; i < count; i++)
    {
      if (NSMouseInRect(point, rects[i], [view isFlipped]))
        {
          return [cells objectAtIndex: i];
        }
    }
  return nil;
}

@end

@interface NSPathComponentCell (Eau)
- (void) eau_pathDrawInteriorWithFrame: (NSRect)frame inView: (NSView *)view;
@end

@implementation NSPathComponentCell (Eau)

+ (void) load
{
  EauExchange(objc_getClass("NSPathComponentCell"), @selector(drawInteriorWithFrame:inView:),
              @selector(eau_pathDrawInteriorWithFrame:inView:));
}

/* TODO: Upstream to GNUstep - the component draws its title as a text field
 * cell before it asks the theme to draw it as well, and the flag that marks
 * the last component is lost whenever NSPathControl copies its cells. */
- (void) eau_pathDrawInteriorWithFrame: (NSRect)frame inView: (NSView *)view
{
  if (!EauThemeIsActive() || ![view isKindOfClass: [NSPathControl class]]
      || [(NSPathControl *)view pathStyle] == NSPathStylePopUp)
    {
      [self eau_pathDrawInteriorWithFrame: frame inView: view];
      return;
    }

  NSPathControl *control = (NSPathControl *)view;

  [[GSTheme theme] drawPathComponentCellWithFrame: frame
                                           inView: control
                                         withCell: self
                                  isLastComponent: [[control pathComponentCells] lastObject] == self];
}

@end

@interface NSPathControl (Eau)
- (void) eau_pathMouseDown: (NSEvent *)event;
@end

@implementation NSPathControl (Eau)

+ (void) load
{
  EauExchange(objc_getClass("NSPathControl"), @selector(mouseDown:), @selector(eau_pathMouseDown:));
}

/* TODO: Upstream to GNUstep - NSPathControl looks up the clicked component
 * with the event's location in the window but its own frame, which only meets
 * when the control fills the window from its left edge.  The event is given
 * the location that fits that frame. */
- (void) eau_pathMouseDown: (NSEvent *)event
{
  if (EauThemeIsActive() && [self isEnabled] && [self pathStyle] != NSPathStylePopUp)
    {
      NSPoint point = [self convertPoint: [event locationInWindow] fromView: nil];

      point.x += NSMinX([self frame]) - NSMinX([self bounds]);
      point.y += NSMinY([self frame]) - NSMinY([self bounds]);
      event = [NSEvent mouseEventWithType: [event type]
                                 location: point
                            modifierFlags: [event modifierFlags]
                                timestamp: [event timestamp]
                             windowNumber: [event windowNumber]
                                  context: [event context]
                              eventNumber: [event eventNumber]
                               clickCount: [event clickCount]
                                 pressure: [event pressure]];
    }
  [self eau_pathMouseDown: event];
}

@end
