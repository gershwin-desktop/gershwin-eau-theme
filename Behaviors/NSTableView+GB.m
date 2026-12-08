/*
 * NSTableView+GB.m
 *
 * The columns of a table fill its scroll view: no gap between the last column
 * and the vertical scroller, in every app.  libs-gui leaves
 * -setColumnAutoresizingStyle: unimplemented (the style is dropped and the
 * getter always answers NSTableViewNoColumnAutoresizing), and its
 * -superviewFrameChanged: refits the last column only when the table filled
 * the old width exactly, so a table whose columns start narrower than the view
 * keeps the gap for good.  This keeps the style, with the last-column-only
 * default the documented API has, and after every tile and every change of the
 * clip view (window resized, scroller shown or hidden) grows the last
 * resizable column to the clip view's edge, or shrinks it back when the table
 * filled the view before and now overflows it.  Tables wider than their view
 * on purpose keep scrolling horizontally.
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <AppKit/NSClipView.h>
#import <AppKit/NSTableColumn.h>
#import <AppKit/NSTableView.h>
#import <objc/runtime.h>

@interface NSTableView (GBColumnFill)
- (void) gb_setColumnAutoresizingStyle: (NSTableViewColumnAutoresizingStyle)style;
- (NSTableViewColumnAutoresizingStyle) gb_columnAutoresizingStyle;
- (void) gb_tile;
- (void) gb_superviewFrameChanged: (NSNotification *)aNotification;
- (void) gb_fillClipView;
- (NSArray *) gb_columnsToResize;
- (CGFloat) gb_spread: (CGFloat)excess over: (NSArray *)columns;
@end

static char GBStyleKey;
static char GBFilledWidthKey;

/* -setWidth: retiles, which would come back here. */
static BOOL GBFilling = NO;

static void GBSwizzle(Class cls, SEL original, SEL swizzled)
{
  Method origMethod = class_getInstanceMethod(cls, original);
  Method swizMethod = class_getInstanceMethod(cls, swizzled);
  if (!origMethod || !swizMethod)
    {
      return;
    }
  /* Add under the original name first, so a method NSTableView inherits is
   * overridden for tables only rather than swapped for every view. */
  if (class_addMethod(cls, original, method_getImplementation(swizMethod),
                      method_getTypeEncoding(swizMethod)))
    {
      class_replaceMethod(cls, swizzled, method_getImplementation(origMethod),
                          method_getTypeEncoding(origMethod));
    }
  else
    {
      method_exchangeImplementations(origMethod, swizMethod);
    }
}

@implementation NSTableView (GBColumnFill)

+ (void) load
{
  Class cls = [NSTableView class];

  /* A libs-gui with the style implemented (gnustep/libs-gui#982, carried as
   * tableview-column-autoresizing-style.patch) fits the columns itself; the
   * swizzled accessors would hide its ivar from it. */
  if ([cls instancesRespondToSelector: @selector(_resizeColumnsToFitWidth:)])
    {
      return;
    }

  GBSwizzle(cls, @selector(setColumnAutoresizingStyle:),
            @selector(gb_setColumnAutoresizingStyle:));
  GBSwizzle(cls, @selector(columnAutoresizingStyle),
            @selector(gb_columnAutoresizingStyle));
  GBSwizzle(cls, @selector(tile), @selector(gb_tile));
  GBSwizzle(cls, @selector(superviewFrameChanged:),
            @selector(gb_superviewFrameChanged:));
}

