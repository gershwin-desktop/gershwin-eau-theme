#import "Eau.h"
#import "Eau+Drawings.h"

/* Private NSTableView hooks used by our drawOutlineViewRow override; these
 * exist in the gui library but have no public header. */
@interface NSTableView (EauPrivateHooks)
- (id)_objectValueForTableColumn: (NSTableColumn *)tb
			     row: (NSInteger)index;
- (void)_willDisplayCell: (NSCell *)cell
	  forTableColumn: (NSTableColumn *)tb
		     row: (NSInteger)index;
- (void)_calculatedStartingColumn: (NSInteger *)startingColumn
		      endingColumn: (NSInteger *)endingColumn
			inClipRect: (NSRect)clipRect;
@end

@interface NSCell (EauPrivateHooks)
- (void)setShowsFirstResponder: (BOOL)flag;
@end

@interface Eau(EauTable)
- (void) _eau_drawHeaderGlassInRect: (NSRect)rect flipped: (BOOL)flipped pressed: (BOOL)pressed;

@end

/* A selection is drawn in the accent colour only where typing would act on
 * it: in the key window, with the table (or an editor in it) taking the
 * keys.  Everywhere else it is grey, so the one place the
 * keyboard goes stands out, as on the reference system. */
static BOOL EauTableSelectionIsActive(NSTableView *tableView)
{
  NSWindow *window = [tableView window];
  NSResponder *responder = [window firstResponder];

  if ([window isKeyWindow] == NO)
    {
      return NO;
    }
  if (responder == tableView)
    {
      return YES;
    }
  /* A cell's editor, or a rename field placed over a row (Workspace's
   * list view), keeps the row it edits in the accent colour. */
  if ([responder isKindOfClass: [NSText class]])
    {
      id delegate = [(NSText *)responder delegate];

      return (delegate == (id)tableView
              || ([delegate isKindOfClass: [NSView class]]
                  && [(NSView *)delegate isDescendantOf: tableView]));
    }
  return NO;
}

@implementation Eau(EauTable)

/* The text colour of a selected row's cells; nil leaves the cell's own
 * colour, which is what an inactive (grey) selection shows. */
- (NSColor *) eauTextColorForSelectedRow: (NSInteger)rowIndex
                             inTableView: (NSTableView *)tableView
{
  if ([tableView isRowSelected: rowIndex] == NO
      || EauTableSelectionIsActive(tableView) == NO)
    {
      return nil;
    }
  return [self colorNamed: @"highlightedTableRowTextColor"
                    state: GSThemeNormalState];
}

- (void) eauDrawCell: (NSCell *)cell
           withFrame: (NSRect)frame
              inView: (NSTableView *)tableView
           textColor: (NSColor *)textColor
{
  NSColor *saved = nil;
  BOOL swap = (textColor != nil && [cell isKindOfClass: [NSTextFieldCell class]]);

  if (swap)
    {
      saved = [(NSTextFieldCell *)cell textColor];
      [(NSTextFieldCell *)cell setTextColor: textColor];
    }
  [cell drawWithFrame: frame inView: tableView];
  if (swap)
    {
      [(NSTextFieldCell *)cell setTextColor: saved];
    }
}

- (void) highlightTableViewSelectionInClipRect: (NSRect)clipRect
                                        inView: (NSView *)view
                              selectingColumns: (BOOL)selectingColumns
{
  NSTableView *tableView = (NSTableView *)view;
  NSString *name = EauTableSelectionIsActive(tableView)
    ? @"highlightedTableRowBackgroundColor"
    : @"inactiveHighlightedTableRowBackgroundColor";
  NSIndexSet *indexes = selectingColumns
    ? [tableView selectedColumnIndexes] : [tableView selectedRowIndexes];
  NSUInteger index;

  [[self colorNamed: name state: GSThemeNormalState] set];
  for (index = [indexes firstIndex]; index != NSNotFound;
       index = [indexes indexGreaterThanIndex: index])
    {
      NSRect rect = selectingColumns
        ? [tableView rectOfColumn: index] : [tableView rectOfRow: index];

      if (NSIntersectsRect (rect, clipRect))
        {
          NSRectFill (NSIntersectionRect (rect, clipRect));
        }
    }
}

