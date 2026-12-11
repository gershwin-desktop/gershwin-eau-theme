/*
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for NSTableView+GBNavigation: typing the start of
 * a row's text selects that row; Page Up, Page Down, Home and End scroll
 * without moving the selection; a click below the last row deselects; a
 * double click on a column divider fits the column to its contents; Option
 * with the Left and Right arrows collapses and expands a whole branch of an
 * outline.  Needs an X display; run with -GSTheme GNUstep so the Eau theme
 * bundle is not loaded on top. */

#import "Testing.h"
#import <AppKit/AppKit.h>

static NSArray *names;

@interface Rows : NSObject
@property (assign) NSInteger count;
@end

@implementation Rows
- (NSInteger)numberOfRowsInTableView:(NSTableView *)t
{
  return self.count;
}
- (id)tableView:(NSTableView *)t objectValueForTableColumn:(NSTableColumn *)c row:(NSInteger)r
{
  if (r < (NSInteger)[names count]) {
    return [names objectAtIndex:r];
  }
  return [NSString stringWithFormat:@"zz %ld", (long)r];
}
@end

/* A two-level tree: "Fruit" holds "Apples", which holds "Red". */
@interface Tree : NSObject
@end

@implementation Tree
- (NSInteger)outlineView:(NSOutlineView *)o numberOfChildrenOfItem:(id)item
{
  return (item == nil || ![item isEqual:@"Red"]) ? 1 : 0;
}
- (id)outlineView:(NSOutlineView *)o child:(NSInteger)i ofItem:(id)item
{
  if (item == nil) {
    return @"Fruit";
  }
  return [item isEqual:@"Fruit"] ? @"Apples" : @"Red";
}
- (BOOL)outlineView:(NSOutlineView *)o isItemExpandable:(id)item
{
  return ![item isEqual:@"Red"];
}
- (id)outlineView:(NSOutlineView *)o objectValueForTableColumn:(NSTableColumn *)c byItem:(id)item
{
  return item;
}
@end

static NSTimeInterval now = 1000;

static NSEvent *keyEvent(NSWindow *w, unichar c, NSUInteger mods, NSTimeInterval after)
{
  NSString *chars = [NSString stringWithCharacters:&c length:1];

  now += after;
  return [NSEvent keyEventWithType:NSKeyDown
                          location:NSZeroPoint
                     modifierFlags:mods
                         timestamp:now
                      windowNumber:[w windowNumber]
                           context:nil
                        characters:chars
       charactersIgnoringModifiers:chars
                         isARepeat:NO
                           keyCode:0];
}

static NSEvent *mouseEvent(NSEventType type, NSWindow *w, NSPoint p, NSInteger clicks)
{
  return [NSEvent mouseEventWithType:type
                            location:p
                       modifierFlags:0
                           timestamp:now
                        windowNumber:[w windowNumber]
                             context:nil
                         eventNumber:0
                          clickCount:clicks
                            pressure:1];
}

/* A mouse down runs libs-gui's tracking loop until the button goes up. */
static void click(NSView *view, NSPoint inView, NSInteger clicks)
{
  NSWindow *w = [view window];
  NSPoint p = [view convertPoint:inView toView:nil];

  [NSApp postEvent:mouseEvent(NSLeftMouseUp, w, p, clicks) atStart:NO];
  [view mouseDown:mouseEvent(NSLeftMouseDown, w, p, clicks)];
}

static NSTableView *tableIn(NSWindow *window, Rows *rows)
{
  NSScrollView *scroll =
      [[[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)] autorelease];
  NSTableView *table = [[[NSTableView alloc] initWithFrame:NSMakeRect(0, 0, 300, 100)] autorelease];
  NSTableColumn *name = [[[NSTableColumn alloc] initWithIdentifier:@"name"] autorelease];
  NSTableColumn *kind = [[[NSTableColumn alloc] initWithIdentifier:@"kind"] autorelease];

  [name setWidth:60];
  [name setMinWidth:10];
  [kind setWidth:100];
  [table addTableColumn:name];
  [table addTableColumn:kind];
  [table setColumnAutoresizingStyle:NSTableViewNoColumnAutoresizing];
  [table setDataSource:rows];
  [scroll setHasVerticalScroller:YES];
  [scroll setHasHorizontalScroller:YES];
  [scroll setDocumentView:table];
  [[window contentView] setSubviews:[NSArray arrayWithObject:scroll]];
  [table reloadData];
  return table;
}

