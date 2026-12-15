/* GBPrintPanels.m - classic Page Setup and Print dialogs
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 *
 * libs-gui builds both dialogs from gorm files laid out for the original
 * workspace: tab views, boxes around single fields, printer state lines and
 * a row of five equal buttons.  The subclasses here keep the stock entry
 * points (the shared panels, runModalWithPrintInfo:, the sheet variants and
 * the printInfo keys NSPrintOperation reads) and replace only the content:
 * labeled rows in one column, the default button at the bottom right and
 * the file outputs in a PDF menu.
 *
 * The printer list and the paper list of the chosen printer are read when
 * the dialog opens and when another printer is chosen.  The stock Page
 * Setup controller looks the printer up again on every click, and with a
 * CUPS server every lookup is a round trip; nothing here asks CUPS while
 * the user clicks around.
 *
 * TODO: Upstream to GNUstep - NSPageLayout and NSPrintPanel should let a
 * theme supply the content view without subclassing around the gorm
 * loading, and the GSCUPS backend should pass NSPrintCopies and
 * NSPrintMustCollate to cupsPrintFile. */

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import <objc/runtime.h>

#import "GBSheet.h"

static const CGFloat kMargin = 20.0;
static const CGFloat kLabelGap = 8.0;
static const CGFloat kRowGap = 12.0;
static const CGFloat kNoteGap = 4.0;
static const CGFloat kControlHeight = 22.0;
static const CGFloat kCheckHeight = 18.0;
static const CGFloat kButtonHeight = 20.0;
static const CGFloat kButtonMinWidth = 82.0;
static const CGFloat kButtonGap = 12.0;
static const CGFloat kOrientationSize = 40.0;
static const CGFloat kNumberWidth = 50.0;
static const CGFloat kPageSetupWidth = 420.0;
static const CGFloat kPrintWidth = 460.0;

/* How the Print dialog was left, in the stock panel's button tags;
 * -_finalWritePrintInfo: turns it into the job disposition. */
enum {
  GBPickedPrint = NSOKButton,
  GBPickedCancel = NSCancelButton,
  GBPickedSave = NSPPSaveButton,
  GBPickedPreview = NSPPPreviewButton
};

/* Content view of both dialogs.  It also finds this bundle for the strings:
 * they ship here, so every application gets the dialogs in its language
 * without carrying the strings itself. */
@interface GBPrintFlippedView : NSView
@end

@implementation GBPrintFlippedView

/* Rows are laid out from the top. */
- (BOOL)isFlipped
{
  return YES;
}

@end

static NSString *GBPrintString(NSString *key)
{
  return [[NSBundle bundleForClass:[GBPrintFlippedView class]] localizedStringForKey:key
                                                                               value:key
                                                                               table:@"Printing"];
}

static NSTextField *GBPrintLabel(NSString *text, BOOL small)
{
  NSTextField *label = [[NSTextField alloc] initWithFrame:NSZeroRect];
  [label setBezeled:NO];
  [label setBordered:NO];
  [label setDrawsBackground:NO];
  [label setEditable:NO];
  [label setSelectable:NO];
  if (small) {
    [label setFont:[NSFont systemFontOfSize:[NSFont smallSystemFontSize]]];
    [label setTextColor:[NSColor darkGrayColor]];
  }
  [label setStringValue:(text != nil) ? text : @""];
  [label sizeToFit];
  return label;
}

static NSButton *GBPrintButton(NSString *title, id target, SEL action)
{
  NSButton *button = [[NSButton alloc] initWithFrame:NSZeroRect];
  [button setButtonType:NSMomentaryPushInButton];
  [button setBezelStyle:NSRoundedBezelStyle];
  [button setTitle:title];
  [button setTarget:target];
  [button setAction:action];
  [button sizeToFit];
  [button
      setFrameSize:NSMakeSize(MAX(ceil(NSWidth([button frame])), kButtonMinWidth), kButtonHeight)];
  return button;
}

static NSTextField *GBPrintNumberField(int minimum, int maximum, id delegate)
{
  NSTextField *field =
      [[NSTextField alloc] initWithFrame:NSMakeRect(0, 0, kNumberWidth, kControlHeight)];
  NSNumberFormatter *formatter = [[NSNumberFormatter alloc] init];
  [formatter setAllowsFloats:NO];
  [formatter setHasThousandSeparators:NO];
  [formatter setMinimum:[NSDecimalNumber
                            decimalNumberWithString:[NSString stringWithFormat:@"%d", minimum]]];
  [formatter setMaximum:[NSDecimalNumber
                            decimalNumberWithString:[NSString stringWithFormat:@"%d", maximum]]];
  [field setFormatter:formatter];
  [field setAlignment:NSRightTextAlignment];
  [field setDelegate:delegate];
  return field;
}

/* The widest of the row labels sets the column every control starts at. */
static CGFloat GBPrintLabelColumn(NSArray *keys)
{
  CGFloat width = 0;
  for (NSString *key in keys) {
    width = MAX(width, ceil(NSWidth([GBPrintLabel(GBPrintString(key), NO) frame])));
  }
  return kMargin + width;
}

/* Puts a row label right-aligned against the control column, centered on
 * a row of the given height. */
static void GBPrintPlaceLabel(NSView *view, NSString *key, CGFloat column, CGFloat y,
                              CGFloat height)
{
  NSTextField *label = GBPrintLabel(GBPrintString(key), NO);
  NSSize size = [label frame].size;
  [label setAlignment:NSRightTextAlignment];
  [label setFrame:NSMakeRect(column - ceil(size.width), y + floor((height - size.height) / 2),
                             ceil(size.width), ceil(size.height))];
  [view addSubview:label];
}

/* A page with a letter on it, upright or turned a quarter to the left, as
 * the orientation buttons show it. */
