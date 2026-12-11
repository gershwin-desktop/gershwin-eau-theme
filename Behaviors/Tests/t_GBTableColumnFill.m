/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for NSTableView+GB: a table's columns reach the
 * scroll view's edge, with no gap before the vertical scroller, at widths of
 * whole device pixels for scales 1, 1.25 and 1.5, with and without the
 * scroller, and after resizing.  Needs an X display; run with
 * -GSTheme GNUstep so the Eau theme bundle is not loaded on top. */

#import <AppKit/AppKit.h>
#import <objc/runtime.h>
#import "Testing.h"

@interface Rows : NSObject
{
@public
  NSInteger count;
}
@end

@implementation Rows
- (NSInteger) numberOfRowsInTableView: (NSTableView *)t { return count; }
- (id) tableView: (NSTableView *)t objectValueForTableColumn: (NSTableColumn *)c row: (NSInteger)r
{
  return @"x";
}
@end

static NSTableColumn *column(NSString *ident, CGFloat width)
{
  NSTableColumn *c = [[[NSTableColumn alloc] initWithIdentifier: ident] autorelease];
  [c setWidth: width];
  [c setMinWidth: 20.0];
  [c setMaxWidth: 10000.0];
  return c;
}

/* The gap between the last column's right edge and the clip view's, in the
 * table's units; 0 is flush. */
static CGFloat gap(NSTableView *table)
{
  NSClipView *clip = (NSClipView *)[table superview];
  CGFloat visible = [table convertRect: [clip bounds] fromView: clip].size.width;
  return visible - NSMaxX([table rectOfColumn: [table numberOfColumns] - 1]);
}