- (void) gb_setColumnAutoresizingStyle: (NSTableViewColumnAutoresizingStyle)style
{
  objc_setAssociatedObject(self, &GBStyleKey, [NSNumber numberWithInteger: style],
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
  [self gb_fillClipView];
}

- (NSTableViewColumnAutoresizingStyle) gb_columnAutoresizingStyle
{
  NSNumber *style = objc_getAssociatedObject(self, &GBStyleKey);
  return style != nil ? (NSTableViewColumnAutoresizingStyle)[style integerValue]
                      : NSTableViewLastColumnOnlyAutoresizingStyle;
}

- (void) gb_tile
{
  [self gb_tile];
  [self gb_fillClipView];
}

- (void) gb_superviewFrameChanged: (NSNotification *)aNotification
{
  [self gb_superviewFrameChanged: aNotification];
  [self gb_fillClipView];
}

/* The columns the style lets give or take width, in the order they do. */
- (NSArray *) gb_columnsToResize
{
  NSMutableArray *open = [NSMutableArray array];
  NSEnumerator *e = [[self tableColumns] objectEnumerator];
  NSTableColumn *c;
  while ((c = [e nextObject]) != nil)
    {
      /* Both: libs-gui keeps -setResizable: and the resizing mask apart, and
       * older apps fix a column with the former. */
      if ([c isHidden] == NO && [c isResizable]
          && ([c resizingMask] & NSTableColumnAutoresizingMask))
        {
          [open addObject: c];
        }
    }
  if ([open count] == 0)
    {
      /* Every column fixed: the app sized them itself, usually to fill the
       * view, and missed by a few points.  Unlike Cocoa's, a GNUstep table
       * is no wider than its columns, so the rest would stay bare; the last
       * column takes it, as setWidth: may for any column. */
      NSEnumerator *r = [[self tableColumns] reverseObjectEnumerator];
      while ((c = [r nextObject]) != nil)
        {
          if ([c isHidden] == NO)
            {
              return [NSArray arrayWithObject: c];
            }
        }
      return open;
    }
  switch ([self columnAutoresizingStyle])
    {
      case NSTableViewFirstColumnOnlyAutoresizingStyle:
        return [NSArray arrayWithObject: [open objectAtIndex: 0]];
      case NSTableViewReverseSequentialColumnAutoresizingStyle:
        return open;
      case NSTableViewSequentialColumnAutoresizingStyle:
      case NSTableViewUniformColumnAutoresizingStyle:
        return [[open reverseObjectEnumerator] allObjects];
      default:
        return [NSArray arrayWithObject: [open lastObject]];
    }
}

/* Spreads excess (negative: a shortfall) over the columns within their
 * limits: in equal shares for the uniform style, else one column after the
 * other in order.  Returns what could not be placed. */
- (CGFloat) gb_spread: (CGFloat)excess over: (NSArray *)columns
{
  BOOL uniform = [self columnAutoresizingStyle] == NSTableViewUniformColumnAutoresizingStyle;
  NSMutableArray *open = [NSMutableArray arrayWithArray: columns];
  while (fabs(excess) >= 0.01 && [open count] > 0)
    {
      /* A uniform round gives every open column its share; a column that hits
       * its limit leaves, and the next round shares out what it could not take.
       * Otherwise the first column takes all it can before the next is asked. */
      CGFloat share = uniform ? excess / [open count] : excess;
      NSMutableArray *next = [NSMutableArray array];
      NSEnumerator *e = [open objectEnumerator];
      NSTableColumn *c;
      while ((c = [e nextObject]) != nil && fabs(excess) >= 0.01)
        {
          CGFloat want = [c width] + (uniform ? share : excess);
          CGFloat width = MIN(MAX(want, [c minWidth]), [c maxWidth]);
          excess -= width - [c width];
          [c setWidth: width];
          if (uniform && width == want)
            {
              [next addObject: c];
            }
        }
      if (!uniform || [next count] == [open count])
        {
          break;
        }
      open = next;
    }
  return excess;
}

- (void) gb_fillClipView
{
  NSView *clip = [self superview];
  NSInteger count = [self numberOfColumns];
  if (GBFilling || count == 0 || ![clip isKindOfClass: [NSClipView class]]
      || [self columnAutoresizingStyle] == NSTableViewNoColumnAutoresizing
      || [self autoresizesAllColumnsToFit])
    {
      return;
    }

  /* In the table's own units: the clip view's bounds are whole device pixels
   * at any scale, so meeting its edge exactly leaves no seam. */
  CGFloat visible = [self convertRect: [clip bounds] fromView: clip].size.width;
  CGFloat total = NSMaxX([self rectOfColumn: count - 1]) - NSMinX([self bounds]);
  CGFloat excess = visible - total;
  NSNumber *filled = objc_getAssociatedObject(self, &GBFilledWidthKey);
  BOOL wasFilling = filled != nil && fabs([filled doubleValue] - total) < 0.01;
  /* An app that chose a style asked for its columns to fit, both ways.  One
   * that did not may want them wider than the view to scroll sideways; its
   * columns only grow to the edge, and shrink back once they had filled it. */
  BOOL styleChosen = objc_getAssociatedObject(self, &GBStyleKey) != nil;
  if (fabs(excess) < 0.01 || (excess < 0 && !wasFilling && !styleChosen))
    {
      objc_setAssociatedObject(self, &GBFilledWidthKey,
                               fabs(excess) < 0.01 ? [NSNumber numberWithDouble: total] : nil,
                               OBJC_ASSOCIATION_RETAIN_NONATOMIC);
      return;
    }

  GBFilling = YES;
  /* Each width change retiles; one tile at the end is enough. */
  [self gb_spread: excess over: [self gb_columnsToResize]];
  GBFilling = NO;
  [self gb_tile];
  total = NSMaxX([self rectOfColumn: count - 1]) - NSMinX([self bounds]);
  objc_setAssociatedObject(self, &GBFilledWidthKey,
                           fabs(visible - total) < 0.01 ? [NSNumber numberWithDouble: total] : nil,
                           OBJC_ASSOCIATION_RETAIN_NONATOMIC);
}

@end