static NSImage *GBOrientationImage(BOOL landscape)
{
  NSImage *image = [[NSImage alloc] initWithSize:NSMakeSize(32, 32)];
  NSRect page = landscape ? NSMakeRect(3.5, 7.5, 25, 17) : NSMakeRect(7.5, 3.5, 17, 25);
  NSDictionary *attributes = @{
    NSFontAttributeName : [NSFont boldSystemFontOfSize:13],
    NSForegroundColorAttributeName : [NSColor blackColor]
  };
  NSAttributedString *letter = [[NSAttributedString alloc] initWithString:@"A"
                                                               attributes:attributes];
  NSSize size = [letter size];
  NSAffineTransform *transform = [NSAffineTransform transform];

  [image lockFocus];
  [[NSColor whiteColor] set];
  NSRectFill(page);
  [[NSColor darkGrayColor] set];
  [NSBezierPath strokeRect:page];
  [transform translateXBy:NSMidX(page) yBy:NSMidY(page)];
  if (landscape) {
    [transform rotateByDegrees:90];
  }
  [transform concat];
  [letter drawAtPoint:NSMakePoint(-floor(size.width / 2), -floor(size.height / 2))];
  [image unlockFocus];
  return image;
}

/* The display name the printer's PPD gives an option, or the option
 * keyword itself where the PPD has none (translations are optional). */
static NSString *GBPPDTitle(NSPrinter *printer, NSString *key, NSString *option)
{
  NSString *title = [printer stringForKey:[NSString stringWithFormat:@"%@/%@", key, option]
                                  inTable:@"PPDOptionTranslation"];
  return ([title length] > 0) ? title : option;
}

/* Allocates through NSObject: the NSPageLayout and NSPrintPanel versions
 * ask the printing bundle, which asks the theme, which answers this class.
 * NSAllocateObject returns +1; the bridge hands that to ARC as is. */
static id GBPrintAllocate(Class cls, NSZone *zone)
{
  void *object = (__bridge void *)NSAllocateObject(cls, 0, zone);
  return (__bridge_transfer id)object;
}

/* Ends the dialog's run: libs-gui runs both dialogs with -runModalForWindow:
 * or a sheet, and -stopModalWithCode: ends whichever is up. */
static void GBPrintEndDialog(NSInteger code)
{
  [NSApp stopModalWithCode:code];
}

/* Items of the paper popup that are the user's own sizes. */
static const NSInteger kCustomPaperTag = 1;

/* A custom paper's size from GSPageLayoutCustomPaperSizes, where the stock
 * Page Setup kept it as an NSValue or its string form. */
static NSSize GBCustomPaperSize(NSDictionary *paper)
{
  id size = [paper objectForKey:@"PaperSize"];
  if ([size isKindOfClass:[NSValue class]]) {
    return [size sizeValue];
  }
  if ([size isKindOfClass:[NSString class]]) {
    return NSSizeFromString(size);
  }
  [NSException raise:NSInvalidArgumentException
              format:@"GSPageLayoutCustomPaperSizes: no PaperSize in %@", paper];
  return NSZeroSize;
}

/* The unit sizes are shown in: NSMeasurementUnit where the user set one,
 * as the stock Page Setup read it, else the locale's.  Gives the factor
 * from points and the format of "width by height". */
static NSString *GBMeasurementFormat(double *factor)
{
  NSString *unit = [[NSUserDefaults standardUserDefaults] stringForKey:@"NSMeasurementUnit"];
  if (unit == nil) {
    BOOL metric = [[[NSLocale currentLocale] objectForKey:NSLocaleUsesMetricSystem] boolValue];
    unit = metric ? @"Centimeters" : @"Inches";
  }
  if ([unit caseInsensitiveCompare:@"Centimeters"] == NSOrderedSame) {
    *factor = 2.54 / 72.0;
    return GBPrintString(@"%@ by %@ cm");
  }
  if ([unit caseInsensitiveCompare:@"Inches"] == NSOrderedSame) {
    *factor = 1.0 / 72.0;
    return GBPrintString(@"%@ by %@ in");
  }
  if ([unit caseInsensitiveCompare:@"Points"] == NSOrderedSame) {
    *factor = 1.0;
    return GBPrintString(@"%@ by %@ pt");
  }
  if ([unit caseInsensitiveCompare:@"Picas"] == NSOrderedSame) {
    *factor = 1.0 / 12.0;
    return GBPrintString(@"%@ by %@ pi");
  }
  [NSException raise:NSInvalidArgumentException
              format:@"NSMeasurementUnit %@ is not Centimeters, Inches, Points or Picas", unit];
  return nil;
}

#pragma mark - Page Setup

@interface GBPageLayout : NSPageLayout <NSTextFieldDelegate>
@end

@implementation GBPageLayout {
  NSPrintInfo *_info;
  NSView *_accessory;
  NSPrinter *_printer;
  NSDictionary *_customPapers;
  NSPopUpButton *_printers;
  NSTextField *_printerNote;
  NSPopUpButton *_papers;
  NSTextField *_paperNote;
  NSButton *_portrait;
  NSButton *_landscape;
  NSTextField *_scale;
  NSButton *_ok;
  NSButton *_cancel;
}

+ (id)allocWithZone:(NSZone *)zone
{
  return GBPrintAllocate(self, zone);
}

/* The gorm sets its own content view after the window is made, so the
 * controls are made on first use rather than in an initializer. */
- (void)gbBuildIfNeeded
{
  if (_ok != nil) {
    return;
  }
  [self setTitle:GBPrintString(@"Page Setup")];

  _printers = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
  [_printers setTarget:self];
  [_printers setAction:@selector(gbPrinterChosen:)];
  _printerNote = GBPrintLabel(@"", YES);

  _papers = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
  [_papers setTarget:self];
  [_papers setAction:@selector(gbPaperChosen:)];
  _paperNote = GBPrintLabel(@"", YES);

  _portrait = [[NSButton alloc] initWithFrame:NSZeroRect];
  _landscape = [[NSButton alloc] initWithFrame:NSZeroRect];
  NSArray *orientations = @[ _portrait, _landscape ];
  for (NSButton *button in orientations) {
    BOOL landscape = (button == _landscape);
    [button setButtonType:NSPushOnPushOffButton];
    [button setBezelStyle:NSRegularSquareBezelStyle];
    [button setImagePosition:NSImageOnly];
    [button setImage:GBOrientationImage(landscape)];
    [button setToolTip:GBPrintString(landscape ? @"Landscape" : @"Portrait")];
    [button setTarget:self];
    [button setAction:@selector(gbOrientationChosen:)];
  }

  _scale = GBPrintNumberField(1, 1000, self);

  _ok = GBPrintButton(GBPrintString(@"OK"), self, @selector(gbOK:));
  [_ok setKeyEquivalent:@"\r"];
  _cancel = GBPrintButton(GBPrintString(@"Cancel"), self, @selector(gbCancel:));
  [_cancel setKeyEquivalent:@"\e"];
  [self gbLayout];
}

