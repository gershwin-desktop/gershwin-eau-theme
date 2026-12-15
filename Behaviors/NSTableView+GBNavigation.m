/*
 * NSTableView+GBNavigation.m
 *
 * How tables are navigated in the classic desktop, in every app:
 * - Typing the start of a row's text selects that row (type select).  libs-gui
 *   only stores -allowsTypeSelect.  The delegate methods of the documented API
 *   that pick the text and veto a key are honored.
 * - Page Up, Page Down, Home and End scroll and leave the selection where it
 *   is; libs-gui moves the selection with them.
 * - A click below the last row deselects; libs-gui keeps the selection.
 * - A double click on a column divider fits the column to its widest cell.
 * - Option with Left or Right collapses or expands an outline item and all
 *   items inside it; libs-gui does one level only.
 *
 * TODO: Upstream to GNUstep - NSTableView should implement type select and
 * scroll-only paging keys, NSTableHeaderView the divider double click, and
 * NSOutlineView's -keyDown: should honor the Option key.
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "GBRuntime.h"
#import <AppKit/AppKit.h>

/* The delegate methods of the documented API that libs-gui does not declare. */
@protocol GBTableTypeSelectDelegate
- (BOOL)tableView:(NSTableView *)tableView
    shouldTypeSelectForEvent:(NSEvent *)event
     withCurrentSearchString:(NSString *)searchString;
- (NSString *)tableView:(NSTableView *)tableView
    typeSelectStringForTableColumn:(NSTableColumn *)tableColumn
                               row:(NSInteger)row;
- (CGFloat)tableView:(NSTableView *)tableView sizeToFitWidthOfColumn:(NSInteger)column;
@end

/* libs-gui's own steps for filling a cell before it is drawn or edited. */
@interface NSTableView (GBCellValue)
- (id)_objectValueForTableColumn:(NSTableColumn *)column row:(NSInteger)row;
- (void)_willDisplayCell:(NSCell *)cell forTableColumn:(NSTableColumn *)column row:(NSInteger)row;
@end

@interface NSTableView (GBNavigation)
- (void)gb_tableKeyDown:(NSEvent *)event;
- (void)gb_tableMouseDown:(NSEvent *)event;
@end

@interface NSTableHeaderView (GBNavigation)
- (void)gb_headerMouseDown:(NSEvent *)event;
@end

@interface NSOutlineView (GBNavigation)
- (void)gb_outlineKeyDown:(NSEvent *)event;
@end

/* Keys typed further apart than this start a new search, as in the classic
 * desktop, where a pause of about a second ends a type select. */
static const NSTimeInterval GBTypeSelectPause = 1.0;

/* How far left of a divider a press still grabs it: where libs-gui's header
 * view starts a column resize. */
static const CGFloat GBDividerReach = 4;

/* The search typed so far and the table it was typed into.  Only one table
 * has the keyboard at a time, so one search is enough. */
static __unsafe_unretained NSTableView *GBTypeSelectTable = nil;
static NSString *GBTypeSelectString = nil;
static NSTimeInterval GBTypeSelectTime = 0;

/* The text of a cell as the table shows it, formatters and the delegate's
 * -willDisplayCell: included.  The cell is a copy: the column's data cell is
 * shared by all its rows. */
static NSCell *GBPreparedCell(NSTableView *table, NSInteger column, NSInteger row)
{
  NSTableColumn *tableColumn = [[table tableColumns] objectAtIndex:column];
  NSCell *cell = [[table preparedCellAtColumn:column row:row] copy];

  [cell setObjectValue:[table _objectValueForTableColumn:tableColumn row:row]];
  [table _willDisplayCell:cell forTableColumn:tableColumn row:row];
  return cell;
}

static NSString *GBTypeSelectText(NSTableView *table, NSInteger column, NSInteger row)
{
  id delegate = [table delegate];

  if ([delegate respondsToSelector:@selector(tableView:typeSelectStringForTableColumn:row:)]) {
    return [delegate tableView:table
        typeSelectStringForTableColumn:[[table tableColumns] objectAtIndex:column]
                                   row:row];
  }
  return [GBPreparedCell(table, column, row) stringValue];
}

/* Type select ignores case and accents.  The text is folded before it is
 * compared: libs-base's -rangeOfString:options: misses case-insensitive
 * matches once NSDiacriticInsensitiveSearch is among the options. */
