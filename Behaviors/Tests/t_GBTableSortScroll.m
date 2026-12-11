/*
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for NSTableView+GB: a click on a column heading
 * that sorts the table again scrolls it to the top, so the newly sorted
 * list is seen from its start.  A heading click that sorts nothing leaves
 * the table where it was.  Needs an X display; run with -GSTheme GNUstep so
 * the Eau theme bundle is not loaded on top. */

#import <AppKit/AppKit.h>
#import "Testing.h"

/* The table's own entry for a click on a heading (NSTableHeaderView calls
 * it once the mouse goes up without a drag). */
@interface NSTableView (GBTestHeaderClick)
- (void) _clickTableColumn: (NSTableColumn *)column;
@end

/* Sorts through sort descriptors, as most apps do. */
@interface DescriptorRows : NSObject
@end

@implementation DescriptorRows
- (NSInteger) numberOfRowsInTableView: (NSTableView *)t { return 200; }
- (id) tableView: (NSTableView *)t objectValueForTableColumn: (NSTableColumn *)c row: (NSInteger)r
{
  return @"x";
}
- (void) tableView: (NSTableView *)t sortDescriptorsDidChange: (NSArray *)old
{
  [t reloadData];
}
@end

/* Sorts itself when told of the click, as Workspace's list view does. */
@interface ClickRows : DescriptorRows
@end

@implementation ClickRows
- (void) tableView: (NSTableView *)t didClickTableColumn: (NSTableColumn *)c
{
  [t reloadData];
}
@end

/* Hears of the click but does not sort. */
@interface IgnoringRows : DescriptorRows
@end

@implementation IgnoringRows
- (void) tableView: (NSTableView *)t didClickTableColumn: (NSTableColumn *)c
{
}
@end

static NSTableView *tableIn(NSWindow *window, id rows, BOOL sortable)
{
  NSScrollView *scroll = [[[NSScrollView alloc] initWithFrame: NSMakeRect(0, 0, 300, 200)]
    autorelease];
  NSTableView *table = [[[NSTableView alloc] initWithFrame: NSMakeRect(0, 0, 600, 100)]
    autorelease];
  NSTableColumn *wide = [[[NSTableColumn alloc] initWithIdentifier: @"wide"] autorelease];
  NSTableColumn *name = [[[NSTableColumn alloc] initWithIdentifier: @"name"] autorelease];

  [name setWidth: 300];
  [wide setWidth: 300];
  if (sortable)
    {
      [name setSortDescriptorPrototype:
        [[[NSSortDescriptor alloc] initWithKey: @"name" ascending: YES] autorelease]];
    }
  [table addTableColumn: name];
  [table addTableColumn: wide];
  [table setColumnAutoresizingStyle: NSTableViewNoColumnAutoresizing];
  [table setDataSource: rows];
  [table setDelegate: rows];
  [scroll setHasVerticalScroller: YES];
  [scroll setHasHorizontalScroller: YES];
  [scroll setDocumentView: table];
  [[window contentView] addSubview: scroll];
  [table reloadData];
  return table;
}

/* Scrolls the table down to row 150 and a little to the right. */
static void scrollAway(NSTableView *table)
{
  [table scrollPoint: NSMakePoint(40, NSMinY([table rectOfRow: 150]))];
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  NSTableView *table;
  id rows;

  [NSApplication sharedApplication];
  window = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 300, 200)
                                       styleMask: NSTitledWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];

  START_SET("a heading click that sorts scrolls to the top")
  rows = [[DescriptorRows new] autorelease];
  table = tableIn(window, rows, YES);
  scrollAway(table);
  PASS(NSMinY([table visibleRect]) > 1000, "the table starts scrolled down");
  [table _clickTableColumn: [table tableColumnWithIdentifier: @"name"]];
  PASS(NSMinY([table visibleRect]) == 0,
       "sorting by sort descriptors shows the top (%.0f)", NSMinY([table visibleRect]));
  PASS(NSMinX([table visibleRect]) == 40,
       "and keeps the columns where they were (%.0f)", NSMinX([table visibleRect]));

  scrollAway(table);
  [table _clickTableColumn: [table tableColumnWithIdentifier: @"name"]];
  PASS(NSMinY([table visibleRect]) == 0, "so does reversing the order (%.0f)",
       NSMinY([table visibleRect]));

  rows = [[ClickRows new] autorelease];
  table = tableIn(window, rows, NO);
  scrollAway(table);
  [table _clickTableColumn: [table tableColumnWithIdentifier: @"name"]];
  PASS(NSMinY([table visibleRect]) == 0,
       "sorting by the delegate on the click shows the top (%.0f)",
       NSMinY([table visibleRect]));
  END_SET("a heading click that sorts scrolls to the top")

  START_SET("a heading click that sorts nothing stays put")
  rows = [[IgnoringRows new] autorelease];
  table = tableIn(window, rows, NO);
  scrollAway(table);
  [table _clickTableColumn: [table tableColumnWithIdentifier: @"name"]];
  PASS(NSMinY([table visibleRect]) > 1000, "the table is not scrolled (%.0f)",
       NSMinY([table visibleRect]));

  [table reloadData];
  scrollAway(table);
  [table reloadData];
  PASS(NSMinY([table visibleRect]) > 1000,
       "and a reload outside a heading click does not scroll either (%.0f)",
       NSMinY([table visibleRect]));
  END_SET("a heading click that sorts nothing stays put")

  [arp release];
  return 0;
}