- (void)gbLayout
{
  NSView *content = [[GBPrintFlippedView alloc] initWithFrame:NSZeroRect];
  CGFloat column =
      GBPrintLabelColumn(@[ @"Format for:", @"Paper Size:", @"Orientation:", @"Scale:" ]);
  CGFloat x = column + kLabelGap;
  CGFloat width = kPageSetupWidth;
  CGFloat controlWidth = width - kMargin - x;
  CGFloat y = kMargin;

  GBPrintPlaceLabel(content, @"Format for:", column, y, kControlHeight);
  [_printers setFrame:NSMakeRect(x, y, controlWidth, kControlHeight)];
  [content addSubview:_printers];
  y += kControlHeight + kNoteGap;
  [_printerNote setFrame:NSMakeRect(x + 3, y, controlWidth - 3, NSHeight([_printerNote frame]))];
  [content addSubview:_printerNote];
  y += NSHeight([_printerNote frame]) + kRowGap;

  GBPrintPlaceLabel(content, @"Paper Size:", column, y, kControlHeight);
  [_papers setFrame:NSMakeRect(x, y, controlWidth, kControlHeight)];
  [content addSubview:_papers];
  y += kControlHeight + kNoteGap;
  [_paperNote setFrame:NSMakeRect(x + 3, y, controlWidth - 3, NSHeight([_paperNote frame]))];
  [content addSubview:_paperNote];
  y += NSHeight([_paperNote frame]) + kRowGap;

  GBPrintPlaceLabel(content, @"Orientation:", column, y, kOrientationSize);
  [_portrait setFrame:NSMakeRect(x, y, kOrientationSize, kOrientationSize)];
  [_landscape
      setFrame:NSMakeRect(x + kOrientationSize + kLabelGap, y, kOrientationSize, kOrientationSize)];
  [content addSubview:_portrait];
  [content addSubview:_landscape];
  y += kOrientationSize + kRowGap;

  GBPrintPlaceLabel(content, @"Scale:", column, y, kControlHeight);
  [_scale setFrame:NSMakeRect(x, y, kNumberWidth, kControlHeight)];
  [content addSubview:_scale];
  NSTextField *percent = GBPrintLabel(@"%", NO);
  [percent setFrameOrigin:NSMakePoint(x + kNumberWidth + 4,
                                      y + floor((kControlHeight - NSHeight([percent frame])) / 2))];
  [content addSubview:percent];
  y += kControlHeight;

  if (_accessory != nil) {
    y += kRowGap;
    NSRect frame = [_accessory frame];
    width = MAX(width, NSWidth(frame) + 2 * kMargin);
    [_accessory setFrameOrigin:NSMakePoint(floor((width - NSWidth(frame)) / 2), y)];
    [content addSubview:_accessory];
    y += NSHeight(frame);
  }

  y += kMargin;
  [_ok setFrameOrigin:NSMakePoint(width - kMargin - NSWidth([_ok frame]), y)];
  [_cancel
      setFrameOrigin:NSMakePoint(NSMinX([_ok frame]) - kButtonGap - NSWidth([_cancel frame]), y)];
  [content addSubview:_ok];
  [content addSubview:_cancel];
  y += kButtonHeight + kMargin;

  [content setFrame:NSMakeRect(0, 0, width, y)];
  [self setContentView:content];
  /* The gorm windows were larger and keep that as their minimum size. */
  [self setContentMinSize:NSMakeSize(width, y)];
  [self setContentMaxSize:NSMakeSize(width, y)];
  [self setContentSize:NSMakeSize(width, y)];
  [self setDefaultButtonCell:[_ok cell]];
  [_printers setNextKeyView:_papers];
  [_papers setNextKeyView:_portrait];
  [_portrait setNextKeyView:_landscape];
  [_landscape setNextKeyView:_scale];
  [_scale setNextKeyView:_cancel];
  [_cancel setNextKeyView:_ok];
  [_ok setNextKeyView:_printers];
  [self setInitialFirstResponder:_scale];
}

- (void)gbShowPrinterNote
{
  [_printerNote setStringValue:(_printer != nil) ? [_printer note] : @""];
}

/* Fills the paper list from the printer's PPD, keeping the given paper
 * selected where the printer has it, else the printer's default. */
- (void)gbFillPapersSelecting:(NSString *)paperName
{
  NSArray *names = [_printer stringListForKey:@"PageSize" inTable:@"PPD"];
  NSArray *custom = [[_customPapers allKeys] sortedArrayUsingSelector:@selector(compare:)];
  [_papers removeAllItems];
  for (NSString *name in names) {
    [_papers addItemWithTitle:GBPPDTitle(_printer, @"PageSize", name)];
    [[_papers lastItem] setRepresentedObject:name];
  }
  /* The stock Page Setup offered these on its Custom Paper Size tab. */
  if ([custom count] > 0 && [names count] > 0) {
    [[_papers menu] addItem:[NSMenuItem separatorItem]];
  }
  for (NSString *name in custom) {
    [_papers addItemWithTitle:name];
    [[_papers lastItem] setRepresentedObject:name];
    [[_papers lastItem] setTag:kCustomPaperTag];
  }
  [_papers setEnabled:([names count] + [custom count] > 0)];
  if ([names count] + [custom count] == 0) {
    [_paperNote setStringValue:@""];
    return;
  }
  NSInteger index = [_papers indexOfItemWithRepresentedObject:paperName];
  if (index < 0) {
    index = [_papers indexOfItemWithRepresentedObject:[_printer stringForKey:@"DefaultPageSize"
                                                                     inTable:@"PPD"]];
  }
  [_papers selectItemAtIndex:MAX(index, 0)];
  [self gbShowPaperSize];
}