static NSString *GBFolded(NSString *text)
{
  return [text stringByFoldingWithOptions:NSCaseInsensitiveSearch | NSDiacriticInsensitiveSearch
                                   locale:nil];
}

/* The first row from start on, wrapping around, with a visible column whose
 * text begins with search; -1 for none. */
static NSInteger GBTypeSelectMatch(NSTableView *table, NSString *search, NSInteger start)
{
  NSArray *columns = [table tableColumns];
  NSInteger rows = [table numberOfRows];
  NSString *folded = GBFolded(search);
  NSInteger i;

  for (i = 0; i < rows; i++) {
    NSInteger row = (start + i) % rows;
    NSUInteger column;

    for (column = 0; column < [columns count]; column++) {
      if ([[columns objectAtIndex:column] isHidden] == NO &&
          [GBFolded(GBTypeSelectText(table, (NSInteger)column, row)) hasPrefix:folded]) {
        return row;
      }
    }
  }
  return -1;
}

/* YES when the key was taken for type select. */
static BOOL GBTypeSelect(NSTableView *table, NSEvent *event)
{
  NSString *typed = [event characters];
  id delegate = [table delegate];
  BOOL fresh;
  NSString *search;
  NSInteger match;
  unichar c;

  if ([table allowsTypeSelect] == NO || [typed length] == 0 ||
      ([event modifierFlags] & (NSCommandKeyMask | NSControlKeyMask)) != 0) {
    return NO;
  }
  c = [typed characterAtIndex:0];
  /* Control characters and the function keys' private-use range are
   * commands, not text. */
  if (c < 0x20 || c == 0x7f || (c >= 0xF700 && c <= 0xF8FF)) {
    return NO;
  }
  fresh = (GBTypeSelectTable != table || GBTypeSelectString == nil ||
           [event timestamp] - GBTypeSelectTime > GBTypeSelectPause);
  /* A space only continues a name; on its own it belongs to the app. */
  if (fresh && c == ' ') {
    return NO;
  }
  if ([delegate respondsToSelector:@selector(tableView:
                                       shouldTypeSelectForEvent:withCurrentSearchString:)] &&
      [delegate tableView:table
          shouldTypeSelectForEvent:event
           withCurrentSearchString:fresh ? nil : GBTypeSelectString] == NO) {
    return NO;
  }

  search = fresh ? typed : [GBTypeSelectString stringByAppendingString:typed];
  GBTypeSelectTable = table;
  GBTypeSelectString = search;
  GBTypeSelectTime = [event timestamp];

  /* A longer search starts at the row it found so far, so the selection only
   * moves when that row stops matching. */
  match = GBTypeSelectMatch(table, search, fresh ? 0 : MAX([table selectedRow], 0));
  if (match >= 0) {
    [table selectRowIndexes:[NSIndexSet indexSetWithIndex:match] byExtendingSelection:NO];
    [table scrollRowToVisible:match];
  }
  return YES;
}

/* YES when the key was one of the scroll-only paging keys. */
static BOOL GBScrollByKey(NSTableView *table, NSEvent *event)
{
  NSString *chars = [event charactersIgnoringModifiers];
  NSRect visible = [table visibleRect];
  CGFloat y;

  if ([chars length] != 1 || ([event modifierFlags] & (NSShiftKeyMask | NSCommandKeyMask |
                                                       NSAlternateKeyMask | NSControlKeyMask))) {
    return NO;
  }
  switch ([chars characterAtIndex:0]) {
    /* A page keeps one row of the last one in view, for context. */
    case NSPageUpFunctionKey:
      y = NSMinY(visible) - NSHeight(visible) + [table rowHeight];
      break;
    case NSPageDownFunctionKey:
      y = NSMaxY(visible) - [table rowHeight];
      break;
    case NSHomeFunctionKey:
      y = NSMinY([table bounds]);
      break;
    case NSEndFunctionKey:
      y = NSMaxY([table bounds]) - NSHeight(visible);
      break;
    default:
      return NO;
  }
  /* A table shorter than its view stays at its top. */
  y = MAX(MIN(y, NSMaxY([table bounds]) - NSHeight(visible)), NSMinY([table bounds]));
  [table scrollPoint:NSMakePoint(NSMinX(visible), y)];
  return YES;
}