/* The gui library's row drawing with one text colour for every selected
 * row; this one picks it by whether the selection is active. */
- (void) drawTableViewRow: (NSInteger)rowIndex
                 clipRect: (NSRect)clipRect
                   inView: (NSTableView *)tableView
{
  NSInteger editedRow = [tableView editedRow];
  NSInteger editedColumn = [tableView editedColumn];
  NSArray *tableColumns = [tableView tableColumns];
  NSColor *textColor = [self eauTextColorForSelectedRow: rowIndex
                                            inTableView: tableView];
  NSInteger startingColumn;
  NSInteger endingColumn;
  NSInteger i;

  [tableView _calculatedStartingColumn: &startingColumn
                          endingColumn: &endingColumn
                            inClipRect: clipRect];

  for (i = startingColumn; i <= endingColumn; i++)
    {
      NSTableColumn *tb = [tableColumns objectAtIndex: i];
      NSCell *cell = [tb dataCellForRow: rowIndex];
      BOOL editing = (i == editedColumn && rowIndex == editedRow);

      [tableView _willDisplayCell: cell
                   forTableColumn: tb
                              row: rowIndex];
      if (editing)
        {
          [cell _setInEditing: YES];
        }
      else
        {
          [cell setObjectValue: [tableView _objectValueForTableColumn: tb
                                                                  row: rowIndex]];
        }
      [self eauDrawCell: cell
              withFrame: [tableView frameOfCellAtColumn: i row: rowIndex]
                 inView: tableView
              textColor: editing ? nil : textColor];
      if (editing)
        {
          [cell _setInEditing: NO];
        }
    }
}


- (NSRect) tableHeaderCellDrawingRectForBounds: (NSRect)theRect
{
  NSSize borderSize;

  // This adjustment must match the drawn border
  borderSize = NSMakeSize(0, 0);

  return NSInsetRect(theRect, borderSize.width, borderSize.height);
}

- (NSTextAlignment) tableHeaderCellTextAlignment
{
  // Make table headers left-aligned instead of centered
  return NSLeftTextAlignment;
}

- (NSColor *) tableHeaderTextColorForState: (GSThemeControlState)state
{
  NSColor *color;

  if (state == GSThemeHighlightedState)
    color = [NSColor controlTextColor];
  else
    color = [NSColor controlTextColor];
  return color;
}

- (NSFont *) tableHeaderFontOfSize: (CGFloat)fontSize
{
  // Use small system font (11pt) for table headers
  return [NSFont systemFontOfSize: 11];
}

- (CGFloat) tableHeaderRowHeight
{
  // Return a smaller height (17px) for table headers to match the small font
  return 17.0;
}

/* The header strip: the theme's glass gradient with one darker line under it. */
- (void) _eau_drawHeaderGlassInRect: (NSRect)rect
                            flipped: (BOOL)flipped
                            pressed: (BOOL)pressed
{
  NSColor *basecolor = pressed
    ? [NSColor selectedControlColor]
    : [EauSafeCalibratedRGB([NSColor controlBackgroundColor]) shadowWithLevel: 0.1];
  [[self _bezelGradientWithColor: basecolor] drawInRect: rect angle: -90];

  NSBezierPath *edge = [NSBezierPath bezierPath];
  CGFloat bottomY = flipped ? NSMaxY(rect) - 0.5 : NSMinY(rect) + 0.5;
  [edge moveToPoint: NSMakePoint(NSMinX(rect), bottomY)];
  [edge lineToPoint: NSMakePoint(NSMaxX(rect), bottomY)];
  [edge setLineWidth: 1];
  [[NSColor colorWithCalibratedWhite: 0.58 alpha: 1] setStroke];
  [edge stroke];
}

- (void) drawTableCornerView: (NSView*)cornerView
                   withClip: (NSRect)aRect
{
  [self _eau_drawHeaderGlassInRect: aRect
                           flipped: [cornerView isFlipped]
                           pressed: NO];
}