/* The chosen paper's size in points, portrait. */
- (NSSize)gbChosenPaperSize
{
  NSMenuItem *item = (NSMenuItem *)[_papers selectedItem];
  if ([item tag] == kCustomPaperTag) {
    return GBCustomPaperSize([_customPapers objectForKey:[item representedObject]]);
  }
  return [_printer pageSizeForPaper:[item representedObject]];
}

/* Width by height of the chosen paper, in the user's unit. */
- (void)gbShowPaperSize
{
  NSSize size = [self gbChosenPaperSize];
  double factor;
  NSString *format = GBMeasurementFormat(&factor);
  NSString *width = [NSString localizedStringWithFormat:@"%.2f", size.width * factor];
  NSString *height = [NSString localizedStringWithFormat:@"%.2f", size.height * factor];
  [_paperNote setStringValue:[NSString stringWithFormat:format, width, height]];
}

- (void)gbSelectOrientation:(NSPrintingOrientation)orientation
{
  [_portrait setState:(orientation == NSPortraitOrientation) ? NSOnState : NSOffState];
  [_landscape setState:(orientation == NSLandscapeOrientation) ? NSOnState : NSOffState];
}

- (void)gbPrinterChosen:(id)sender
{
  NSString *paperName = [[_papers selectedItem] representedObject];
  _printer = [NSPrinter printerWithName:[_printers titleOfSelectedItem]];
  [self gbShowPrinterNote];
  [self gbFillPapersSelecting:paperName];
}

- (void)gbPaperChosen:(id)sender
{
  [self gbShowPaperSize];
}

- (void)gbOrientationChosen:(id)sender
{
  [self
      gbSelectOrientation:(sender == _landscape) ? NSLandscapeOrientation : NSPortraitOrientation];
}

- (void)gbOK:(id)sender
{
  /* A scale still being typed counts. */
  if ([self makeFirstResponder:self] == NO) {
    NSBeep();
    return;
  }
  [self writePrintInfo];
  GBPrintEndDialog(NSOKButton);
}

- (void)gbCancel:(id)sender
{
  GBPrintEndDialog(NSCancelButton);
}

- (void)performClose:(id)sender
{
  [self gbCancel:sender];
}

- (NSPrintInfo *)printInfo
{
  return _info;
}

- (NSView *)accessoryView
{
  return _accessory;
}

- (void)setAccessoryView:(NSView *)view
{
  if (view == _accessory) {
    return;
  }
  [_accessory removeFromSuperview];
  _accessory = view;
  if (_ok != nil) {
    [self gbLayout];
  }
}

- (void)readPrintInfo
{
  NSArray *names = [NSPrinter printerNames];
  NSNumber *scale = [[_info dictionary] objectForKey:NSPrintScalingFactor];

  [self gbBuildIfNeeded];
  _customPapers = [[[NSUserDefaults standardUserDefaults] persistentDomainForName:NSGlobalDomain]
      objectForKey:@"GSPageLayoutCustomPaperSizes"];
  _printer = [_info printer];
  [_printers removeAllItems];
  if ([names count] == 0) {
    [_printers addItemWithTitle:GBPrintString(@"No Printers")];
    _printer = nil;
  }
  else {
    [_printers addItemsWithTitles:names];
    [_printers selectItemWithTitle:[_printer name]];
  }
  [_printers setEnabled:([names count] > 0)];
  [self gbShowPrinterNote];
  [self gbFillPapersSelecting:[_info paperName]];
  [self gbSelectOrientation:[_info orientation]];
  [_scale setIntValue:(scale != nil) ? (int)lround([scale doubleValue] * 100.0) : 100];
}

- (void)writePrintInfo
{
  NSString *paperName = [[_papers selectedItem] representedObject];
  NSPrintingOrientation orientation =
      ([_landscape state] == NSOnState) ? NSLandscapeOrientation : NSPortraitOrientation;

  [_info setPrinter:_printer];
  if (paperName != nil) {
    [_info setPaperName:paperName];
    /* -setPaperName: takes the size from the default printer's PPD. */
    [_info setPaperSize:[self gbChosenPaperSize]];
  }
  if ([[_papers selectedItem] tag] == kCustomPaperTag) {
    /* A custom paper brings its own margins, as on the stock tab. */
    NSDictionary *paper = [_customPapers objectForKey:paperName];
    [_info setTopMargin:[[paper objectForKey:@"TopMargin"] doubleValue]];
    [_info setBottomMargin:[[paper objectForKey:@"BottomMargin"] doubleValue]];
    [_info setLeftMargin:[[paper objectForKey:@"LeftMargin"] doubleValue]];
    [_info setRightMargin:[[paper objectForKey:@"RightMargin"] doubleValue]];
  }
  [_info setOrientation:orientation];
  [[_info dictionary] setObject:[NSNumber numberWithDouble:[_scale intValue] / 100.0]
                         forKey:NSPrintScalingFactor];
}

- (NSInteger)runModalWithPrintInfo:(NSPrintInfo *)printInfo
{
  NSInteger result;

  _info = printInfo;
  [self readPrintInfo];
  result = [NSApp runModalForWindow:self];
  [self orderOut:self];
  return result;
}

- (void)beginSheetWithPrintInfo:(NSPrintInfo *)printInfo
                 modalForWindow:(NSWindow *)docWindow
                       delegate:(id)delegate
                 didEndSelector:(SEL)didEndSelector
                    contextInfo:(void *)contextInfo
{
  _info = printInfo;
  [self readPrintInfo];
  [NSApp beginSheet:self
      modalForWindow:docWindow
       modalDelegate:delegate
      didEndSelector:didEndSelector
         contextInfo:contextInfo];
  /* Without sheets the call above ran the dialog to its end. */
  if (GBSheetIsActive(self) == NO) {
    [self orderOut:self];
  }
}

@end

#pragma mark - Print

@interface GBPrintPanel : NSPrintPanel <NSTextFieldDelegate>
@end

