/* GBFileDialogChrome.m - sidebar, folder popup, history, column/list views
 * around the stock open/save panel
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* dladdr() is a GNU extension in glibc's <dlfcn.h>. */
#ifndef _GNU_SOURCE
#define _GNU_SOURCE 1
#endif
#include <dlfcn.h>

#import "GBFileDialogChrome.h"
#import "GBFileDialogDefaults.h"
#import "GBTheme.h"
#import "GBThemeHooks+Sheet.h"
#import "GBFileListing.h"
#import "GBPathTypeahead.h"

/* Layout constants for the whole dialog; the bundle may not import the
 * theme's metrics, so they live here. */
/* Spacing follows the Gershwin appearance metrics (AppearanceMetrics.h in
 * the theme); the bundle may not import it, so the values are inlined. */
static const CGFloat kSideMargin = 24.0;
static const CGFloat kTopMargin = 15.0;
static const CGFloat kBottomMargin = 20.0;
static const CGFloat kSpace8 = 8.0;
static const CGFloat kSpace12 = 12.0;
static const CGFloat kSpace16 = 16.0;
static const CGFloat kButtonHeight = 20.0;
static const CGFloat kButtonMinWidth = 100.0;
static const CGFloat kFieldHeight = 22.0;
static const CGFloat kSidebarWidth = 150.0;
/* Bottom strip: buttons on the bottom margin, the name row 16 above them. */
static const CGFloat kNameRowY = kBottomMargin + kButtonHeight + kSpace16;
static const CGFloat kBottomHeight = kNameRowY + kFieldHeight + kSpace16;
/* An open panel has no name to type: only the button row remains. */
static const CGFloat kOpenBottomHeight = kNameRowY;
static const CGFloat kToolbarHeight = kTopMargin + kFieldHeight + kSpace12;
static const CGFloat kIconSize = 16.0;
static const CGFloat kExpandedWidth = 760.0;
static const CGFloat kCompactWidth = 480.0;
static const CGFloat kExpandedHeight = 440.0;
static const CGFloat kExpandedMinWidth = 480.0;
static const CGFloat kExpandedMinHeight = 320.0;
static const CGFloat kCompactTopHeight = 37.0;
static const CGFloat kDisclosureSize = 22.0;

/* Remembered across launches: the save panel opens the way it was left. */
static NSString *const kExpandedDefault = @"GBFilePanelExpanded";


/* The segments of the view control, left to right. */
enum { kViewList = 0, kViewColumns = 1 };

/* A glyph shipped in the bundle's resources.  +bundleForClass: names the
 * wrong bundle for classes loaded into an application, so the bundle is
 * found from where this code was loaded. */
static NSImage *GBGlyph(NSString *name)
{
  static NSBundle *bundle;
  if (bundle == nil)
    {
      Dl_info info;
      if (dladdr((const void *)&GBGlyph, &info) != 0 && info.dli_fname != NULL)
        {
          NSString *binary = [NSString stringWithUTF8String: info.dli_fname];
          bundle = [NSBundle bundleWithPath: [binary stringByDeletingLastPathComponent]];
        }
    }
  NSString *path = [bundle pathForResource: name ofType: @"tiff"];
  return path == nil ? nil : [[NSImage alloc] initByReferencingFile: path];
}

/* Sizes in the 1000-based units the file manager shows. */
static NSString *GBReadableSize(unsigned long long bytes)
{
  if (bytes < 1000)
    {
      return [NSString stringWithFormat: @"%llu B", bytes];
    }
  double v = (double)bytes;
  NSArray *units = @[@"KB", @"MB", @"GB", @"TB"];
  NSString *unit = @"";
  for (unit in units)
    {
      v /= 1000.0;
      if (v < 1000.0)
        {
          break;
        }
    }
  return [NSString stringWithFormat: v < 10 ? @"%.1f %@" : @"%.0f %@", v, unit];
}

@interface GBSidebarRow : NSObject
@property (nonatomic, copy) NSString *title;
@property (nonatomic, copy) NSString *path;      /* nil for a section header */
@end
@implementation GBSidebarRow
@end

/* A text cell with an icon at its left and 8 pt (the metrics' space between
 * an icon and its label) before the text.  The stock button cell leaves about
 * 3 and offers no way to change it. */
@interface GBIconTitleCell : NSTextFieldCell
/* Not retained: cells are copied bit for bit (NSCopyObject), which would
 * release a retained icon once for every copy.  The table sets it for each
 * row just before drawing it, from an image the caller keeps alive. */
@property (nonatomic, unsafe_unretained) NSImage *icon;
@end

@implementation GBIconTitleCell

- (void)drawInteriorWithFrame:(NSRect)frame inView:(NSView *)view
{
  if (self.icon == nil)
    {
      [super drawInteriorWithFrame: frame inView: view];
      return;
    }
  NSRect target = NSMakeRect(frame.origin.x, frame.origin.y + floor((NSHeight(frame) - kIconSize) / 2),
                             kIconSize, kIconSize);
  /* In a flipped view an image comes out upside down; it is turned over
   * around its own center. */
  [NSGraphicsContext saveGraphicsState];
  if ([view isFlipped])
    {
      NSAffineTransform *flip = [NSAffineTransform transform];
      [flip translateXBy: 0 yBy: NSMinY(target) + NSMaxY(target)];
      [flip scaleXBy: 1 yBy: -1];
      [flip concat];
    }
  [self.icon drawInRect: target fromRect: NSZeroRect operation: NSCompositeSourceOver
               fraction: [self isEnabled] ? 1.0 : 0.5];
  [NSGraphicsContext restoreGraphicsState];
  NSRect text = frame;
  text.origin.x += kIconSize + kSpace8;
  text.size.width -= kIconSize + kSpace8;
  [super drawInteriorWithFrame: text inView: view];
}

@end

/* A pop-up button's closed face draws the selected item's image where the
 * arrow goes (and upside down), so folder icons cannot be item images.  This
 * cell draws the selected folder's icon at the left of the face and makes
 * room for it, leaving the arrow alone. */
@interface GBFolderPopUpCell : NSPopUpButtonCell
@end

@implementation GBFolderPopUpCell

- (void)drawInteriorWithFrame:(NSRect)frame inView:(NSView *)view
{
  /* Title and arrow are drawn inside the frame handed to the super class. */
  NSRect textFrame = frame;
  textFrame.origin.x += kSpace8 + kIconSize;
  textFrame.size.width -= kSpace8 + kIconSize;
  [super drawInteriorWithFrame: textFrame inView: view];
  NSString *path = [[self selectedItem] representedObject];
  if (path == nil)
    {
      return;
    }
  NSImage *icon = [[[NSWorkspace sharedWorkspace] iconForFile: path] copy];
  [icon setSize: NSMakeSize(kIconSize, kIconSize)];
  NSRect target = NSMakeRect(frame.origin.x + kSpace8,
                             frame.origin.y + floor((NSHeight(frame) - kIconSize) / 2),
                             kIconSize, kIconSize);
  /* A pop-up face is drawn upside down (the theme stores its own arrow
   * artwork flipped to match), so the icon is turned over around its center. */
  NSAffineTransform *flip = [NSAffineTransform transform];
  [flip translateXBy: 0 yBy: NSMinY(target) + NSMaxY(target)];
  [flip scaleXBy: 1 yBy: -1];
  [NSGraphicsContext saveGraphicsState];
  [flip concat];
  [icon drawInRect: target fromRect: NSZeroRect operation: NSCompositeSourceOver
          fraction: [self isEnabled] ? 1.0 : 0.5];
  [NSGraphicsContext restoreGraphicsState];
}

@end

@interface GBFolderPopUpButton : NSPopUpButton
@end

@implementation GBFolderPopUpButton

+ (Class)cellClass
{
  return [GBFolderPopUpCell class];
}

@end

/* A view that draws a one pixel outline around its single subview. */
@interface GBOutlineView : NSView
@end

@implementation GBOutlineView

- (void)drawRect:(NSRect)dirty
{
  [[NSColor controlShadowColor] set];
  NSFrameRect([self bounds]);
}

@end

/* The Go to the Folder sheet hands its events to the chrome first, for
 * the grey typeahead of its path field. */
@interface GBGoToSheet : NSPanel
@property (nonatomic, weak) GBFileDialogChrome *chrome;
@end

@interface GBFileDialogChrome (GBGoToSheet)
- (BOOL)handleGoToSheetEvent:(NSEvent *)event;
@end

@implementation GBGoToSheet

- (BOOL)performKeyEquivalent:(NSEvent *)event
{
  return [_chrome handleGoToSheetEvent: event] || [super performKeyEquivalent: event];
}

- (void)sendEvent:(NSEvent *)event
{
  if ([_chrome handleGoToSheetEvent: event])
    {
      return;
    }
  [super sendEvent: event];
}

@end