- (void) drawTableHeaderCell: (NSTableHeaderCell *)cell
                   withFrame: (NSRect)cellFrame
                      inView: (NSView *)controlView
                       state: (GSThemeControlState)state
{
  BOOL flipped = [controlView isFlipped];
  BOOL pressed = (state == GSThemeHighlightedState);

  [self _eau_drawHeaderGlassInRect: cellFrame flipped: flipped pressed: pressed];

  /* A hairline between columns with a white one beside it so the divider
     reads as a groove. */
  NSBezierPath *divider = [NSBezierPath bezierPath];
  CGFloat dividerX = NSMaxX(cellFrame) - 1.5;
  [divider moveToPoint: NSMakePoint(dividerX, NSMinY(cellFrame) + 3)];
  [divider lineToPoint: NSMakePoint(dividerX, NSMaxY(cellFrame) - 3)];
  [divider setLineWidth: 1];
  [[NSColor colorWithCalibratedWhite: 0.68 alpha: 1] setStroke];
  [divider stroke];
  NSBezierPath *highlight = [NSBezierPath bezierPath];
  [highlight moveToPoint: NSMakePoint(dividerX + 1, NSMinY(cellFrame) + 3)];
  [highlight lineToPoint: NSMakePoint(dividerX + 1, NSMaxY(cellFrame) - 3)];
  [highlight setLineWidth: 1];
  [[NSColor colorWithCalibratedWhite: 1.0 alpha: 0.8] setStroke];
  [highlight stroke];
}

/* GNUstep's default row drawing calls the delegate's willDisplayCell before
 * setObjectValue:, so a title a delegate installs in willDisplayCell is
 * wiped by the data source value and the row renders empty (apps written
 * against macOS semantics set cell content in willDisplayCell). Setting the
 * content first and calling the delegate last restores that order without
 * patching the gui library.
 * TODO: Upstream to GNUstep - GSTheme's table/outline row drawing should call
 * setObjectValue: before the delegate's willDisplayCell:, as Cocoa does. */
- (void) drawOutlineViewRow: (NSInteger)rowIndex
		    clipRect: (NSRect)clipRect
		      inView: (NSOutlineView *)outlineView
{
  NSInteger editedRow = [outlineView editedRow];
  NSInteger editedColumn = [outlineView editedColumn];
  NSArray *tableColumns = [outlineView tableColumns];
  NSInteger numberOfRows = [outlineView numberOfRows];
  NSInteger startingColumn;
  NSInteger endingColumn;
  NSRect drawingRect;
  NSInteger i;
  NSTableColumn *outlineTableColumn = [outlineView outlineTableColumn];
  NSColor *selectedTextColor = [self eauTextColorForSelectedRow: rowIndex
                                                    inTableView: outlineView];

  if (rowIndex >= numberOfRows)
    {
      return;
    }

  [outlineView _calculatedStartingColumn: &startingColumn
			    endingColumn: &endingColumn
			      inClipRect: clipRect];

  for (i = startingColumn; i <= endingColumn; i++)
    {
      id item = [outlineView itemAtRow: rowIndex];
      NSTableColumn *tb = [tableColumns objectAtIndex: i];
      NSCell *cell = [outlineView preparedCellAtColumn: i row: rowIndex];
      BOOL editing = (i == editedColumn && rowIndex == editedRow);

      /* Content first, then the delegate's customizations. While editing,
       * leave the cell alone so it keeps the editor's value. */
      if (!editing)
        {
          id value = [outlineView _objectValueForTableColumn: tb
							 row: rowIndex];
          [cell setObjectValue: value];
        }
      [outlineView _willDisplayCell: cell
		     forTableColumn: tb
				row: rowIndex];

      if (editing)
        {
          [cell _setInEditing: YES];
          [cell setShowsFirstResponder: YES];
        }

      drawingRect = [outlineView frameOfCellAtColumn: i
						 row: rowIndex];

      if (tb == outlineTableColumn)
        {
          drawingRect = [self drawOutlineCell: tb
				  outlineView: outlineView
					 item: item
				  drawingRect: drawingRect
				     rowIndex: rowIndex];
        }

      [self eauDrawCell: cell
              withFrame: drawingRect
                 inView: outlineView
              textColor: editing ? nil : selectedTextColor];

      if (editing)
        {
          [cell _setInEditing: NO];
          [cell setShowsFirstResponder: NO];
        }
    }
}

@end