@implementation GBPrintPanel {
  NSPrintInfo *_info;
  NSView *_accessory;
  NSPrinter *_printer;
  NSPopUpButton *_printers;
  NSTextField *_printerNote;
  NSTextField *_copies;
  NSButton *_collated;
  NSButton *_allPages;
  NSButton *_rangePages;
  NSTextField *_fromPage;
  NSTextField *_toPage;
  NSPopUpButton *_perSheet;
  NSPopUpButton *_resolution;
  NSPopUpButton *_paperSource;
  NSTextField *_status;
  NSPopUpButton *_pdf;
  NSButton *_preview;
  NSButton *_cancel;
  NSButton *_print;
  NSInteger _pickedJob;
  NSString *_saveFile;
  BOOL _choosingFile;
}

+ (id)allocWithZone:(NSZone *)zone
{
  return GBPrintAllocate(self, zone);
}

/* The stock initializer loads the gorm and moves its controls into the
 * window; they are replaced as a whole. */
- (id)initWithContentRect:(NSRect)contentRect
                styleMask:(NSUInteger)style
                  backing:(NSBackingStoreType)backing
                    defer:(BOOL)defer
{
  self = [super initWithContentRect:contentRect styleMask:style backing:backing defer:defer];
  if (self == nil) {
    return nil;
  }
  [self setTitle:GBPrintString(@"Print")];

  _printers = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
  [_printers setTarget:self];
  [_printers setAction:@selector(gbPrinterChosen:)];
  _printerNote = GBPrintLabel(@"", YES);

  _copies = GBPrintNumberField(1, 999, self);
  _collated = [[NSButton alloc] initWithFrame:NSZeroRect];
  [_collated setButtonType:NSSwitchButton];
  [_collated setTitle:GBPrintString(@"Collated")];
  [_collated sizeToFit];

  _allPages = [[NSButton alloc] initWithFrame:NSZeroRect];
  _rangePages = [[NSButton alloc] initWithFrame:NSZeroRect];
  NSArray *radios = @[ _allPages, _rangePages ];
  for (NSButton *radio in radios) {
    [radio setButtonType:NSRadioButton];
    [radio setTitle:GBPrintString((radio == _allPages) ? @"All" : @"From:")];
    [radio setTarget:self];
    [radio setAction:@selector(gbPagesChosen:)];
    [radio sizeToFit];
  }
  _fromPage = GBPrintNumberField(1, 99999, self);
  _toPage = GBPrintNumberField(1, 99999, self);

  _perSheet = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
  [_perSheet addItemsWithTitles:@[ @"1", @"2", @"4", @"6", @"8" ]];
  [_perSheet sizeToFit];

  /* What the stock panel kept on its Options sheet: rows shown only for a
   * printer whose PPD offers the choice. */
  _resolution = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];
  _paperSource = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:NO];

  _status = GBPrintLabel(@"", YES);

  _pdf = [[NSPopUpButton alloc] initWithFrame:NSZeroRect pullsDown:YES];
  [_pdf addItemWithTitle:GBPrintString(@"PDF")];
  [_pdf addItemWithTitle:GBPrintString(@"Save as PDF...")];
  [[_pdf lastItem] setRepresentedObject:@"pdf"];
  [_pdf addItemWithTitle:GBPrintString(@"Save as PostScript...")];
  [[_pdf lastItem] setRepresentedObject:@"ps"];
  [_pdf setTarget:self];
  [_pdf setAction:@selector(gbSaveChosen:)];
  /* A pull-down shows its first item only, so it is as wide as that title
   * and the arrow, not as the longest command in its menu. */
  [_pdf setFrameSize:NSMakeSize(ceil(NSWidth([GBPrintLabel(GBPrintString(@"PDF"), NO) frame])) + 40,
                                kButtonHeight)];

  _preview = GBPrintButton(GBPrintString(@"Preview"), self, @selector(gbPreview:));
  _cancel = GBPrintButton(GBPrintString(@"Cancel"), self, @selector(gbCancel:));
  [_cancel setKeyEquivalent:@"\e"];
  _print = GBPrintButton(GBPrintString(@"Print"), self, @selector(gbPrint:));
  [_print setKeyEquivalent:@"\r"];
  [self gbLayout];
  return self;
}