/* The width that shows every cell of the column whole. */
static CGFloat GBFittingWidth(NSTableView *table, NSInteger column)
{
  NSTableColumn *tableColumn = [[table tableColumns] objectAtIndex:column];
  id delegate = [table delegate];
  CGFloat width = [[tableColumn headerCell] cellSize].width;
  NSInteger row;

  if ([delegate respondsToSelector:@selector(tableView:sizeToFitWidthOfColumn:)]) {
    return [delegate tableView:table sizeToFitWidthOfColumn:column];
  }
  for (row = 0; row < [table numberOfRows]; row++) {
    /* What the column gives a row beside its cell: the spacing, and in an
     * outline the indentation and the disclosure triangle. */
    CGFloat margin =
        NSWidth([table rectOfColumn:column]) - NSWidth([table frameOfCellAtColumn:column row:row]);

    width = MAX(width, [GBPreparedCell(table, column, row) cellSize].width + margin);
  }
  return ceil(width);
}

@implementation NSTableView (GBNavigation)

+ (void)load
{
  GBSwizzleMethod(objc_getClass("NSTableView"), @selector(keyDown:), @selector(gb_tableKeyDown:));
  GBSwizzleMethod(objc_getClass("NSTableView"), @selector(mouseDown:), @selector(gb_tableMouseDown:));
  GBSwizzleMethod(objc_getClass("NSTableHeaderView"), @selector(mouseDown:), @selector(gb_headerMouseDown:));
  GBSwizzleMethod(objc_getClass("NSOutlineView"), @selector(keyDown:), @selector(gb_outlineKeyDown:));
}

- (void)gb_tableKeyDown:(NSEvent *)event
{
  if (GBScrollByKey(self, event) || GBTypeSelect(self, event)) {
    return;
  }
  [self gb_tableKeyDown:event];
}

/* The table fills its clip view below the last row, so it gets that click
 * too; Shift and Command clicks there keep the selection, as they extend it. */
- (void)gb_tableMouseDown:(NSEvent *)event
{
  NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];

  if ([self rowAtPoint:p] < 0 &&
      ([event modifierFlags] & (NSShiftKeyMask | NSCommandKeyMask)) == 0) {
    [self deselectAll:self];
  }
  [self gb_tableMouseDown:event];
}

@end

@implementation NSTableHeaderView (GBNavigation)

- (void)gb_headerMouseDown:(NSEvent *)event
{
  NSTableView *table = [self tableView];
  NSPoint p = [self convertPoint:[event locationInWindow] fromView:nil];
  NSInteger column = [self columnAtPoint:p];

  if ([event clickCount] == 2 && column >= 0 && [table allowsColumnResizing] &&
      p.x >= NSMaxX([self headerRectOfColumn:column]) - GBDividerReach) {
    NSTableColumn *tableColumn = [[table tableColumns] objectAtIndex:column];

    if ([tableColumn resizingMask] & NSTableColumnUserResizingMask) {
      CGFloat width = GBFittingWidth(table, column);

      [tableColumn setWidth:MIN(MAX(width, [tableColumn minWidth]), [tableColumn maxWidth])];
      return;
    }
  }
  [self gb_headerMouseDown:event];
}

@end

@implementation NSOutlineView (GBNavigation)

- (void)gb_outlineKeyDown:(NSEvent *)event
{
  NSString *chars = [event charactersIgnoringModifiers];
  unichar c = [chars length] == 1 ? [chars characterAtIndex:0] : 0;

  if (([event modifierFlags] & NSAlternateKeyMask) &&
      (c == NSLeftArrowFunctionKey || c == NSRightArrowFunctionKey)) {
    NSIndexSet *rows = [self selectedRowIndexes];
    NSMutableArray *items = [NSMutableArray array];
    NSUInteger row;
    id item;

    /* Rows move as items open and close, so take the items first. */
    for (row = [rows firstIndex]; row != NSNotFound; row = [rows indexGreaterThanIndex:row]) {
      [items addObject:[self itemAtRow:(NSInteger)row]];
    }
    for (item in items) {
      if (c == NSRightArrowFunctionKey) {
        [self expandItem:item expandChildren:YES];
      }
      else {
        [self collapseItem:item collapseChildren:YES];
      }
    }
    return;
  }
  [self gb_outlineKeyDown:event];
}

@end