static void selectRow(NSTableView *table, NSInteger row)
{
  [table selectRowIndexes:[NSIndexSet indexSetWithIndex:row] byExtendingSelection:NO];
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  NSTableView *table;
  Rows *rows = [[Rows new] autorelease];

  names = [NSArray arrayWithObjects:@"apple", @"Banana", @"blueberry", @"Cherry", @"Éclair",
                                    @"a much longer name than the column", nil];
  [NSApplication sharedApplication];
  window = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 300, 200)
                                       styleMask:NSTitledWindowMask
                                         backing:NSBackingStoreBuffered
                                           defer:NO];

  START_SET("typing selects the row that starts with what was typed")
  rows.count = 6;
  table = tableIn(window, rows);
  [table keyDown:keyEvent(window, 'b', 0, 5)];
  PASS([table selectedRow] == 1, "b selects Banana, ignoring case (%ld)",
       (long)[table selectedRow]);
  [table keyDown:keyEvent(window, 'l', 0, 0.2)];
  PASS([table selectedRow] == 2, "b, l right after it selects blueberry (%ld)",
       (long)[table selectedRow]);
  [table keyDown:keyEvent(window, 'c', 0, 5)];
  PASS([table selectedRow] == 3, "after a pause, c starts again: Cherry (%ld)",
       (long)[table selectedRow]);
  [table keyDown:keyEvent(window, 'e', 0, 5)];
  PASS([table selectedRow] == 4, "e finds the accented name (%ld)", (long)[table selectedRow]);
  [table keyDown:keyEvent(window, 'q', 0, 5)];
  PASS([table selectedRow] == 4, "nothing starts with q: the selection stays (%ld)",
       (long)[table selectedRow]);
  [table setAllowsTypeSelect:NO];
  [table keyDown:keyEvent(window, 'a', 0, 5)];
  PASS([table selectedRow] == 4, "a table that refuses type select ignores typing (%ld)",
       (long)[table selectedRow]);
  END_SET("typing selects the row that starts with what was typed")

  START_SET("paging keys scroll and leave the selection")
  rows.count = 200;
  table = tableIn(window, rows);
  selectRow(table, 0);
  [table keyDown:keyEvent(window, NSPageDownFunctionKey, NSFunctionKeyMask, 1)];
  PASS(NSMinY([table visibleRect]) > 100, "Page Down scrolls (%.0f)", NSMinY([table visibleRect]));
  PASS([table selectedRow] == 0, "and keeps the selection (%ld)", (long)[table selectedRow]);
  [table keyDown:keyEvent(window, NSEndFunctionKey, NSFunctionKeyMask, 1)];
  PASS(NSMaxY([table visibleRect]) == NSMaxY([table bounds]), "End shows the last row (%.0f)",
       NSMaxY([table visibleRect]));
  PASS([table selectedRow] == 0, "and keeps the selection (%ld)", (long)[table selectedRow]);
  [table keyDown:keyEvent(window, NSPageUpFunctionKey, NSFunctionKeyMask, 1)];
  PASS(NSMaxY([table visibleRect]) < NSMaxY([table bounds]), "Page Up scrolls back (%.0f)",
       NSMaxY([table visibleRect]));
  [table keyDown:keyEvent(window, NSHomeFunctionKey, NSFunctionKeyMask, 1)];
  PASS(NSMinY([table visibleRect]) == 0, "Home shows the first row (%.0f)",
       NSMinY([table visibleRect]));
  PASS([table selectedRow] == 0, "and keeps the selection (%ld)", (long)[table selectedRow]);
  END_SET("paging keys scroll and leave the selection")

  START_SET("a click below the last row deselects")
  rows.count = 3;
  table = tableIn(window, rows);
  selectRow(table, 1);
  PASS(NSMaxY([table bounds]) > NSMaxY([table rectOfRow:2]) + 40,
       "the table reaches below its last row (%.0f)", NSMaxY([table bounds]));
  click(table, NSMakePoint(20, NSMaxY([table rectOfRow:2]) + 40), 1);
  PASS([table numberOfSelectedRows] == 0, "nothing is selected (%ld)",
       (long)[table numberOfSelectedRows]);
  selectRow(table, 1);
  [table setAllowsEmptySelection:NO];
  click(table, NSMakePoint(20, NSMaxY([table rectOfRow:2]) + 40), 1);
  PASS([table selectedRow] == 1, "unless the table needs a selection (%ld)",
       (long)[table selectedRow]);
  END_SET("a click below the last row deselects")

  START_SET("a double click on a column divider fits the column")
  rows.count = 6;
  table = tableIn(window, rows);
  {
    NSTableColumn *name = [table tableColumnWithIdentifier:@"name"];
    NSTableHeaderView *header = [table headerView];
    NSRect divider = [header headerRectOfColumn:0];
    NSCell *cell = [[[name dataCell] copy] autorelease];
    CGFloat longest;

    [cell setObjectValue:[names lastObject]];
    longest = [cell cellSize].width;
    click(header, NSMakePoint(NSMaxX(divider) - 1, NSMidY(divider)), 1);
    click(header, NSMakePoint(NSMaxX(divider) - 1, NSMidY(divider)), 2);
    PASS([name width] >= longest, "the longest name fits (%.0f for %.0f)", [name width], longest);
    PASS([name width] < longest + 20, "with no more room than it needs (%.0f for %.0f)",
         [name width], longest);
    [name setMaxWidth:80];
    [name setWidth:60];
    click(header, NSMakePoint(NSMaxX(divider) - 1, NSMidY(divider)), 2);
    PASS([name width] == 80, "but not past its maximum width (%.0f)", [name width]);
    [name setMaxWidth:1000];
    [name setWidth:60];
    click(header, NSMakePoint(NSMidX(divider), NSMidY(divider)), 2);
    PASS([name width] == 60, "a double click inside the heading does not resize (%.0f)",
         [name width]);
  }
  END_SET("a double click on a column divider fits the column")

  START_SET("Option with the arrows opens and closes a whole branch")
  {
    NSScrollView *scroll =
        [[[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)] autorelease];
    NSOutlineView *outline =
        [[[NSOutlineView alloc] initWithFrame:NSMakeRect(0, 0, 300, 100)] autorelease];
    NSTableColumn *column = [[[NSTableColumn alloc] initWithIdentifier:@"name"] autorelease];
    Tree *tree = [[Tree new] autorelease];

    [outline addTableColumn:column];
    [outline setOutlineTableColumn:column];
    [outline setDataSource:tree];
    [scroll setDocumentView:outline];
    [[window contentView] setSubviews:[NSArray arrayWithObject:scroll]];
    [outline reloadData];
    selectRow(outline, 0);
    [outline keyDown:keyEvent(window, NSRightArrowFunctionKey,
                              NSFunctionKeyMask | NSAlternateKeyMask, 1)];
    PASS([outline isItemExpanded:@"Fruit"] && [outline isItemExpanded:@"Apples"],
         "Option-Right expands the item and everything in it");
    PASS([outline numberOfRows] == 3, "so all three rows show (%ld)", (long)[outline numberOfRows]);
    selectRow(outline, 0);
    [outline keyDown:keyEvent(window, NSLeftArrowFunctionKey,
                              NSFunctionKeyMask | NSAlternateKeyMask, 1)];
    PASS([outline isItemExpanded:@"Fruit"] == NO, "Option-Left collapses the item");
    [outline expandItem:@"Fruit"];
    PASS([outline isItemExpanded:@"Apples"] == NO, "and everything in it");
    [outline collapseItem:@"Fruit"];
    selectRow(outline, 0);
    [outline keyDown:keyEvent(window, NSRightArrowFunctionKey, NSFunctionKeyMask, 1)];
    PASS([outline isItemExpanded:@"Fruit"] && ![outline isItemExpanded:@"Apples"],
         "the plain Right arrow still expands one level");
  }
  END_SET("Option with the arrows opens and closes a whole branch")

  [arp release];
  return 0;
}