@implementation GBFileDialogChrome
{
  __weak NSSavePanel *_panel;
  __weak id<GBFileDialogHost> _host;
  NSView *_topView;
  NSView *_bottomView;
  NSView *_browser;
  /* Open is pressed on a folder too: the stock panel only enables it for
   * what its browser has selected, which a folder in the list is not. */
  __weak NSButton *_okButton;
  __weak NSButton *_cancelButton;

  NSSegmentedControl *_history;
  NSSegmentedControl *_viewMode;
  NSPopUpButton *_folderPopUp;
  NSSearchField *_search;
  NSTableView *_sidebar;
  NSScrollView *_sidebarScroll;
  NSScrollView *_listScroll;
  NSTextField *_goToField;
  /* The inline Go to row of a panel that is itself a sheet, and the
   * toolbar controls it stands in for while it is shown. */
  NSView *_goToRow;
  NSArray *_goToCovered;
  /* The save panel's name as it was before a path was typed over it, put
   * back once the panel has gone to the folder typed, and the name field's
   * text at its last change. */
  NSString *_nameBeforePath;
  NSString *_lastNameText;
  /* Grey typeahead in the Go to field and in the save panel's name. */
  GBPathTypeahead *_goToTypeahead;
  GBPathTypeahead *_nameTypeahead;
  NSView *_sidebarFrame;
  NSView *_browserFrame;
  NSView *_listFrame;
  NSTableView *_list;
  NSButton *_newFolder;
  NSButton *_disclosure;
  NSTextField *_nameLabel;
  NSPopUpButton *_compactWhere;
  NSView *_form;
  BOOL _expanded;
  CGFloat _bottomHeight;

  NSMutableArray *_rows;
  NSTimer *_slideTimer;
  NSDate *_slideStart;
  NSTimeInterval _slideDuration;
  NSRect _slideFrom;
  NSRect _slideTo;
  NSSize _slideSavedContentSize;
  CGFloat _expandedWidth;
  NSSize _slideSavedMinSize;
  BOOL _slideToExpanded;
  NSMutableDictionary *_icons;
  NSMutableArray *_back;
  NSMutableArray *_forward;
  NSString *_directory;
  BOOL _navigatingHistory;

  GBFileListing *_listing;
  NSArray *_entries;
  /* The widths the list's columns are made with, by identifier. */
  NSMutableDictionary *_columnWidths;
}

- (instancetype)initWithPanel:(NSSavePanel *)panel
                         host:(id<GBFileDialogHost>)host
                      topView:(NSView *)topView
                   bottomView:(NSView *)bottomView
                      browser:(NSView *)browser
                         form:(NSView *)form
                     okButton:(NSButton *)okButton
{
  if ((self = [super init]))
    {
      _panel = panel;
      _host = host;
      _topView = topView;
      _bottomView = bottomView;
      _browser = browser;
      _okButton = okButton;
      _icons = [NSMutableDictionary dictionary];
      _expandedWidth = kExpandedWidth;
      _back = [NSMutableArray array];
      _forward = [NSMutableArray array];
      _listing = [[GBFileListing alloc] init];
      _entries = [NSArray array];
      _form = form;
      if (![panel isKindOfClass: [NSOpenPanel class]])
        {
          _nameTypeahead = [[GBPathTypeahead alloc] initWithControl: (NSControl *)form];
        }
      [panel setMinSize: NSMakeSize(100, 100)];
      [panel setContentSize: NSMakeSize(kExpandedWidth, kExpandedHeight)];
      [self installWithForm: form okButton: okButton];
      /* An open panel always shows the browser: there is nothing to type. */
      BOOL save = ![panel isKindOfClass: [NSOpenPanel class]];
      BOOL expanded = !save || [[NSUserDefaults standardUserDefaults] boolForKey: kExpandedDefault];
      [self setExpanded: expanded];
    }
  return self;
}

#pragma mark - Layout

/* One thin outline around each content area, so the sidebar, the browser
 * and the list read as the same kind of surface. */