- (void)gbLayout
{
  NSView *content = [[GBPrintFlippedView alloc] initWithFrame:NSZeroRect];
  CGFloat column = GBPrintLabelColumn(
      @[ @"Printer:", @"Copies:", @"Pages:", @"Layout:", @"Resolution:", @"Paper Source:" ]);
  CGFloat x = column + kLabelGap;
  CGFloat width = kPrintWidth;
  CGFloat y = kMargin;
  NSTextField *label;

  GBPrintPlaceLabel(content, @"Printer:", column, y, kControlHeight);
  [_printers setFrame:NSMakeRect(x, y, width - kMargin - x, kControlHeight)];
  [content addSubview:_printers];
  y += kControlHeight + kNoteGap;
  [_printerNote
      setFrame:NSMakeRect(x + 3, y, width - kMargin - x - 3, NSHeight([_printerNote frame]))];
  [content addSubview:_printerNote];
  y += NSHeight([_printerNote frame]) + kRowGap;

  NSBox *line = [[NSBox alloc] initWithFrame:NSMakeRect(kMargin, y, width - 2 * kMargin, 1)];
  [line setBoxType:NSBoxSeparator];
  [content addSubview:line];
  y += 1 + kRowGap;

  GBPrintPlaceLabel(content, @"Copies:", column, y, kControlHeight);
  [_copies setFrameOrigin:NSMakePoint(x, y)];
  [content addSubview:_copies];
  [_collated setFrameOrigin:NSMakePoint(x + kNumberWidth + kButtonGap,
                                        y + floor((kControlHeight - kCheckHeight) / 2))];
  [_collated setFrameSize:NSMakeSize(NSWidth([_collated frame]), kCheckHeight)];
  [content addSubview:_collated];
  y += kControlHeight + kRowGap;

  GBPrintPlaceLabel(content, @"Pages:", column, y, kCheckHeight);
  [_allPages setFrame:NSMakeRect(x, y, NSWidth([_allPages frame]), kCheckHeight)];
  [content addSubview:_allPages];
  y += kCheckHeight + kNoteGap;
  [_rangePages setFrame:NSMakeRect(x, y + floor((kControlHeight - kCheckHeight) / 2),
                                   NSWidth([_rangePages frame]), kCheckHeight)];
  [content addSubview:_rangePages];
  CGFloat fieldX = NSMaxX([_rangePages frame]) + 4;
  [_fromPage setFrameOrigin:NSMakePoint(fieldX, y)];
  [content addSubview:_fromPage];
  label = GBPrintLabel(GBPrintString(@"to:"), NO);
  [label setFrameOrigin:NSMakePoint(NSMaxX([_fromPage frame]) + 6,
                                    y + floor((kControlHeight - NSHeight([label frame])) / 2))];
  [content addSubview:label];
  [_toPage setFrameOrigin:NSMakePoint(NSMaxX([label frame]) + 6, y)];
  [content addSubview:_toPage];
  y += kControlHeight + kRowGap;

  GBPrintPlaceLabel(content, @"Layout:", column, y, kControlHeight);
  label = GBPrintLabel(GBPrintString(@"Pages per Sheet:"), NO);
  [label setFrameOrigin:NSMakePoint(x, y + floor((kControlHeight - NSHeight([label frame])) / 2))];
  [content addSubview:label];
  [_perSheet setFrame:NSMakeRect(NSMaxX([label frame]) + kLabelGap, y,
                                 MAX(NSWidth([_perSheet frame]), 60), kControlHeight)];
  [content addSubview:_perSheet];
  y += kControlHeight;

  NSArray *options = @[ @[ @"Resolution:", _resolution ], @[ @"Paper Source:", _paperSource ] ];
  for (NSArray *option in options) {
    NSPopUpButton *popUp = [option objectAtIndex:1];
    if ([popUp numberOfItems] == 0) {
      continue;
    }
    y += kRowGap;
    GBPrintPlaceLabel(content, [option objectAtIndex:0], column, y, kControlHeight);
    [popUp setFrame:NSMakeRect(x, y, MIN(220, width - kMargin - x), kControlHeight)];
    [content addSubview:popUp];
    y += kControlHeight;
  }

  if (_accessory != nil) {
    y += kRowGap;
    NSRect frame = [_accessory frame];
    width = MAX(width, NSWidth(frame) + 2 * kMargin);
    [_accessory setFrameOrigin:NSMakePoint(floor((width - NSWidth(frame)) / 2), y)];
    [content addSubview:_accessory];
    y += NSHeight(frame);
  }

  y += kNoteGap;
  [_status setFrame:NSMakeRect(kMargin, y, width - 2 * kMargin, NSHeight([_status frame]))];
  [content addSubview:_status];
  y += NSHeight([_status frame]) + kRowGap;

  [_pdf setFrameOrigin:NSMakePoint(kMargin, y)];
  [_preview setFrameOrigin:NSMakePoint(NSMaxX([_pdf frame]) + kButtonGap, y)];
  [_print setFrameOrigin:NSMakePoint(width - kMargin - NSWidth([_print frame]), y)];
  [_cancel setFrameOrigin:NSMakePoint(
                              NSMinX([_print frame]) - kButtonGap - NSWidth([_cancel frame]), y)];
  [content addSubview:_pdf];
  [content addSubview:_preview];
  [content addSubview:_cancel];
  [content addSubview:_print];
  y += kButtonHeight + kMargin;

  [content setFrame:NSMakeRect(0, 0, width, y)];
  [self setContentView:content];
  /* The gorm windows were larger and keep that as their minimum size. */
  [self setContentMinSize:NSMakeSize(width, y)];
  [self setContentMaxSize:NSMakeSize(width, y)];
  [self setContentSize:NSMakeSize(width, y)];
  [self setDefaultButtonCell:[_print cell]];
  [_printers setNextKeyView:_copies];
  [_copies setNextKeyView:_collated];
  [_collated setNextKeyView:_allPages];
  [_allPages setNextKeyView:_rangePages];
  [_rangePages setNextKeyView:_fromPage];
  [_fromPage setNextKeyView:_toPage];
  [_toPage setNextKeyView:_perSheet];
  [_perSheet setNextKeyView:_resolution];
  [_resolution setNextKeyView:_paperSource];
  [_paperSource setNextKeyView:_pdf];
  [_pdf setNextKeyView:_preview];
  [_preview setNextKeyView:_cancel];
  [_cancel setNextKeyView:_print];
  [_print setNextKeyView:_printers];
  [self setInitialFirstResponder:_copies];
}

- (void)gbSelectAllPages:(BOOL)all
{
  [_allPages setState:all ? NSOnState : NSOffState];
  [_rangePages setState:all ? NSOffState : NSOnState];
}

- (void)gbPrinterChosen:(id)sender
{
  _printer = [NSPrinter printerWithName:[_printers titleOfSelectedItem]];
  [_printerNote setStringValue:[_printer note]];
  [self gbFillPrinterOptions:[[_info dictionary] objectForKey:NSPrintJobFeatures]];
  [self gbLayout];
}

/* Fills a popup with the choices of one PPD option, each represented by
 * its job feature ("Resolution/600dpi"), and selects the one the print info
 * asked for, else the printer's default. */
- (void)gbFill:(NSPopUpButton *)popUp option:(NSString *)key features:(NSDictionary *)features
{
  NSArray *choices = [_printer stringListForKey:key inTable:@"PPD"];
  NSString *wanted = [features objectForKey:key];
  NSString *standard = [_printer stringForKey:[@"Default" stringByAppendingString:key]
                                      inTable:@"PPD"];

  [popUp removeAllItems];
  for (NSString *choice in choices) {
    [popUp addItemWithTitle:GBPPDTitle(_printer, key, choice)];
    [[popUp lastItem] setRepresentedObject:[NSString stringWithFormat:@"%@/%@", key, choice]];
  }
  if ([popUp numberOfItems] == 0) {
    return;
  }
  NSInteger index = [popUp indexOfItemWithRepresentedObject:wanted];
  if (index < 0) {
    index = [popUp
        indexOfItemWithRepresentedObject:[NSString stringWithFormat:@"%@/%@", key, standard]];
  }
  [popUp selectItemAtIndex:MAX(index, 0)];
}