static NSTableView *tableIn(NSScrollView *scroll, Rows *rows, CGFloat each)
{
  NSTableView *table = [[[NSTableView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
  [table addTableColumn: column(@"a", each)];
  [table addTableColumn: column(@"b", each)];
  [table addTableColumn: column(@"c", each)];
  [table setDataSource: rows];
  [scroll setDocumentView: table];
  [table reloadData];
  [table tile];
  return table;
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  [NSApplication sharedApplication];
  Rows *few = [Rows new], *many = [Rows new];
  few->count = 3;
  many->count = 500;

  /* Device-pixel widths at scale 1, 1.25 and 1.5. */
  CGFloat scales[3] = {1.0, 1.25, 1.5};
  for (int s = 0; s < 3; s++)
    {
      CGFloat width = 451.0 / scales[s];
      NSString *at = [NSString stringWithFormat: @"at scale %.2f", scales[s]];
      NSWindow *window = [[NSWindow alloc] initWithContentRect: NSMakeRect(0, 0, 600, 400)
        styleMask: NSTitledWindowMask backing: NSBackingStoreBuffered defer: YES];

      START_SET([at UTF8String])
        NSScrollView *scroll = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 0, width, 300)] autorelease];
        [scroll setHasVerticalScroller: YES];
        [scroll setAutohidesScrollers: YES];
        [[window contentView] addSubview: scroll];

        NSTableView *table = tableIn(scroll, few, 60.0);
        PASS(fabs(gap(table)) < 0.01, "%s, no scroller: the columns reach the edge (gap %.3f)", [at UTF8String], gap(table));
        PASS([table columnAutoresizingStyle] == NSTableViewLastColumnOnlyAutoresizingStyle,
             "the style defaults to last column only, as the API documents");

        /* As an app lays out: the scroll view placed first, the columns sized after it, narrower. */
        NSArray *cols = [table tableColumns];
        [[cols objectAtIndex: 0] setWidth: 50.0];
        [[cols objectAtIndex: 1] setWidth: 50.0];
        [[cols objectAtIndex: 2] setWidth: 50.0];
        PASS(fabs(gap(table)) < 0.01, "%s, columns narrowed after placing: they still reach the edge (gap %.3f)",
             [at UTF8String], gap(table));

        [table setDataSource: many];
        [table reloadData];
        [scroll tile];
        PASS([[scroll verticalScroller] isHidden] == NO || ![scroll autohidesScrollers],
             "with many rows the vertical scroller shows");
        PASS(fabs(gap(table)) < 0.01, "%s, with the scroller: flush against it (gap %.3f)", [at UTF8String], gap(table));
        [[cols objectAtIndex: 2] setWidth: 50.0];
        PASS(fabs(gap(table)) < 0.01, "%s, narrowed with the scroller: flush against it (gap %.3f)",
             [at UTF8String], gap(table));
        PASS(NSWidth([table frame]) <= [scroll contentSize].width + 0.01,
             "and the table does not overflow under the scroller");

        [scroll setFrameSize: NSMakeSize(width + 80.0, 300)];
        PASS(fabs(gap(table)) < 0.01, "%s, grown: still flush (gap %.3f)", [at UTF8String], gap(table));
        [scroll setFrameSize: NSMakeSize(width - 40.0, 300)];
        PASS(fabs(gap(table)) < 0.01, "%s, shrunk: still flush, no horizontal overflow (gap %.3f)",
             [at UTF8String], gap(table));
      END_SET([at UTF8String])
      [window release];
    }

  START_SET("left alone")
    NSScrollView *scroll = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 0, 400, 300)] autorelease];
    [scroll setHasVerticalScroller: YES];

    NSTableView *fixed = tableIn(scroll, few, 60.0);
    [fixed setColumnAutoresizingStyle: NSTableViewNoColumnAutoresizing];
    [[[fixed tableColumns] lastObject] setWidth: 60.0];
    PASS([fixed columnAutoresizingStyle] == NSTableViewNoColumnAutoresizing, "the style set is kept");
    PASS(gap(fixed) > 100.0, "no autoresizing: the app's widths stay");
    /* A libs-gui that implements the style (gnustep/libs-gui#982) must get it too, in its own ivar. */
    Ivar styleIvar = class_getInstanceVariable([NSTableView class], "_columnAutoresizingStyle");
    if (styleIvar != NULL)
      {
        NSUInteger *ivarStyle = (NSUInteger *)((char *)fixed + ivar_getOffset(styleIvar));
        PASS(*ivarStyle == NSTableViewNoColumnAutoresizing, "libs-gui's own style ivar is set as well");
        [fixed setColumnAutoresizingStyle: NSTableViewUniformColumnAutoresizingStyle];
        PASS(*ivarStyle == NSTableViewUniformColumnAutoresizingStyle, "and follows a change");
        [fixed setColumnAutoresizingStyle: NSTableViewNoColumnAutoresizing];
      }

    NSTableView *wide = tableIn(scroll, few, 300.0);
    PASS(NSWidth([wide frame]) > 800.0, "wider than the view: it keeps scrolling sideways");

    NSTableView *lastFixed = tableIn(scroll, few, 60.0);
    [[[lastFixed tableColumns] lastObject] setResizable: NO];
    [[[lastFixed tableColumns] lastObject] setWidth: 60.0];
    [lastFixed tile];
    PASS(fabs(gap(lastFixed)) < 0.01 && [[[lastFixed tableColumns] lastObject] width] == 60.0,
         "a fixed last column stays; the column before it fills");

    NSTableView *allFixed = tableIn(scroll, few, 60.0);
    NSEnumerator *fe = [[allFixed tableColumns] objectEnumerator];
    NSTableColumn *fc;
    while ((fc = [fe nextObject]) != nil)
      {
        [fc setResizingMask: NSTableColumnNoResizing];
        [fc setWidth: 60.0];
      }
    [allFixed tile];
    PASS(fabs(gap(allFixed)) < 0.01 && [[[allFixed tableColumns] objectAtIndex: 0] width] == 60.0,
         "every column fixed: the last one still reaches the edge (gap %.3f), the others keep theirs", gap(allFixed));

    NSTableView *capped = tableIn(scroll, few, 60.0);
    [[[capped tableColumns] lastObject] setMaxWidth: 100.0];
    [[[capped tableColumns] lastObject] setWidth: 60.0];
    [capped tile];
    PASS([[[capped tableColumns] lastObject] width] <= 100.0, "a column's maximum width holds");
  END_SET("left alone")

  START_SET("sized before it is placed")
    /* As Workspace's sidebar: the column sized from the table's own frame, then the table put in the scroll view. */
    NSScrollView *scroll = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 0, 451.0 / 1.25, 300)] autorelease];
    [scroll setHasVerticalScroller: YES];
    NSTableView *early = [[[NSTableView alloc] initWithFrame: NSMakeRect(0, 0, 300, 100)] autorelease];
    [early addTableColumn: column(@"only", 296.0)];
    [early setDataSource: few];
    [scroll setDocumentView: early];
    PASS(fabs(gap(early)) < 0.01, "a table whose columns were sized before it went into the scroll view fills it (gap %.3f)",
         gap(early));
  END_SET("sized before it is placed")

  START_SET("styles the app chose")
    NSScrollView *scroll = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 0, 451.0 / 1.5, 300)] autorelease];
    [scroll setHasVerticalScroller: YES];

    /* As the preset browser: a fixed first column, then three that share, set up wider than the view. */
    NSTableView *uniform = tableIn(scroll, few, 160.0);
    [[[uniform tableColumns] objectAtIndex: 0] setResizingMask: NSTableColumnNoResizing];
    [[[uniform tableColumns] objectAtIndex: 0] setWidth: 20.0];
    [uniform setColumnAutoresizingStyle: NSTableViewUniformColumnAutoresizingStyle];
    NSArray *u = [uniform tableColumns];
    PASS(fabs(gap(uniform)) < 0.01, "uniform, set up wider than the view: the columns shrink to fit (gap %.3f)", gap(uniform));
    PASS([[u objectAtIndex: 0] width] == 20.0 && fabs([[u objectAtIndex: 1] width] - [[u objectAtIndex: 2] width]) < 0.01,
         "the fixed column keeps its width, the others give up equal shares");
    [scroll setFrameSize: NSMakeSize(700.0, 300)];
    PASS(fabs(gap(uniform)) < 0.01, "uniform, the view grown: they fill it (gap %.3f)", gap(uniform));
    [scroll setFrameSize: NSMakeSize(120.0, 300)];
    PASS([[u objectAtIndex: 1] width] >= 20.0 && [[u objectAtIndex: 2] width] >= 20.0,
         "uniform, too narrow for all: no column goes under its minimum");

    [scroll setFrameSize: NSMakeSize(451.0 / 1.5, 300)];
    NSTableView *first = tableIn(scroll, few, 60.0);
    [first setColumnAutoresizingStyle: NSTableViewFirstColumnOnlyAutoresizingStyle];
    [[[first tableColumns] lastObject] setWidth: 60.0];
    PASS(fabs(gap(first)) < 0.01 && [[[first tableColumns] lastObject] width] == 60.0
         && [[[first tableColumns] objectAtIndex: 0] width] > 60.0,
         "first column only: the first column takes up the room");
  END_SET("styles the app chose")

  START_SET("columns added after the first one filled the view")
    /* As a file list builds its columns: the first one alone fills the
     * view, then the others come one by one. */
    NSScrollView *scroll = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 0, 600, 300)]
                             autorelease];
    [scroll setHasVerticalScroller: YES];
    [scroll setHasHorizontalScroller: YES];
    NSTableView *list = [[[NSTableView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)]
                          autorelease];
    [scroll setDocumentView: list];
    NSTableColumn *name = column(@"name", 200.0);
    [list addTableColumn: name];
    PASS(fabs(gap(list)) < 0.01, "a single column fills the view (gap %.3f)", gap(list));
    [list addTableColumn: column(@"date", 120.0)];
    NSTableColumn *size = column(@"size", 80.0);
    [list addTableColumn: size];
    PASS([name width] == 200.0, "the first column is back at its own width (%.1f)", [name width]);
    PASS(fabs(gap(list)) < 0.01, "the columns still fill the view (gap %.3f)", gap(list));
    PASS([size width] > 80.0, "the last column takes the room that is left");
    [list addTableColumn: column(@"kind", 400.0)];
    PASS([size width] == 80.0, "a column that filled the view is back at its own width "
         "once another follows (%.1f)", [size width]);
    PASS(gap(list) < -100.0, "columns wider than the view together scroll sideways");

    /* The app, or libs-gui when the view changes size, fits the last
     * column itself. */
    NSTableView *fitted = [[[NSTableView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)]
                            autorelease];
    [scroll setDocumentView: fitted];
    NSTableColumn *first = column(@"first", 150.0);
    [fitted addTableColumn: first];
    [first setWidth: 150.0];
    [fitted sizeLastColumnToFit];
    PASS([first width] > 150.0, "-sizeLastColumnToFit widens the only column");
    [scroll setFrameSize: NSMakeSize(700, 300)];
    PASS(fabs(gap(fitted)) < 0.01, "and fits it again when the view grows (gap %.3f)", gap(fitted));
    [fitted addTableColumn: column(@"second", 100.0)];
    PASS([first width] == 150.0, "and that column is back at its own width once another "
         "follows (%.1f)", [first width]);
    PASS(fabs(gap(fitted)) < 0.01, "the new last column fills the view (gap %.3f)", gap(fitted));
  END_SET("columns added after the first one filled the view")

  [few release];
  [many release];
  [arp release];
  return 0;
}