- (NSView *)outlineAroundView:(NSView *)view frame:(NSRect)frame autoresizingMask:(NSUInteger)mask
{
  GBOutlineView *outline = [[GBOutlineView alloc] initWithFrame: frame];
  [outline setAutoresizingMask: mask];
  [view setFrame: NSInsetRect([outline bounds], 1, 1)];
  [view setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [outline addSubview: view];
  return outline;
}

- (NSButton *)pushButton:(NSString *)title action:(SEL)action
{
  NSButton *b = [[NSButton alloc] initWithFrame: NSMakeRect(0, 0, kButtonMinWidth, kButtonHeight)];
  [b setBezelStyle: NSRoundedBezelStyle];
  [b setTitle: title];
  [b setTarget: self];
  [b setAction: action];
  return b;
}

- (void)installWithForm:(NSView *)form okButton:(NSButton *)okButton
{
  NSSize size = [[_panel contentView] frame].size;
  BOOL save = ![_panel isKindOfClass: [NSOpenPanel class]];
  _bottomHeight = save ? kBottomHeight : kOpenBottomHeight;
  CGFloat topHeight = size.height - _bottomHeight;

  /* The stock top view keeps a shifted bounds origin; drop it so every
   * frame below is in plain view coordinates. */
  [_topView setFrame: NSMakeRect(0, _bottomHeight, size.width, topHeight)];
  [_topView setBounds: NSMakeRect(0, 0, size.width, topHeight)];
  [_bottomView setFrame: NSMakeRect(0, 0, size.width, _bottomHeight)];
  [_bottomView setBounds: NSMakeRect(0, 0, size.width, _bottomHeight)];

  /* The stock icon, title and separator give way to the toolbar; they stay
   * in the hierarchy because the panel still addresses the title field. */
  NSEnumerator *e = [[_topView subviews] objectEnumerator];
  NSView *v;
  while ((v = [e nextObject]) != nil)
    {
      if (v != _browser)
        {
          [v setHidden: YES];
        }
    }

  /* Bottom row: name field across, New Folder left, Cancel and OK right. */
  NSMutableArray *buttons = [NSMutableArray array];
  e = [[_bottomView subviews] objectEnumerator];
  while ((v = [e nextObject]) != nil)
    {
      if (v == form || v == okButton)
        {
          continue;
        }
      if ([v isKindOfClass: [NSButton class]])
        {
          if ([(NSButton *)v tag] == NSFileHandlingPanelCancelButton)
            {
              [buttons addObject: v];
            }
          else
            {
              [v setHidden: YES];
            }
        }
    }
  NSButton *cancel = [buttons firstObject];
  _cancelButton = cancel;

  /* The form's own title is drawn off the text's baseline in some themes;
   * the label is a separate field and the form shows only the entry. */
  _nameLabel = [[NSTextField alloc] initWithFrame: NSZeroRect];
  [_nameLabel setBezeled: NO];
  [_nameLabel setDrawsBackground: NO];
  [_nameLabel setEditable: NO];
  [_nameLabel setSelectable: NO];
  [_nameLabel setAlignment: NSRightTextAlignment];
  [_nameLabel setAutoresizingMask: NSViewMaxXMargin];
  [_bottomView addSubview: _nameLabel];
  [self nameFieldLabelDidChange];
  [form setAutoresizingMask: NSViewWidthSizable];
  [form setHidden: !save];
  [_nameLabel setHidden: !save];

  [okButton setFrame: NSMakeRect(size.width - kSideMargin - kButtonMinWidth, kBottomMargin,
                                 kButtonMinWidth, kButtonHeight)];
  [cancel setFrame: NSMakeRect(NSMinX([okButton frame]) - kSpace12 - kButtonMinWidth, kBottomMargin,
                               kButtonMinWidth, kButtonHeight)];

  _newFolder = [self pushButton: NSLocalizedString(@"New Folder", @"") action: @selector(newFolder:)];
  [_newFolder setFrame: NSMakeRect(kSideMargin, kBottomMargin, kButtonMinWidth, kButtonHeight)];
  [_newFolder setAutoresizingMask: NSViewMaxXMargin];
  [_newFolder setHidden: ![_panel canCreateDirectories]];
  [_bottomView addSubview: _newFolder];

  /* Toolbar. */
  CGFloat top = topHeight - kToolbarHeight;
  CGFloat y = topHeight - kTopMargin - kFieldHeight;
  CGFloat x = kSideMargin;

  _history = [[NSSegmentedControl alloc] initWithFrame: NSMakeRect(x, y, 64, kFieldHeight)];
  [_history setSegmentCount: 2];
  [_history setImage: GBGlyph(@"GWToolbarBack") forSegment: 0];
  [_history setImage: GBGlyph(@"GWToolbarForward") forSegment: 1];
  [_history setWidth: 30 forSegment: 0];
  [_history setWidth: 30 forSegment: 1];
  [[_history cell] setTrackingMode: NSSegmentSwitchTrackingMomentary];
  [_history setTarget: self];
  [_history setAction: @selector(historyClicked:)];
  [_history setAutoresizingMask: NSViewMinYMargin];
  /* Fitted to its two segments, so that each glyph sits in the middle of an
   * equal half (a wider frame gives the extra width to the last segment). */
  [_history sizeToFit];
  NSRect hf = [_history frame];
  hf.size.height = kFieldHeight;
  [_history setFrame: hf];
  [_topView addSubview: _history];
  x = NSMaxX([_history frame]) + kSpace12;

  _viewMode = [[NSSegmentedControl alloc] initWithFrame: NSMakeRect(x, y, 64, kFieldHeight)];
  [_viewMode setSegmentCount: 2];
  [_viewMode setImage: GBGlyph(@"GWToolbarListView") forSegment: kViewList];
  [_viewMode setImage: GBGlyph(@"GWToolbarColumnView") forSegment: kViewColumns];
  [_viewMode setWidth: 30 forSegment: kViewList];
  [_viewMode setWidth: 30 forSegment: kViewColumns];
  [[_viewMode cell] setTrackingMode: NSSegmentSwitchTrackingSelectOne];
  [_viewMode setSelectedSegment: kViewList];
  [_viewMode setTarget: self];
  [_viewMode setAction: @selector(viewModeClicked:)];
  [_viewMode setAutoresizingMask: NSViewMinYMargin];
  [_viewMode sizeToFit];
  NSRect vf = [_viewMode frame];
  vf.size.height = kFieldHeight;
  [_viewMode setFrame: vf];
  [_topView addSubview: _viewMode];
  x = NSMaxX([_viewMode frame]) + kSpace12;

  CGFloat searchWidth = 160;
  _search = [[NSSearchField alloc] initWithFrame:
    NSMakeRect(size.width - kSideMargin - searchWidth, y, searchWidth, kFieldHeight)];
  [_search setTarget: self];
  [_search setAction: @selector(searchChanged:)];
  [_search setAutoresizingMask: NSViewMinXMargin | NSViewMinYMargin];
  [_topView addSubview: _search];

  _folderPopUp = [[GBFolderPopUpButton alloc] initWithFrame:
    NSMakeRect(x, y, NSMinX([_search frame]) - kSpace12 - x, kFieldHeight) pullsDown: NO];
  [_folderPopUp setTarget: self];
  [_folderPopUp setAction: @selector(folderPicked:)];
  [_folderPopUp setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
  [_topView addSubview: _folderPopUp];

  if (save)
    {
      _disclosure = [[NSButton alloc] initWithFrame:
        NSMakeRect(size.width - kSideMargin - kDisclosureSize,
                   kNameRowY, kDisclosureSize, kFieldHeight)];
      [_disclosure setBezelStyle: NSRoundedDisclosureBezelStyle];
      [_disclosure setButtonType: NSPushOnPushOffButton];
      [_disclosure setTitle: @""];
      [_disclosure setTarget: self];
      [_disclosure setAction: @selector(disclosureClicked:)];
      [_disclosure setAutoresizingMask: NSViewMinXMargin];
      [_bottomView addSubview: _disclosure];

      /* Same job as the toolbar's folder popup, in the compact layout. */
      _compactWhere = [[GBFolderPopUpButton alloc] initWithFrame:
        NSMakeRect(kSideMargin, topHeight - kTopMargin - kFieldHeight,
                   size.width - 2 * kSideMargin, kFieldHeight) pullsDown: NO];
      [_compactWhere setTarget: self];
      [_compactWhere setAction: @selector(folderPicked:)];
      [_compactWhere setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
      [_topView addSubview: _compactWhere];
    }

  /* Sidebar. */
  NSRect contentArea = NSMakeRect(0, 0, size.width, top);
  _sidebar = [[NSTableView alloc] initWithFrame: NSZeroRect];
  NSTableColumn *col = [[NSTableColumn alloc] initWithIdentifier: @"place"];
  [col setEditable: NO];
  [col setDataCell: [self iconAndTitleCell]];
  [_sidebar addTableColumn: col];
  [_sidebar setHeaderView: nil];
  [_sidebar setUsesAlternatingRowBackgroundColors: NO];
  [_sidebar setDataSource: self];
  [_sidebar setDelegate: self];
  [_sidebar setAllowsEmptySelection: YES];
  /* 22 pt pitch like every list: the spacing is folded into the rows.  The
   * 8 pt column spacing is the same as the file list's, which puts the icons
   * the same distance from the left border. */
  [_sidebar setIntercellSpacing: NSMakeSize(kSpace8, 0)];
  [_sidebar setRowHeight: 22];
  [_sidebar setTarget: self];
  [_sidebar setAction: @selector(sidebarClicked:)];

  _sidebarScroll = [[NSScrollView alloc] initWithFrame: NSZeroRect];
  [_sidebarScroll setHasVerticalScroller: YES];
  [_sidebarScroll setAutohidesScrollers: YES];
  [_sidebarScroll setBorderType: NSNoBorder];
  [_sidebarScroll setDocumentView: _sidebar];
  _sidebarFrame = [self outlineAroundView: _sidebarScroll
                                    frame: NSMakeRect(kSideMargin, 0, kSidebarWidth, contentArea.size.height)
                         autoresizingMask: NSViewHeightSizable | NSViewMaxXMargin];
  [_topView addSubview: _sidebarFrame];

  /* Content: column browser and list share the same frame. */
  NSRect content = NSMakeRect(kSideMargin + kSidebarWidth + kSpace12, 0,
                             size.width - 2 * kSideMargin - kSidebarWidth - kSpace12,
                             contentArea.size.height);
  /* Column titles would only repeat the folder popup and leave an empty strip. */
  [(NSBrowser *)_browser setTitled: NO];
  [_browser removeFromSuperview];
  _browserFrame = [self outlineAroundView: _browser frame: content
                         autoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [_topView addSubview: _browserFrame];

  _list = [[NSTableView alloc] initWithFrame: NSZeroRect];
  _columnWidths = [NSMutableDictionary dictionary];
  NSArray *specs = @[@[@"name", @"Name", @210], @[@"date", @"Date Modified", @128],
                     @[@"size", @"Size", @56], @[@"kind", @"Kind", @104]];
  NSUInteger i;
  for (i = 0; i < [specs count]; i++)
    {
      NSArray *s = [specs objectAtIndex: i];
      NSTableColumn *c = [[NSTableColumn alloc] initWithIdentifier: [s objectAtIndex: 0]];
      [[c headerCell] setStringValue: NSLocalizedString([s objectAtIndex: 1], @"")];
      [c setWidth: [[s objectAtIndex: 2] doubleValue]];
      [_columnWidths setObject: [s objectAtIndex: 2] forKey: [s objectAtIndex: 0]];
      [c setMinWidth: 40];
      [c setEditable: NO];
      /* Only the name takes up what the window gains or loses; date, size and
       * kind keep room for their longest text. */
      [c setResizingMask: [[s objectAtIndex: 0] isEqual: @"name"]
        ? (NSTableColumnAutoresizingMask | NSTableColumnUserResizingMask)
        : NSTableColumnUserResizingMask];
      if ([[s objectAtIndex: 0] isEqual: @"name"])
        {
          [c setDataCell: [self iconAndTitleCell]];
        }
      if ([[s objectAtIndex: 0] isEqual: @"size"])
        {
          [[c dataCell] setAlignment: NSRightTextAlignment];
          [[c headerCell] setAlignment: NSRightTextAlignment];
        }
      [_list addTableColumn: c];
    }
  [_list setDataSource: self];
  [_list setDelegate: self];
  [_list setAllowsMultipleSelection: NO];
  [_list setColumnAutoresizingStyle: NSTableViewUniformColumnAutoresizingStyle];
  /* Room between a right-aligned column and the one after it. */
  [_list setIntercellSpacing: NSMakeSize(kSpace8, 2)];
  [_list setTarget: self];
  [_list setAction: @selector(listClicked:)];
  [_list setDoubleAction: @selector(listDoubleClicked:)];
  _listScroll = [[NSScrollView alloc] initWithFrame: NSZeroRect];
  [_listScroll setHasVerticalScroller: YES];
  [_listScroll setAutohidesScrollers: YES];
  [_listScroll setBorderType: NSNoBorder];
  [_listScroll setDocumentView: _list];
  _listFrame = [self outlineAroundView: _listScroll frame: content
                      autoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [_listFrame setHidden: YES];
  [_topView addSubview: _listFrame];

  [self reloadSidebar];
}

#pragma mark - Icons

/* A cell that shows an icon at the left of its title; the table fills in
 * both for each row as it draws. */
- (GBIconTitleCell *)iconAndTitleCell
{
  GBIconTitleCell *cell = [[GBIconTitleCell alloc] initTextCell: @""];
  [cell setBordered: NO];
  [cell setAlignment: NSLeftTextAlignment];
  [cell setLineBreakMode: NSLineBreakByTruncatingTail];
  return cell;
}

/* The workspace icon for a path, at list size.  The cells do not retain
 * their icon, so the images are kept here while the folder is shown. */
- (NSImage *)iconForPath:(NSString *)path
{
  NSImage *icon = [_icons objectForKey: path];
  if (icon == nil)
    {
      icon = [[[NSWorkspace sharedWorkspace] iconForFile: path] copy];
      [icon setSize: NSMakeSize(kIconSize, kIconSize)];
      [_icons setObject: icon forKey: path];
    }
  return icon;
}

#pragma mark - Sidebar

/* Where removable volumes appear; the same places the file manager lists. */
static NSArray *GBVolumeMountRoots(void)
{
  NSString *user = NSUserName();
  NSMutableArray *roots = [NSMutableArray arrayWithObjects: @"/media", @"/Volumes", nil];
  if ([user length] > 0)
    {
      [roots addObject: [@"/run/media" stringByAppendingPathComponent: user]];
      [roots addObject: [@"/media" stringByAppendingPathComponent: user]];
    }
  return roots;
}

/* Mounted volumes under the mount roots, by name.  A directory on the same
 * device as its parent has nothing mounted on it and is skipped. */
static NSArray *GBMountedVolumePaths(void)
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSMutableArray *volumes = [NSMutableArray array];
  NSString *root;
  for (root in GBVolumeMountRoots())
    {
      NSDictionary *rootAttrs = [fm attributesOfItemAtPath: root error: NULL];
      NSString *name;
      for (name in [fm contentsOfDirectoryAtPath: root error: NULL])
        {
          NSString *path = [root stringByAppendingPathComponent: name];
          NSDictionary *attrs = [fm attributesOfItemAtPath: path error: NULL];
          if ([name hasPrefix: @"."] || ![[attrs fileType] isEqual: NSFileTypeDirectory] ||
              [[attrs objectForKey: NSFileSystemNumber] isEqual:
                [rootAttrs objectForKey: NSFileSystemNumber]] ||
              [volumes containsObject: path])
            {
              continue;
            }
          [volumes addObject: path];
        }
    }
  [volumes sortUsingComparator: ^NSComparisonResult(NSString *a, NSString *b) {
    return [[a lastPathComponent] caseInsensitiveCompare: [b lastPathComponent]];
  }];
  return volumes;
}

/* The same groups, order and names as the file manager's sidebar. */
- (void)reloadSidebar
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSMutableArray *rows = [NSMutableArray array];
  NSString *home = NSHomeDirectory();
  void (^header)(NSString *) = ^(NSString *t) {
    GBSidebarRow *r = [[GBSidebarRow alloc] init];
    r.title = t;
    [rows addObject: r];
  };
  void (^place)(NSString *, NSString *) = ^(NSString *t, NSString *p) {
    GBSidebarRow *r = [[GBSidebarRow alloc] init];
    r.title = t;
    r.path = p;
    [rows addObject: r];
  };
  BOOL (^isDirectory)(NSString *) = ^BOOL(NSString *p) {
    BOOL dir = NO;
    return [fm fileExistsAtPath: p isDirectory: &dir] && dir;
  };

  /* The home folder and the folders in it are the places one saves to;
   * where the home folder lives is no concern of the dialog. */
  header(NSLocalizedString(@"Places", @""));
  place(NSUserName(), home);
  NSString *name;
  for (name in @[@"Applications", @"Documents", @"Downloads", @"Music", @"Pictures", @"Videos"])
    {
      NSString *p = [home stringByAppendingPathComponent: name];
      if (isDirectory(p))
        {
          place(NSLocalizedString(name, @""), p);
        }
    }

  NSMutableArray *domains = [NSMutableArray array];
  for (name in @[@"Local", @"Network", @"System"])
    {
      if (isDirectory([@"/" stringByAppendingString: name]))
        {
          [domains addObject: name];
        }
    }
  if ([domains count] > 0)
    {
      header(NSLocalizedString(@"Domains", @""));
      for (name in domains)
        {
          place(NSLocalizedString(name, @""), [@"/" stringByAppendingString: name]);
        }
    }

  NSArray *volumes = GBMountedVolumePaths();
  if ([volumes count] > 0)
    {
      header(NSLocalizedString(@"Volumes", @""));
      NSString *vol;
      for (vol in volumes)
        {
          place([vol lastPathComponent], vol);
        }
    }
  _rows = rows;
  [_sidebar reloadData];
  [self selectSidebarRowForDirectory];
}

- (void)selectSidebarRowForDirectory
{
  NSUInteger i;
  for (i = 0; i < [_rows count]; i++)
    {
      GBSidebarRow *r = [_rows objectAtIndex: i];
      if (r.path != nil && [r.path isEqual: _directory])
        {
          [_sidebar selectRowIndexes: [NSIndexSet indexSetWithIndex: i] byExtendingSelection: NO];
          return;
        }
    }
  [_sidebar deselectAll: nil];
}

- (void)sidebarClicked:(id)sender
{
  NSInteger row = [_sidebar clickedRow];
  if (row < 0 || (NSUInteger)row >= [_rows count])
    {
      return;
    }
  NSString *path = ((GBSidebarRow *)[_rows objectAtIndex: row]).path;
  if (path != nil)
    {
      [_host gbNavigateToDirectory: path];
    }
}

#pragma mark - State from the panel

- (void)settingsDidChange
{
  [self reloadList];
}

- (void)directoryDidChange
{
  NSString *dir = [_host gbCurrentDirectory];
  if (dir == nil || [dir isEqual: _directory])
    {
      return;
    }
  if (_directory != nil && !_navigatingHistory)
    {
      [_back addObject: _directory];
      [_forward removeAllObjects];
    }
  _directory = [dir copy];
  [_nameTypeahead setBaseDirectory: _directory];
  [_goToTypeahead setBaseDirectory: _directory];
  [_icons removeAllObjects];
  [self refreshFolderPopUp];
  [self selectSidebarRowForDirectory];
  [_listing setDirectory: _directory];
  [self reloadList];
  [self updateHistoryButtons];
  [self focusFilesIfFocusHidden];
}

- (void)fillFolderPopUp:(NSPopUpButton *)popUp
{
  [popUp removeAllItems];
  NSArray *comps = [GBFileListing pathComponentsForPath: _directory];
  NSUInteger i;
  for (i = 0; i < [comps count]; i++)
    {
      NSString *p = [comps objectAtIndex: i];
      [popUp addItemWithTitle: [GBFileListing displayNameForPath: p]];
      NSMenuItem *item = (NSMenuItem *)[popUp lastItem];
      [item setRepresentedObject: p];
    }
  [popUp selectItemAtIndex: 0];
}

- (void)refreshFolderPopUp
{
  [self fillFolderPopUp: _folderPopUp];
  [self fillFolderPopUp: _compactWhere];
}

- (void)updateHistoryButtons
{
  [_history setEnabled: [_back count] > 0 forSegment: 0];
  [_history setEnabled: [_forward count] > 0 forSegment: 1];
}

/* The button keeps its right edge and grows to the left for a long title,
 * and Cancel moves along. */
- (void)okButtonTitleDidChange
{
  NSRect ok = [_okButton frame];
  NSRect cancel = [_cancelButton frame];
  CGFloat width = MAX(kButtonMinWidth, ceil([[_okButton cell] cellSize].width));
  ok.origin.x = NSMaxX(ok) - width;
  ok.size.width = width;
  cancel.origin.x = NSMinX(ok) - kSpace12 - NSWidth(cancel);
  [_okButton setFrame: ok];
  [_cancelButton setFrame: cancel];
  [_bottomView setNeedsDisplay: YES];
}

#pragma mark - Accessory view

/* The stock panel puts an accessory view 4 pt from its neighbors.  The
 * dialog spaces its parts 16 pt apart, so the view moves down to rest on
 * the bottom strip (which already keeps 16 pt above the name row) and the
 * panel grows by the 8 pt the stock padding was short of above it. */
- (void)accessoryViewDidChange
{
  NSView *accessory = [_panel accessoryView];
  if (accessory == nil)
    {
      return;
    }
  NSSize size = [[_panel contentView] frame].size;
  NSSize minSize = [_panel minSize];
  [_topView setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];
  [_panel setContentSize: NSMakeSize(size.width, size.height + kSpace8)];
  [_topView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  [_panel setMinSize: NSMakeSize(minSize.width, minSize.height + kSpace8)];
  [accessory setFrameOrigin: NSMakePoint(NSMinX([accessory frame]), _bottomHeight)];
}

#pragma mark - Name row

/* Puts the stock form's title into the separate label and lays the row out:
 * label, 8 pt, entry, 12 pt, disclosure button. */
- (void)nameFieldLabelDidChange
{
  NSFormCell *cell = [(NSForm *)_form cellAtIndex: 0];
  NSString *title = [cell title];
  if ([title length] > 0)
    {
      [_nameLabel setStringValue: title];
      [cell setTitle: @""];
      [cell setTitleWidth: 0];
    }
  [_nameLabel sizeToFit];
  CGFloat labelWidth = ceil(NSWidth([_nameLabel frame]));
  CGFloat labelHeight = ceil(NSHeight([_nameLabel frame]));
  [_nameLabel setFrame: NSMakeRect(kSideMargin, kNameRowY + floor((kFieldHeight - labelHeight) / 2),
                                   labelWidth, labelHeight)];

  CGFloat width = [[_panel contentView] frame].size.width;
  CGFloat x = kSideMargin + labelWidth + kSpace8;
  BOOL save = ![_panel isKindOfClass: [NSOpenPanel class]];
  CGFloat right = width - kSideMargin - (save ? kDisclosureSize + kSpace12 : 0);
  /* The form cell draws its bezel 3 pt in from its left edge. */
  x -= 3;
  [_form setFrame: NSMakeRect(x, kNameRowY, right - x, kFieldHeight)];
  [(NSForm *)_form setCellSize: NSMakeSize(right - x, kFieldHeight)];
  [(NSForm *)_form setEntryWidth: right - x];
}

#pragma mark - Keyboard

/* Command-Shift shortcuts for places, the same letters as the file manager's
 * Go menu; nil for a letter that is not a place. */
static NSString *GBPlaceForShortcut(NSString *key)
{
  NSString *home = NSHomeDirectory();
  NSDictionary *places = @{
    @"o": [home stringByAppendingPathComponent: @"Documents"],
    @"d": [home stringByAppendingPathComponent: @"Desktop"],
    @"l": [home stringByAppendingPathComponent: @"Downloads"],
    @"m": [home stringByAppendingPathComponent: @"Music"],
    @"p": [home stringByAppendingPathComponent: @"Pictures"],
    @"v": [home stringByAppendingPathComponent: @"Videos"],
    @"h": home,
    @"c": @"/",
    @"k": @"/Network",
    @"u": @"/System/Applications/Utilities",
  };
  if ([key isEqual: @"a"])
    {
      NSArray *apps = NSSearchPathForDirectoriesInDomains(NSApplicationDirectory, NSSystemDomainMask, YES);
      return [apps firstObject];
    }
  return [places objectForKey: key];
}

/* Command-key shortcuts for the dialog, in the file manager's usual
 * vocabulary: [ and ] history, Up for the enclosing folder, 2 and 3 for the
 * views (2 list, 3 columns, as in the file manager), F for search, Shift-G to type a path, Shift-N new folder,
 * Shift-period hidden files, period cancel, and Shift plus O, D, L, M, P, V,
 * H, C, K, A, U for the places the file manager's Go menu offers. */
- (BOOL)performKeyEquivalent:(NSEvent *)event
{
  /* The application offers every key to the panel as a key equivalent
   * before the panel gets it as an event, so this is where Return and
   * Escape of the Go to row must be taken from the default and Cancel
   * buttons. */
  if ([self handleKeyDown: event])
    {
      return YES;
    }
  NSUInteger mods = [event modifierFlags] &
    (NSCommandKeyMask | NSShiftKeyMask | NSAlternateKeyMask | NSControlKeyMask);
  BOOL shift = (mods & NSShiftKeyMask) != 0;
  mods &= ~NSShiftKeyMask;
  NSString *chars = [event charactersIgnoringModifiers];
  if (mods != NSCommandKeyMask || [chars length] == 0)
    {
      return NO;
    }
  unichar ch = [chars characterAtIndex: 0];
  NSString *key = [[chars lowercaseString] substringToIndex: 1];
  BOOL expanded = _expanded;

  if (ch == NSUpArrowFunctionKey)
    {
      [_host gbNavigateToDirectory: [_directory stringByDeletingLastPathComponent]];
      return YES;
    }
  if ([key isEqual: @"."] || [key isEqual: @">"])
    {
      if (shift)
        {
          [_panel setShowsHiddenFiles: ![_panel showsHiddenFiles]];
        }
      else
        {
          [_panel cancel: nil];
        }
      return YES;
    }
  if (shift)
    {
      NSString *place = GBPlaceForShortcut(key);
      BOOL dir = NO;
      if (place != nil && [[NSFileManager defaultManager] fileExistsAtPath: place isDirectory: &dir] && dir)
        {
          [_host gbNavigateToDirectory: place];
          return YES;
        }
    }
  if ([key isEqual: @"g"] && shift)
    {
      /* A sheet cannot carry a sheet of its own (it would come up as a
       * window of its own), so a panel that is a sheet asks in its toolbar
       * row instead. */
      if ([_panel sheetParent] != nil)
        {
          [self showGoToFolderRow];
        }
      else
        {
          [self showGoToFolderSheet];
        }
      return YES;
    }
  if (!expanded)
    {
      return NO;
    }
  if ([key isEqual: @"["] || [key isEqual: @"]"])
    {
      [_history setSelectedSegment: [key isEqual: @"["] ? 0 : 1];
      [self historyClicked: nil];
      return YES;
    }
  if ([key isEqual: @"2"] || [key isEqual: @"3"])
    {
      [_viewMode setSelectedSegment: [key isEqual: @"3"] ? kViewColumns : kViewList];
      [self viewModeClicked: nil];
      return YES;
    }
  if ([key isEqual: @"f"] && !shift)
    {
      [_panel makeFirstResponder: _search];
      return YES;
    }
  if ([key isEqual: @"n"] && shift && [_panel canCreateDirectories])
    {
      [self newFolder: nil];
      return YES;
    }
  return NO;
}

/* A small sheet asking for a path; the entry accepts "~" and relative
 * names. */
- (void)showGoToFolderSheet
{
  const CGFloat width = 380.0;
  GBGoToSheet *sheet = [[GBGoToSheet alloc] initWithContentRect: NSMakeRect(0, 0, width, 131)
                                              styleMask: NSTitledWindowMask
                                                backing: NSBackingStoreBuffered
                                                  defer: YES];
  NSView *content = [sheet contentView];
  CGFloat y = 131 - kTopMargin - 17;
  NSTextField *label = [[NSTextField alloc] initWithFrame:
    NSMakeRect(kSideMargin, y, width - 2 * kSideMargin, 17)];
  [label setStringValue: NSLocalizedString(@"Go to the folder:", @"")];
  [label setBezeled: NO];
  [label setDrawsBackground: NO];
  [label setEditable: NO];
  [label setSelectable: NO];
  [content addSubview: label];

  y -= kSpace8 + kFieldHeight;
  _goToField = [[NSTextField alloc] initWithFrame:
    NSMakeRect(kSideMargin, y, width - 2 * kSideMargin, kFieldHeight)];
  [_goToField setStringValue: [_directory stringByAbbreviatingWithTildeInPath]];
  [_goToField setDelegate: self];
  [content addSubview: _goToField];
  [sheet setChrome: self];
  _goToTypeahead = [[GBPathTypeahead alloc] initWithControl: _goToField];
  [_goToTypeahead setBaseDirectory: _directory];

  NSButton *go = [self pushButton: NSLocalizedString(@"Go", @"") action: @selector(goToFolderGo:)];
  [go setFrame: NSMakeRect(width - kSideMargin - kButtonMinWidth, kBottomMargin,
                           kButtonMinWidth, kButtonHeight)];
  [go setKeyEquivalent: @"\r"];
  [content addSubview: go];
  NSButton *cancel = [self pushButton: NSLocalizedString(@"Cancel", @"") action: @selector(goToFolderCancel:)];
  [cancel setFrame: NSMakeRect(NSMinX([go frame]) - kSpace12 - kButtonMinWidth, kBottomMargin,
                               kButtonMinWidth, kButtonHeight)];
  [cancel setKeyEquivalent: @"\e"];
  [content addSubview: cancel];
  [sheet setDefaultButtonCell: [go cell]];
  [sheet setInitialFirstResponder: _goToField];

  [NSApp beginSheet: sheet modalForWindow: _panel modalDelegate: self
     didEndSelector: @selector(goToFolderDidEnd:returnCode:contextInfo:) contextInfo: NULL];
}

- (void)goToFolderGo:(id)sender
{
  [NSApp endSheet: [sender window] returnCode: NSOKButton];
}

- (void)goToFolderCancel:(id)sender
{
  [NSApp endSheet: [sender window] returnCode: NSCancelButton];
}

- (void)goToFolderDidEnd:(NSWindow *)sheet returnCode:(NSInteger)code contextInfo:(void *)info
{
  NSString *typed = [_goToField stringValue];
  [sheet orderOut: nil];
  _goToField = nil;
  _goToTypeahead = nil;
  if (code == NSOKButton)
    {
      [self goToTypedFolder: typed];
    }
  [self focusFilesIfFocusHidden];
}

/* The row in place of the toolbar (or of the compact panel's folder popup):
 * "Go to:" and the path, Return goes there, Escape puts the toolbar back. */
- (void)showGoToFolderRow
{
  if (_goToRow != nil)
    {
      [_panel makeFirstResponder: _goToField];
      return;
    }
  NSRect top = [_topView bounds];
  CGFloat y = NSMaxY(top) - kTopMargin - kFieldHeight;
  _goToRow = [[NSView alloc] initWithFrame:
    NSMakeRect(kSideMargin, y, NSWidth(top) - 2 * kSideMargin, kFieldHeight)];
  [_goToRow setAutoresizingMask: NSViewWidthSizable | NSViewMinYMargin];

  NSTextField *label = [[NSTextField alloc] initWithFrame: NSZeroRect];
  [label setStringValue: NSLocalizedString(@"Go to:", @"")];
  [label setBezeled: NO];
  [label setDrawsBackground: NO];
  [label setEditable: NO];
  [label setSelectable: NO];
  [label sizeToFit];
  NSRect lf = [label frame];
  lf.origin = NSMakePoint(0, floor((kFieldHeight - NSHeight(lf)) / 2.0));
  [label setFrame: lf];
  [label setAutoresizingMask: NSViewMaxXMargin];
  [_goToRow addSubview: label];

  CGFloat x = NSMaxX(lf) + kSpace8;
  _goToField = [[NSTextField alloc] initWithFrame:
    NSMakeRect(x, 0, NSWidth([_goToRow frame]) - x, kFieldHeight)];
  [_goToField setAutoresizingMask: NSViewWidthSizable];
  [_goToField setStringValue: [_directory stringByAbbreviatingWithTildeInPath]];
  [_goToField setDelegate: self];
  [_goToRow addSubview: _goToField];
  _goToTypeahead = [[GBPathTypeahead alloc] initWithControl: _goToField];
  [_goToTypeahead setBaseDirectory: _directory];

  NSMutableArray *covered = [NSMutableArray array];
  NSView *v;
  for (v in @[_history, _viewMode, _folderPopUp, _search])
    {
      if (v != nil && ![v isHidden])
        {
          [covered addObject: v];
          [v setHidden: YES];
        }
    }
  if (_compactWhere != nil && ![_compactWhere isHidden])
    {
      [covered addObject: _compactWhere];
      [_compactWhere setHidden: YES];
    }
  _goToCovered = covered;
  [_topView addSubview: _goToRow];
  [_panel makeFirstResponder: _goToField];
  [_goToField selectText: nil];
}

- (void)closeGoToFolderRow
{
  if (_goToRow == nil)
    {
      return;
    }
  BOOL hadFocus = [[_panel firstResponder] isKindOfClass: [NSText class]]
                  && [(NSText *)[_panel firstResponder] delegate] == (id)_goToField;
  [_goToTypeahead dropSuggestion];
  _goToTypeahead = nil;
  [_goToRow removeFromSuperview];
  _goToRow = nil;
  _goToField = nil;
  NSView *v;
  for (v in _goToCovered)
    {
      [v setHidden: NO];
    }
  _goToCovered = nil;
  if (hadFocus)
    {
      /* Back to what comes next: the name of a save panel, the files of an
       * open panel. */
      if (![_form isHidden] && [_panel respondsToSelector: @selector(gbSelectOfferedName)])
        {
          [_panel performSelector: @selector(gbSelectOfferedName)];
        }
      else if (_expanded && ![_listFrame isHidden])
        {
          [_panel makeFirstResponder: _list];
        }
      else
        {
          [_panel makeFirstResponder: _browser];
        }
    }
}

- (BOOL)isShowingGoToFolderRow
{
  return _goToRow != nil;
}

/* What a typed text addresses: "~", a path, or a name in the folder shown. */
static BOOL GBTextIsPath(NSString *text)
{
  return [text rangeOfString: @"/"].location != NSNotFound
         || [text isEqual: @"~"] || [text isEqual: @"."] || [text isEqual: @".."];
}

/* The text being edited in a control: the field editor's while it edits
 * the control, else the control's own value. */
- (NSString *)editedTextOf:(NSControl *)control
{
  NSText *editor = [_panel fieldEditor: NO forObject: control];
  if (editor != nil && [editor delegate] == (id)control)
    {
      return [[editor string] copy];
    }
  return [control stringValue];
}

/* YES while a visible text field is being typed in.  The stock open panel
 * still selects the text of its name form, which this layout hides; its
 * field editor holding the focus means nothing is being typed. */
- (BOOL)isTypingText
{
  id responder = [_panel firstResponder];
  if (![responder isKindOfClass: [NSText class]])
    {
      return NO;
    }
  id owner = [(NSText *)responder delegate];
  return !([owner isKindOfClass: [NSView class]] && [(NSView *)owner isHiddenOrHasHiddenAncestor]);
}

/* The files take the focus back from the hidden name form, so keys go to
 * the list (or the columns) and not into a field nobody sees. */
- (void)focusFilesIfFocusHidden
{
  id responder = [_panel firstResponder];
  if ([responder isKindOfClass: [NSText class]] && ![self isTypingText])
    {
      if (_expanded && ![_listFrame isHidden])
        {
          [_panel makeFirstResponder: _list];
        }
      else
        {
          [_panel makeFirstResponder: _browser];
        }
    }
}

/* Return and Escape belong to the Go to row while it is shown; otherwise
 * they would press the panel's own default and Cancel buttons.  Without
 * the row, "/" and "~" typed into the files (not into a text field) start
 * going to a path with that character.  Asked from -performKeyEquivalent:
 * and from the panel's -sendEvent:, whichever sees the key first. */
- (BOOL)handleKeyDown:(NSEvent *)event
{
  if ([_nameTypeahead handleEvent: event] || [_goToTypeahead handleEvent: event])
    {
      return YES;
    }
  NSString *chars = [event charactersIgnoringModifiers];
  if ([chars length] != 1)
    {
      return NO;
    }
  unichar ch = [chars characterAtIndex: 0];
  if (_goToRow == nil)
    {
      NSString *typed = [event characters];
      if (([event modifierFlags] & (NSCommandKeyMask | NSControlKeyMask)) == 0
          && ([typed isEqual: @"/"] || [typed isEqual: @"~"])
          && ![self isTypingText]
          && [_panel attachedSheet] == nil)
        {
          [self showGoToWithText: typed];
          return YES;
        }
      return NO;
    }
  if (ch == '\r' || ch == '\n' || ch == NSEnterCharacter)
    {
      NSString *typed = [self editedTextOf: _goToField];
      if (![self canGoToTypedText: typed])
        {
          /* Left open with the path selected, to be corrected. */
          NSBeep();
          NSText *editor = [_panel fieldEditor: NO forObject: _goToField];
          if (editor != nil && [editor delegate] == (id)_goToField)
            {
              [editor selectAll: nil];
            }
          else
            {
              [_goToField setStringValue: typed];
              [_goToField selectText: nil];
            }
          return YES;
        }
      /* Going there first: with the focus taken from the field first, the
       * panel stays on the folder it showed. */
      [self goToTypedFolder: typed];
      [self closeGoToFolderRow];
      return YES;
    }
  if (ch == 0x1b)
    {
      [self closeGoToFolderRow];
      return YES;
    }
  return NO;
}

/* Go to, the sheet or the row, started with the text given and the
 * insertion point after it. */
- (void)showGoToWithText:(NSString *)text
{
  if ([_panel sheetParent] != nil)
    {
      [self showGoToFolderRow];
    }
  else
    {
      [self showGoToFolderSheet];
    }
  [_goToField setStringValue: text];
  NSWindow *window = [_goToField window];
  [window makeFirstResponder: _goToField];
  NSText *editor = [window fieldEditor: NO forObject: _goToField];
  if (editor != nil && [editor delegate] == (id)_goToField)
    {
      [editor setString: text];
      [editor setSelectedRange: NSMakeRange([text length], 0)];
    }
  [_goToTypeahead reset];
  [_goToTypeahead textDidChange];
}

/* Every event of the panel: a click puts a suggestion away, keys go to
 * -handleKeyDown:. */
- (BOOL)handleEvent:(NSEvent *)event
{
  if ([event type] == NSKeyDown)
    {
      return [self handleKeyDown: event];
    }
  [_nameTypeahead handleEvent: event];
  [_goToTypeahead handleEvent: event];
  return NO;
}

- (BOOL)handleGoToSheetEvent:(NSEvent *)event
{
  return [_goToTypeahead handleEvent: event];
}

- (void)controlTextDidChange:(NSNotification *)note
{
  if ([note object] == _goToField)
    {
      [_goToTypeahead textDidChange];
    }
}

/* A pattern typed ("*.txt", or a folder and one): the folder it is in, the one
 * shown for a pattern alone, nil for a folder that does not exist or a
 * text that is no pattern. */
- (NSString *)folderOfPattern:(NSString *)typed
{
  NSString *trimmed = [typed stringByTrimmingCharactersInSet:
                        [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  NSRange slash = [trimmed rangeOfString: @"/" options: NSBackwardsSearch];
  NSString *pattern = slash.location == NSNotFound ? trimmed : [trimmed substringFromIndex: NSMaxRange(slash)];
  if (![GBFileListing isFilterPattern: pattern])
    {
      return nil;
    }
  if (slash.location == NSNotFound)
    {
      return _directory;
    }
  NSString *folder = [self pathForTypedText: [trimmed substringToIndex: NSMaxRange(slash)]];
  return [self isFolderToEnter: folder] ? folder : nil;
}

- (BOOL)canGoToTypedText:(NSString *)typed
{
  return [self folderOfPattern: typed] != nil || [self targetForTypedPath: typed] != nil;
}

/* The files matching a pattern, shown in the list through the search
 * field, where the pattern can be seen and cleared again. */
- (BOOL)showFilesMatchingTypedPattern:(NSString *)typed
{
  NSString *folder = [self folderOfPattern: typed];
  if (folder == nil)
    {
      return NO;
    }
  NSString *pattern = [[typed stringByTrimmingCharactersInSet:
                         [NSCharacterSet whitespaceAndNewlineCharacterSet]] lastPathComponent];
  if (![folder isEqual: _directory])
    {
      [_host gbNavigateToDirectory: folder];
    }
  if (!_expanded)
    {
      [_disclosure setState: NSOnState];
      [self disclosureClicked: _disclosure];
    }
  [_search setStringValue: pattern];
  [self searchChanged: _search];
  return YES;
}

/* A typed text as a full path: "~" expanded, relative to the folder shown,
 * standardized; nil for nothing typed. */
- (NSString *)pathForTypedText:(NSString *)typed
{
  NSString *path = [[typed stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]] stringByExpandingTildeInPath];
  if ([path length] == 0)
    {
      return nil;
    }
  if (![path isAbsolutePath])
    {
      path = [_directory stringByAppendingPathComponent: path];
    }
  return [path stringByStandardizingPath];
}

/* A folder, or a file in a folder, that exists; nil for anything else. */
- (NSString *)targetForTypedPath:(NSString *)typed
{
  NSString *path = [self pathForTypedText: typed];
  if (path != nil && [[NSFileManager defaultManager] fileExistsAtPath: path])
    {
      return path;
    }
  return nil;
}

/* A folder to open rather than a file to choose: document packages count
 * as files. */
- (BOOL)isFolderToEnter:(NSString *)path
{
  BOOL dir = NO;
  if (![[NSFileManager defaultManager] fileExistsAtPath: path isDirectory: &dir] || !dir)
    {
      return NO;
    }
  NSString *ext = [path pathExtension];
  if ([ext length] > 0
      && ([[_panel allowedFileTypes] containsObject: ext]
          || [ext isEqual: [_panel requiredFileType]]))
    {
      return NO;
    }
  return ![[NSWorkspace sharedWorkspace] isFilePackageAtPath: path];
}

/* A folder is shown; a file is shown in its folder and chosen, which opens
 * it in an open panel and makes its name the name of a save panel. */
- (void)goToTypedFolder:(NSString *)typed
{
  if ([self showFilesMatchingTypedPattern: typed])
    {
      return;
    }
  NSString *target = [self targetForTypedPath: typed];
  if (target == nil)
    {
      NSBeep();
      return;
    }
  if ([self isFolderToEnter: target])
    {
      [_host gbNavigateToDirectory: target];
      return;
    }
  [_host gbNavigateToDirectory: [target stringByDeletingLastPathComponent]];
  BOOL save = ![_panel isKindOfClass: [NSOpenPanel class]];
  if (save)
    {
      [_host gbSelectFileAtPath: target];
      [self nameWasSet];
      if ([_panel respondsToSelector: @selector(gbSelectOfferedName)])
        {
          [_panel performSelector: @selector(gbSelectOfferedName)];
        }
      return;
    }
  GBFileEntry *e;
  for (e in [_listing entries])
    {
      if ([e.path isEqual: target])
        {
          if (e.isEnabled)
            {
              [_host gbSelectFileAtPath: target];
              [_host gbAccept];
            }
          else
            {
              /* Shown, but this panel does not open that kind of file. */
              NSBeep();
            }
          return;
        }
    }
}

#pragma mark - Paths in the name field

- (void)nameWasSet
{
  NSString *name = [[(NSForm *)_form cellAtIndex: 0] stringValue];
  if ([name length] > 0 && !GBTextIsPath(name))
    {
      _nameBeforePath = [name copy];
    }
  _lastNameText = [name copy];
}

- (void)nameTextDidChange:(NSString *)text
{
  /* The name typed just before the text became a path is the one to keep. */
  if (GBTextIsPath(text) && [_lastNameText length] > 0 && !GBTextIsPath(_lastNameText))
    {
      _nameBeforePath = [_lastNameText copy];
    }
  _lastNameText = [text copy];
  [_nameTypeahead textDidChange];
}

/* Puts a name in the name field, the base name selected for typing over. */
- (void)setName:(NSString *)name
{
  [_nameTypeahead reset];
  NSFormCell *cell = [(NSForm *)_form cellAtIndex: 0];
  [cell setStringValue: name];
  NSText *editor = [_panel fieldEditor: NO forObject: _form];
  if (editor != nil && [editor delegate] == (id)_form)
    {
      [editor setString: name];
    }
  _lastNameText = [name copy];
  if ([_panel respondsToSelector: @selector(gbSelectOfferedName)])
    {
      [_panel performSelector: @selector(gbSelectOfferedName)];
    }
}

/* Save pressed: a folder typed (a path, "~", "..", or the name of a folder
 * shown) is gone to, and the name from before is put back; a path to a new
 * file shows its folder and leaves its name to be saved there. */
- (BOOL)acceptTypedName
{
  NSString *typed = [[self editedTextOf: (NSControl *)_form] stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
  NSString *path = [self pathForTypedText: typed];
  if (path == nil)
    {
      return NO;
    }
  if ([GBFileListing isFilterPattern: [typed lastPathComponent]])
    {
      NSString *name = _nameBeforePath ?: @"";
      if ([self showFilesMatchingTypedPattern: typed])
        {
          [self setName: name];
        }
      else
        {
          NSBeep();
          [(NSForm *)_form selectTextAtIndex: 0];
        }
      return YES;
    }
  BOOL isPath = GBTextIsPath(typed);
  if ([self isFolderToEnter: path])
    {
      NSString *name = _nameBeforePath;
      if ([name length] == 0 || [name isEqual: typed])
        {
          name = @"";
        }
      [_host gbNavigateToDirectory: path];
      [self setName: name];
      return YES;
    }
  if (!isPath)
    {
      return NO;
    }
  NSString *folder = [path stringByDeletingLastPathComponent];
  BOOL dir = NO;
  if ([typed hasSuffix: @"/"]
      || ![[NSFileManager defaultManager] fileExistsAtPath: folder isDirectory: &dir] || !dir)
    {
      /* No such folder: left as typed, selected, to be corrected. */
      NSBeep();
      NSText *editor = [_panel fieldEditor: NO forObject: _form];
      if (editor != nil && [editor delegate] == (id)_form)
        {
          [editor selectAll: nil];
        }
      else
        {
          [(NSForm *)_form selectTextAtIndex: 0];
        }
      return YES;
    }
  [_host gbNavigateToDirectory: folder];
  [_nameTypeahead reset];
  NSString *name = [path lastPathComponent];
  [[(NSForm *)_form cellAtIndex: 0] setStringValue: name];
  NSText *editor = [_panel fieldEditor: NO forObject: _form];
  if (editor != nil && [editor delegate] == (id)_form)
    {
      [editor setString: name];
    }
  _lastNameText = [name copy];
  return NO;
}

#pragma mark - Compact and expanded layout

- (void)disclosureClicked:(id)sender
{
  [self closeGoToFolderRow];
  if (_slideTimer != nil)
    {
      /* The button follows the layout it is moving to; ignore it until the
       * slide has landed. */
      [_disclosure setState: _expanded ? NSOnState : NSOffState];
      return;
    }
  [self animateToExpanded: !_expanded];
  [[NSUserDefaults standardUserDefaults] setBool: _expanded forKey: kExpandedDefault];
}

/* The content size of the panel in either state.  What the panel carries
 * besides the two strips (an accessory view) is the same in both. */
- (NSSize)contentSizeForExpanded:(BOOL)expanded
{
  CGFloat extra = [[_panel contentView] frame].size.height - [_topView frame].size.height
                  - _bottomHeight;
  /* The save panel's name row is on top of what the open panel has. */
  CGFloat nameRow = _bottomHeight - kOpenBottomHeight;
  /* The expanded panel is as wide as it was last (the user may have made it
   * wider), the compact one is narrow. */
  NSSize size = expanded ? NSMakeSize(MAX(kExpandedMinWidth, _expandedWidth), kExpandedHeight + nameRow)
                         : NSMakeSize(kCompactWidth, _bottomHeight + kCompactTopHeight);
  size.height += extra;
  return size;
}

/* The compact save panel is the name, the folder to put it in and the
 * buttons; the browser, sidebar and toolbar appear when it is expanded.  The
 * top view is flexible in height, so resizing the window grows or shrinks it
 * and leaves an accessory view sitting on the buttons. */
- (void)setExpanded:(BOOL)expanded
{
  [self layoutExpanded: expanded resizingWindow: YES];
}

/* With resizingWindow NO only the content is laid out for the new size; the
 * window keeps its frame (the slide takes it there). */
- (void)layoutExpanded:(BOOL)expanded resizingWindow:(BOOL)resizingWindow
{
  _expanded = expanded;
  [_disclosure setState: expanded ? NSOnState : NSOffState];

  NSArray *browsing = @[_history, _viewMode, _folderPopUp, _search, _sidebarFrame];
  NSView *v;
  for (v in browsing)
    {
      [v setHidden: !expanded];
    }
  BOOL list = [_viewMode selectedSegment] == kViewList;
  [_browserFrame setHidden: !expanded || list];
  [_listFrame setHidden: !expanded || !list];
  [_compactWhere setHidden: expanded];
  [_newFolder setHidden: !expanded || ![_panel canCreateDirectories]];

  NSSize target = [self contentSizeForExpanded: expanded];
  CGFloat extra = [[_panel contentView] frame].size.height - [_topView frame].size.height
                  - _bottomHeight;
  NSSize min = expanded ? NSMakeSize(kExpandedMinWidth, kExpandedMinHeight + (_bottomHeight - kOpenBottomHeight))
                        : target;
  min.height += expanded ? extra : 0;
  [_panel setShowsResizeIndicator: expanded];
  if (!resizingWindow)
    {
      [[_panel contentView] setFrameSize: target];
      [_panel setMinSize: [NSWindow frameRectForContentRect: NSMakeRect(0, 0, min.width, min.height)
                                                  styleMask: [_panel styleMask]].size];
      [self fitListColumns];
      return;
    }
  [_panel setMinSize: NSMakeSize(100, 100)];
  [_panel setContentSize: target];
  [_panel setMinSize: [NSWindow frameRectForContentRect: NSMakeRect(0, 0, min.width, min.height)
                                              styleMask: [_panel styleMask]].size];
  [self fitListColumns];
}

#pragma mark - Slide between the two sizes

/* The panel changes size the way a sheet comes out from under a titlebar: the
 * top edge stays put, the bottom edge moves, and the content keeps its
 * position relative to the bottom, so it appears to slide out (or away).
 * Horizontally the panel only becomes broader or narrower: the left edge
 * stays put and the content follows the right edge.  Growing, the expanded
 * layout is made first at its final size and the window starts out small;
 * shrinking, the window ends small and the compact layout is made last.  The
 * theme's sheet duration is used; without one the panel changes size at
 * once. */
- (void)animateToExpanded:(BOOL)expanded
{
  id theme = GBThemeIfResponds(@selector(sheetAnimationDurationForWindow:));
  NSTimeInterval duration = theme != nil ? [theme sheetAnimationDurationForWindow: _panel] : 0.0;
  if (duration <= 0.0 || expanded == _expanded)
    {
      [self setExpanded: expanded];
      return;
    }

  if (!expanded)
    {
      _expandedWidth = [[_panel contentView] frame].size.width;
    }
  NSRect from = [_panel frame];
  NSSize content = [self contentSizeForExpanded: expanded];
  NSSize size = [_panel frameRectForContentRect: NSMakeRect(0, 0, content.width, content.height)].size;
  /* The window manager enlarges anything smaller than 100 pt; landing on that
   * size keeps the top edge where it was. */
  size.height = MAX(100.0, size.height);
  size.width = MAX(100.0, size.width);
  _slideFrom = from;
  _slideTo = NSMakeRect(NSMinX(from), NSMaxY(from) - size.height, size.width, size.height);
  _slideDuration = duration;
  _slideToExpanded = expanded;
  _slideSavedContentSize = [[_panel contentView] frame].size;

  if (expanded)
    {
      [self layoutExpanded: YES resizingWindow: NO];
      _slideSavedContentSize = [[_panel contentView] frame].size;
    }
  _slideSavedMinSize = [_panel minSize];
  /* The top view keeps its height while the window moves its bottom edge
   * (it is anchored to the bottom strip), and follows the width. */
  [_topView setAutoresizingMask: NSViewWidthSizable | NSViewMaxYMargin];
  [_panel setMinSize: NSMakeSize(1, 1)];
  [_panel setFrame: from display: NO];

  _slideStart = [NSDate date];
  _slideTimer = [NSTimer timerWithTimeInterval: 1.0 / 60.0 target: self
                                      selector: @selector(slideTick:) userInfo: nil repeats: YES];
  NSString *mode;
  for (mode in @[NSDefaultRunLoopMode, NSModalPanelRunLoopMode, NSEventTrackingRunLoopMode])
    {
      [[NSRunLoop currentRunLoop] addTimer: _slideTimer forMode: mode];
    }
}

- (void)slideTick:(NSTimer *)timer
{
  double t = -[_slideStart timeIntervalSinceNow] / _slideDuration;
  if (t >= 1.0)
    {
      [self finishSlide];
      return;
    }
  /* Ease out: fast start, gentle landing. */
  t = 1.0 - (1.0 - t) * (1.0 - t);
  NSRect frame = _slideFrom;
  frame.size.width = floor(NSWidth(_slideFrom) + (NSWidth(_slideTo) - NSWidth(_slideFrom)) * t);
  frame.size.height = floor(NSHeight(_slideFrom) + (NSHeight(_slideTo) - NSHeight(_slideFrom)) * t);
  frame.origin.y = NSMaxY(_slideFrom) - frame.size.height;
  [_panel setFrame: frame display: YES];
}

- (void)finishSlide
{
  [_slideTimer invalidate];
  _slideTimer = nil;
  _slideStart = nil;
  [_panel setFrame: _slideTo display: NO];
  [_panel setMinSize: _slideSavedMinSize];
  [_topView setAutoresizingMask: NSViewWidthSizable | NSViewHeightSizable];
  /* Shrinking, the top view still has the expanded height: it follows the
   * difference now that the window has reached its final size. */
  NSSize now = [[_panel contentView] frame].size;
  if (now.height != _slideSavedContentSize.height)
    {
      [[_panel contentView] resizeSubviewsWithOldSize: NSMakeSize(now.width, _slideSavedContentSize.height)];
    }
  if (!_slideToExpanded)
    {
      [self setExpanded: NO];
    }
  else
    {
      [self fitListColumns];
    }
  [_panel display];
}

#pragma mark - Actions

- (void)folderPicked:(NSPopUpButton *)sender
{
  [_host gbNavigateToDirectory: [[sender selectedItem] representedObject]];
}

- (void)historyClicked:(id)sender
{
  NSMutableArray *from = [_history selectedSegment] == 0 ? _back : _forward;
  NSMutableArray *to = [_history selectedSegment] == 0 ? _forward : _back;
  if ([from count] == 0)
    {
      return;
    }
  NSString *target = [from lastObject];
  [from removeLastObject];
  if (_directory != nil)
    {
      [to addObject: _directory];
    }
  _navigatingHistory = YES;
  [_host gbNavigateToDirectory: target];
  _navigatingHistory = NO;
}

- (void)viewModeClicked:(id)sender
{
  BOOL list = [_viewMode selectedSegment] == kViewList;
  [_browserFrame setHidden: list];
  [_listFrame setHidden: !list];
  if (list)
    {
      [self reloadList];
      [self fitListColumns];
    }
}

/* The list's columns fill its visible width with Date, Size and Kind at their
 * own widths.  The compact panel squeezes Name to its minimum and then the last
 * column; growing back hands all the room to Name, so Kind would stay cut off.
 * Every change of layout ends here instead. */
- (void)fitListColumns
{
  NSTableColumn *name = [_list tableColumnWithIdentifier: @"name"];
  CGFloat others = 0;
  NSTableColumn *c;
  for (c in [_list tableColumns])
    {
      if (c != name)
        {
          [c setWidth: [[_columnWidths objectForKey: [c identifier]] doubleValue]];
          others += [c width];
        }
    }
  CGFloat available = NSWidth([[_listScroll contentView] bounds]);
  [name setWidth: GBNameColumnWidth(available, others, [name minWidth])];
  [_list tile];
}

- (void)searchChanged:(id)sender
{
  NSString *text = [_search stringValue];
  [_listing setFilter: [text length] > 0 ? text : nil];
  if ([text length] > 0 && [_viewMode selectedSegment] != kViewList)
    {
      /* Matches are shown as a list, the column browser has no place for them. */
      [_viewMode setSelectedSegment: kViewList];
      [self viewModeClicked: nil];
    }
  [self reloadList];
}

- (void)newFolder:(id)sender
{
  NSFileManager *fm = [NSFileManager defaultManager];
  NSString *base = NSLocalizedString(@"untitled folder", @"");
  NSString *path = [_directory stringByAppendingPathComponent: base];
  NSUInteger n = 1;
  while ([fm fileExistsAtPath: path])
    {
      path = [_directory stringByAppendingPathComponent:
        [NSString stringWithFormat: @"%@ %lu", base, (unsigned long)++n]];
    }
  NSError *err = nil;
  if (![fm createDirectoryAtPath: path withIntermediateDirectories: NO attributes: nil error: &err])
    {
      NSRunAlertPanel(NSLocalizedString(@"New Folder", @""), @"%@",
                      NSLocalizedString(@"Dismiss", @""), nil, nil, [err localizedDescription]);
      return;
    }
  [_host gbNavigateToDirectory: path];
}

#pragma mark - List view

- (void)reloadList
{
  if (_directory == nil)
    {
      return;
    }
  /* Read the panel's settings here: they are plain setters on the stock
   * panel, and every refresh passes through this method. */
  [_listing setShowsHiddenFiles: [_panel showsHiddenFiles]];
  [_listing setAllowedFileTypes: [_panel allowedFileTypes]];
  [_listing setAllowsOtherFileTypes: [_panel allowsOtherFileTypes]];
  [_listing setTreatsFilePackagesAsDirectories: [_panel treatsFilePackagesAsDirectories]];
  [_newFolder setHidden: !_expanded || ![_panel canCreateDirectories]];
  _entries = [_listing entries];
  [_list reloadData];
}

- (void)listClicked:(id)sender
{
  NSInteger row = [_list clickedRow];
  if (row < 0 || (NSUInteger)row >= [_entries count])
    {
      return;
    }
  GBFileEntry *e = [_entries objectAtIndex: row];
  if (e.isNavigable)
    {
      /* The table selects the row itself; Open then chooses the folder or
       * goes into it (-selectedFolder). */
      [_okButton setEnabled: YES];
    }
  else if (e.isEnabled)
    {
      [_host gbSelectFileAtPath: e.path];
    }
}

- (void)listDoubleClicked:(id)sender
{
  NSInteger row = [_list clickedRow];
  if (row < 0 || (NSUInteger)row >= [_entries count])
    {
      return;
    }
  GBFileEntry *e = [_entries objectAtIndex: row];
  if (e.isNavigable)
    {
      [self enterFolder: e.path];
    }
  else if (e.isEnabled)
    {
      [_host gbSelectFileAtPath: e.path];
      [_host gbAccept];
    }
}

- (NSString *)selectedFolder
{
  if (!_expanded || [_listFrame isHidden] || [_list numberOfSelectedRows] != 1)
    {
      return nil;
    }
  NSInteger row = [_list selectedRow];
  if (row < 0 || (NSUInteger)row >= [_entries count])
    {
      return nil;
    }
  GBFileEntry *e = [_entries objectAtIndex: row];
  /* A selection kept over a reload may stand for a row of another folder. */
  if (!e.isNavigable || ![[e.path stringByDeletingLastPathComponent] isEqual: _directory])
    {
      return nil;
    }
  return e.path;
}

- (void)selectEntryNamed:(NSString *)name
{
  NSUInteger i;
  for (i = 0; i < [_entries count]; i++)
    {
      GBFileEntry *e = [_entries objectAtIndex: i];
      if ([[e.path lastPathComponent] isEqual: name])
        {
          [_list selectRowIndexes: [NSIndexSet indexSetWithIndex: i] byExtendingSelection: NO];
          [_list scrollRowToVisible: i];
          return;
        }
    }
}

- (void)enterFolder:(NSString *)path
{
  /* A search belongs to the folder it was typed in. */
  [_search setStringValue: @""];
  [_listing setFilter: nil];
  [_host gbNavigateToDirectory: path];
}

#pragma mark - Table data

- (NSInteger)numberOfRowsInTableView:(NSTableView *)tv
{
  return tv == _sidebar ? (NSInteger)[_rows count] : (NSInteger)[_entries count];
}

- (id)tableView:(NSTableView *)tv objectValueForTableColumn:(NSTableColumn *)col row:(NSInteger)row
{
  if (tv == _sidebar)
    {
      return ((GBSidebarRow *)[_rows objectAtIndex: row]).title;
    }
  GBFileEntry *e = [_entries objectAtIndex: row];
  NSString *ident = [col identifier];
  if ([ident isEqual: @"name"])
    {
      return e.name;
    }
  if ([ident isEqual: @"date"])
    {
      return [e.modified descriptionWithCalendarFormat: @"%Y-%m-%d %H:%M" timeZone: nil locale: nil];
    }
  if ([ident isEqual: @"size"])
    {
      return e.isDirectory ? @"--" : GBReadableSize(e.size);
    }
  return e.kind;
}

- (BOOL)tableView:(NSTableView *)tv isGroupRow:(NSInteger)row
{
  return tv == _sidebar && ((GBSidebarRow *)[_rows objectAtIndex: row]).path == nil;
}

- (BOOL)tableView:(NSTableView *)tv shouldSelectRow:(NSInteger)row
{
  if (tv == _sidebar)
    {
      return ((GBSidebarRow *)[_rows objectAtIndex: row]).path != nil;
    }
  return ((GBFileEntry *)[_entries objectAtIndex: row]).isEnabled;
}

- (void)tableView:(NSTableView *)tv willDisplayCell:(id)cell forTableColumn:(NSTableColumn *)col row:(NSInteger)row
{
  if (tv == _sidebar)
    {
      GBSidebarRow *r = [_rows objectAtIndex: row];
      BOOL place = r.path != nil;
      [cell setIcon: place ? [self iconForPath: r.path] : nil];
      [cell setFont: place ? [NSFont systemFontOfSize: 13] : [NSFont boldSystemFontOfSize: 11]];
      [cell setTextColor: place ? [NSColor controlTextColor] : [NSColor disabledControlTextColor]];
    }
  else if (tv == _list)
    {
      GBFileEntry *e = [_entries objectAtIndex: row];
      NSColor *color = e.isEnabled ? [NSColor controlTextColor] : [NSColor disabledControlTextColor];
      if ([[col identifier] isEqual: @"name"])
        {
          [cell setIcon: [self iconForPath: e.path]];
        }
      [cell setTextColor: color];
    }
}

- (void)tableView:(NSTableView *)tv didClickTableColumn:(NSTableColumn *)col
{
  if (tv != _list)
    {
      return;
    }
  NSString *ident = [col identifier];
  GBFileSortKey key = [ident isEqual: @"date"] ? GBFileSortDate :
                      [ident isEqual: @"size"] ? GBFileSortSize :
                      [ident isEqual: @"kind"] ? GBFileSortKind : GBFileSortName;
  BOOL asc = (key == [_listing sortKey]) ? ![_listing sortAscending] : YES;
  [_listing setSortKey: key ascending: asc];
  [self reloadList];
}

@end