- (void)gbFillPrinterOptions:(NSDictionary *)features
{
  [self gbFill:_resolution option:@"Resolution" features:features];
  [self gbFill:_paperSource option:@"InputSlot" features:features];
  /* Manual feed is a PPD option of its own; the stock panel offered it as
   * the first paper source. */
  if ([_printer stringForKey:@"DefaultManualFeed" inTable:@"PPD"] != nil) {
    [_paperSource insertItemWithTitle:GBPrintString(@"Manual Feed") atIndex:0];
    [[_paperSource itemAtIndex:0] setRepresentedObject:@"ManualFeed/True"];
    if ([[features objectForKey:@"ManualFeed"] isEqual:@"ManualFeed/True"]) {
      [_paperSource selectItemAtIndex:0];
    }
    else if ([_paperSource numberOfItems] == 1) {
      [_paperSource removeAllItems];
    }
  }
}

/* The feature chosen in a popup, or nil where it is the printer's default
 * (a job without the feature gets the default anyway). */
- (NSString *)gbChosenFeature:(NSPopUpButton *)popUp option:(NSString *)key
{
  NSString *chosen = [[popUp selectedItem] representedObject];
  NSString *standard =
      [NSString stringWithFormat:@"%@/%@", key,
                                 [_printer stringForKey:[@"Default" stringByAppendingString:key]
                                                inTable:@"PPD"]];
  if (chosen == nil || [chosen isEqual:standard]) {
    return nil;
  }
  return chosen;
}

- (void)gbPagesChosen:(id)sender
{
  [self gbSelectAllPages:(sender == _allPages)];
  if (sender == _rangePages) {
    [self makeFirstResponder:_fromPage];
  }
}

/* Typing a page number means printing a range. */
- (void)controlTextDidChange:(NSNotification *)note
{
  id field = [note object];
  if (field == _fromPage || field == _toPage) {
    [self gbSelectAllPages:NO];
  }
}

/* The pull-down's menu stays on screen until its tracking returns, so the
 * save panel comes up once it has. */
- (void)gbSaveChosen:(id)sender
{
  NSArray *modes = @[ NSDefaultRunLoopMode, NSModalPanelRunLoopMode ];
  [self performSelector:@selector(gbSaveAs:)
             withObject:[[_pdf selectedItem] representedObject]
             afterDelay:0
                inModes:modes];
}

/* The document being printed stays the main window while the dialog is key;
 * the file goes next to it, named like it. */
- (NSString *)gbSaveDirectory
{
  NSString *file = [[NSApp mainWindow] representedFilename];
  if ([file length] > 0) {
    return [file stringByDeletingLastPathComponent];
  }
  return [[NSSavePanel savePanel] directory];
}

- (NSString *)gbSaveNameWithType:(NSString *)type
{
  NSWindow *document = [NSApp mainWindow];
  NSString *file = [document representedFilename];
  NSString *name = ([file length] > 0) ? [file lastPathComponent] : [document title];
  if ([name length] == 0) {
    return @"";
  }
  return [[name stringByDeletingPathExtension] stringByAppendingPathExtension:type];
}

- (void)gbSaveAs:(NSString *)type
{
  /* The perform is queued in both modes the dialog may run in, and GNUstep
   * retires it only once the first run returns: the save panel's modal
   * loop would run it again meanwhile. */
  if (_choosingFile) {
    return;
  }
  _choosingFile = YES;

  /* A panel of its own: the shared one keeps the file types set here for
   * the application's next Save, and what its last sheet left on it. */
  NSSavePanel *panel = [[[[GSTheme theme] savePanelClass] alloc] init];
  NSInteger result;
  [panel setAllowedFileTypes:@[ type ]];
  result = [panel runModalForDirectory:[self gbSaveDirectory] file:[self gbSaveNameWithType:type]];
  _choosingFile = NO;
  if (result != NSFileHandlingPanelOKButton) {
    return;
  }
  _saveFile = [[panel URL] path];
  [self gbFinish:GBPickedSave];
}

- (void)gbPreview:(id)sender
{
  [self gbFinish:GBPickedPreview];
}

- (void)gbPrint:(id)sender
{
  [self gbFinish:GBPickedPrint];
}

- (void)gbCancel:(id)sender
{
  [self gbFinish:GBPickedCancel];
}

- (void)performClose:(id)sender
{
  [self gbCancel:sender];
}

/* A page range the operation can use: both ends given, in order. */
- (BOOL)gbPageRangeIsValid
{
  if ([_allPages state] == NSOnState) {
    return YES;
  }
  return [_fromPage intValue] >= 1 && [_toPage intValue] >= [_fromPage intValue];
}

- (void)gbFinish:(NSInteger)job
{
  if (job != GBPickedCancel) {
    /* Numbers still being typed count. */
    if ([self makeFirstResponder:self] == NO || [self gbPageRangeIsValid] == NO) {
      NSBeep();
      [self makeFirstResponder:([_fromPage intValue] >= 1) ? _toPage : _fromPage];
      return;
    }
  }
  _pickedJob = job;
  [self _finalWritePrintInfo:_info];
  GBPrintEndDialog((job == GBPickedCancel) ? NSCancelButton : NSOKButton);
}

- (NSPrintInfo *)printInfo
{
  return _info;
}

- (NSView *)accessoryView
{
  return _accessory;
}

- (void)setAccessoryView:(NSView *)view
{
  if (view == _accessory) {
    return;
  }
  [_accessory removeFromSuperview];
  _accessory = view;
  [self gbLayout];
}

/* NSPrintOperation reports its progress here while the job is made. */
- (void)_setStatusStringValue:(NSString *)string
{
  [_status setStringValue:string];
}

- (void)_updateFromPrintInfo:(NSPrintInfo *)info
{
  NSDictionary *dict = [info dictionary];
  NSArray *names = [NSPrinter printerNames];
  NSNumber *copies = [dict objectForKey:NSPrintCopies];
  NSNumber *collate = [dict objectForKey:NSPrintMustCollate];
  int perSheet = [[dict objectForKey:NSPrintPagesPerSheet] intValue];

  _printer = [info printer];
  [_printers removeAllItems];
  if ([names count] == 0) {
    [_printers addItemWithTitle:GBPrintString(@"No Printers")];
    _printer = nil;
  }
  else {
    [_printers addItemsWithTitles:names];
    [_printers selectItemWithTitle:[_printer name]];
  }
  [_printers setEnabled:([names count] > 0)];
  [_print setEnabled:([names count] > 0)];
  [_printerNote setStringValue:(_printer != nil) ? [_printer note] : @""];

  [_copies setIntValue:([copies intValue] > 0) ? [copies intValue] : 1];
  /* Collated copies are what a document is printed with unless asked. */
  [_collated setState:(collate == nil || [collate boolValue]) ? NSOnState : NSOffState];
  /* Every print starts with the whole document, as the stock panel does. */
  [self gbSelectAllPages:YES];
  [_fromPage setStringValue:@""];
  [_toPage setStringValue:@""];
  if ([_perSheet indexOfItemWithTitle:[NSString stringWithFormat:@"%d", perSheet]] < 0) {
    perSheet = 1;
  }
  [_perSheet selectItemWithTitle:[NSString stringWithFormat:@"%d", perSheet]];
  [self gbFillPrinterOptions:[dict objectForKey:NSPrintJobFeatures]];
  [self gbLayout];
  [_status setStringValue:@""];
  _saveFile = nil;
  _pickedJob = GBPickedCancel;
}

- (void)_finalWritePrintInfo:(NSPrintInfo *)info
{
  NSMutableDictionary *dict = [info dictionary];
  NSString *job;

  [info setPrinter:_printer];
  [dict setObject:[NSNumber numberWithInt:[_copies intValue]] forKey:NSPrintCopies];
  [dict setObject:[NSNumber numberWithBool:([_collated state] == NSOnState)]
           forKey:NSPrintMustCollate];
  if ([_allPages state] == NSOnState) {
    [dict setObject:[NSNumber numberWithBool:YES] forKey:NSPrintAllPages];
  }
  else {
    [dict setObject:[NSNumber numberWithInt:[_fromPage intValue]] forKey:NSPrintFirstPage];
    [dict setObject:[NSNumber numberWithInt:[_toPage intValue]] forKey:NSPrintLastPage];
    [dict setObject:[NSNumber numberWithBool:NO] forKey:NSPrintAllPages];
  }
  [dict setObject:[NSNumber numberWithInt:[[_perSheet titleOfSelectedItem] intValue]]
           forKey:NSPrintPagesPerSheet];

  /* Job features in the stock panel's form, "Option/Choice" under the
   * option's name; the CUPS backend passes them on as job options. */
  NSMutableDictionary *features = [[dict objectForKey:NSPrintJobFeatures] mutableCopy];
  if (features == nil) {
    features = [NSMutableDictionary dictionary];
  }
  [features removeObjectsForKeys:@[ @"Resolution", @"InputSlot", @"ManualFeed" ]];
  [dict removeObjectForKey:NSPrintPaperFeed];
  [dict removeObjectForKey:NSPrintManualFeed];
  NSString *resolution = [self gbChosenFeature:_resolution option:@"Resolution"];
  if (resolution != nil) {
    [features setObject:resolution forKey:@"Resolution"];
  }
  NSString *source = [[_paperSource selectedItem] representedObject];
  if ([source isEqual:@"ManualFeed/True"]) {
    [features setObject:source forKey:@"ManualFeed"];
    [dict setObject:[NSNumber numberWithBool:YES] forKey:NSPrintManualFeed];
  }
  else if (source != nil) {
    [dict setObject:source forKey:NSPrintPaperFeed];
    source = [self gbChosenFeature:_paperSource option:@"InputSlot"];
    if (source != nil) {
      [features setObject:source forKey:@"InputSlot"];
    }
  }
  if ([features count] > 0) {
    [dict setObject:features forKey:NSPrintJobFeatures];
  }
  else {
    [dict removeObjectForKey:NSPrintJobFeatures];
  }

  /* A path left from an earlier Save as PDF would send this job to that
   * file too: the CUPS backend writes wherever the key points. */
  [dict removeObjectForKey:NSPrintSavePath];
  switch (_pickedJob) {
    case GBPickedSave:
      job = NSPrintSaveJob;
      [dict setObject:_saveFile forKey:NSPrintSavePath];
      break;
    case GBPickedPreview:
      job = NSPrintPreviewJob;
      break;
    case GBPickedPrint:
      job = NSPrintSpoolJob;
      break;
    default:
      job = NSPrintCancelJob;
      break;
  }
  [info setJobDisposition:job];
}

- (NSInteger)runModalWithPrintInfo:(NSPrintInfo *)printInfo
{
  NSInteger result;

  _info = printInfo;
  [self _updateFromPrintInfo:_info];
  result = [NSApp runModalForWindow:self];
  /* NSPrintOperation orders the panel out once the job is made, so its
   * progress can show here meanwhile. */
  return result;
}

- (void)beginSheetWithPrintInfo:(NSPrintInfo *)printInfo
                 modalForWindow:(NSWindow *)docWindow
                       delegate:(id)delegate
                 didEndSelector:(SEL)didEndSelector
                    contextInfo:(void *)contextInfo
{
  _info = printInfo;
  [self _updateFromPrintInfo:_info];
  [NSApp beginSheet:self
      modalForWindow:docWindow
       modalDelegate:delegate
      didEndSelector:didEndSelector
         contextInfo:contextInfo];
  /* Without sheets the call above ran the dialog to its end. */
  if (GBSheetIsActive(self) == NO) {
    [self orderOut:self];
  }
}

@end

#pragma mark - Theme

/* libs-gui asks the active theme which classes make the shared dialogs.  The
 * layout is not a look, so the GSTheme base implementations are swizzled
 * here and hold under every theme that does not override them without
 * calling super. */
@implementation GSTheme (GBPrintPanels)

- (Class)gb_pageLayoutClass
{
  return [GBPageLayout class];
}

- (Class)gb_printPanelClass
{
  return [GBPrintPanel class];
}

+ (void)load
{
  Class c = objc_getClass("GSTheme");
  Method m = class_getInstanceMethod(c, @selector(pageLayoutClass));
  Method g = class_getInstanceMethod(c, @selector(gb_pageLayoutClass));
  method_exchangeImplementations(m, g);
  m = class_getInstanceMethod(c, @selector(printPanelClass));
  g = class_getInstanceMethod(c, @selector(gb_printPanelClass));
  method_exchangeImplementations(m, g);
}

@end
