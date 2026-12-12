/* t_InactiveToolbarControls.m - ObjectTesting coverage for the controls in
 * the toolbar of a window that is not key, under the Eau theme.
 *
 * The rules proven here (behavioral spec, gershwin-eau-theme):
 *
 *  1. A bordered button, a pop-up button, a segmented control and a search
 *     field in the toolbar of a window that is not key are drawn lighter, faded toward the flat toolbar
 *     behind them, so the window being worked in stands out.
 *  2. They are not drawn as disabled: they stay clearly visible, darker
 *     than a disabled control would be.
 *  3. In the key window they are drawn as before.
 *  4. A button outside a toolbar looks the same whether its window is key
 *     or not.
 *  5. The main window keeps them as they are while another window, an
 *     inspector or other panel, takes the keys.
 *  6. Text being typed into the search field fades with the field.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_InactiveToolbarControls -GSTheme $PWD/../Eau.theme
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSToolbarView.h>
#import "Testing.h"

@interface NSToolbar (TestToolbarView)
- (GSToolbarView *) _toolbarView;
@end

/* Longer than a tagged small string: a file whose string literals all fit
 * into tagged pointers emits no constant string section, and the runtime's
 * section bounds then fail to link. */
static NSString * const kButtonItem = @"InactiveToolbarButtonItem";
static NSString * const kSegmentsItem = @"InactiveToolbarSegmentsItem";
static NSString * const kSearchItem = @"InactiveToolbarSearchItem";
static NSString * const kPopUpItem = @"InactiveToolbarPopUpItem";

/* Hands the toolbar a textured button, a segmented control, a search field
 * and a pop-up button. */
@interface ToolbarSource : NSObject
{
@public
  NSButton *button;
  NSSegmentedControl *segments;
  NSSearchField *search;
  NSPopUpButton *popUp;
}
@end

@implementation ToolbarSource

- (id) init
{
  self = [super init];
  if (self != nil)
    {
      button = [[NSButton alloc] initWithFrame: NSMakeRect(0, 0, 48, 24)];
      [button setBezelStyle: NSTexturedRoundedBezelStyle];
      [button setTitle: @"Go"];
      segments = [[NSSegmentedControl alloc] initWithFrame: NSMakeRect(0, 0, 80, 24)];
      [segments setSegmentCount: 2];
      [segments setLabel: @"One" forSegment: 0];
      [segments setLabel: @"Two" forSegment: 1];
      [segments setWidth: 40 forSegment: 0];
      [segments setWidth: 40 forSegment: 1];
      search = [[NSSearchField alloc] initWithFrame: NSMakeRect(0, 0, 120, 22)];
      [search setStringValue: @"Find"];
      popUp = [[NSPopUpButton alloc] initWithFrame: NSMakeRect(0, 0, 90, 24) pullsDown: NO];
      [popUp addItemWithTitle: @"Choice"];
    }
  return self;
}

- (NSToolbarItem *) toolbar: (NSToolbar *)toolbar
      itemForItemIdentifier: (NSString *)identifier
  willBeInsertedIntoToolbar: (BOOL)flag
{
  NSToolbarItem *item = [[[NSToolbarItem alloc] initWithItemIdentifier: identifier] autorelease];
  NSView *view = (NSView *)segments;

  if ([identifier isEqualToString: kButtonItem])
    {
      view = button;
    }
  else if ([identifier isEqualToString: kSearchItem])
    {
      view = search;
    }
  else if ([identifier isEqualToString: kPopUpItem])
    {
      view = popUp;
    }

  [item setView: view];
  [item setMinSize: [view frame].size];
  [item setMaxSize: [view frame].size];
  return item;
}

- (NSArray *) toolbarDefaultItemIdentifiers: (NSToolbar *)toolbar
{
  return [NSArray arrayWithObjects: kButtonItem, kSegmentsItem, kSearchItem, kPopUpItem, nil];
}

- (NSArray *) toolbarAllowedItemIdentifiers: (NSToolbar *)toolbar
{
  return [self toolbarDefaultItemIdentifiers: toolbar];
}

@end

/* Gray level, 0-255, of the darkest pixel the view shows of control: its
 * label, which fades with the control. */
static int darkestOf(NSView *control)
{
  NSView *view = [[control window] contentView];
  NSRect r;
  NSBitmapImageRep *rep;
  int darkest = 255;
  NSInteger x, y;

  [[control window] display];
  view = [view superview] != nil ? [view superview] : view;
  rep = [view bitmapImageRepForCachingDisplayInRect: [view bounds]];
  [view cacheDisplayInRect: [view bounds] toBitmapImageRep: rep];
  r = [view convertRect: [control bounds] fromView: control];
  for (y = NSMinY(r) + 2; y < NSMaxY(r) - 2; y++)
    {
      for (x = NSMinX(r) + 2; x < NSMaxX(r) - 2; x++)
        {
          NSInteger row = [view isFlipped] ? y : (NSInteger)NSHeight([view bounds]) - 1 - y;
          NSColor *c = [[rep colorAtX: x y: row]
            colorUsingColorSpaceName: NSCalibratedWhiteColorSpace];
          int gray = (int)lround([c whiteComponent] * 255.0);

          darkest = MIN(darkest, gray);
        }
    }
  return darkest;
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  NSToolbar *toolbar;
  ToolbarSource *source;
  NSButton *plain;
  int keyButton, keySegments, keySearch, keyPopUp, keyPlain;
  int backButton, backSegments, backSearch, backPopUp, backPlain;
  int disabled;

  [NSApplication sharedApplication];

  START_SET("controls in the toolbar of a window that is not key")
  window = [[NSWindow alloc]
    initWithContentRect: NSMakeRect(100, 100, 500, 120)
              styleMask: NSTitledWindowMask
                backing: NSBackingStoreBuffered
                  defer: NO];
  source = [ToolbarSource new];
  toolbar = [[NSToolbar alloc] initWithIdentifier: kButtonItem];
  [toolbar setDelegate: (id)source];
  [toolbar setDisplayMode: NSToolbarDisplayModeIconOnly];
  [window setTitle: kSegmentsItem];
  [window setToolbar: toolbar];
  plain = [[NSButton alloc] initWithFrame: NSMakeRect(20, 20, 80, 24)];
  [plain setTitle: @"Plain"];
  [[window contentView] addSubview: plain];
  [window orderFront: nil];

  [window makeKeyWindow];
  keyButton = darkestOf(source->button);
  keySegments = darkestOf(source->segments);
  keySearch = darkestOf(source->search);
  keyPopUp = darkestOf(source->popUp);
  keyPlain = darkestOf(plain);

  [window resignKeyWindow];
  backButton = darkestOf(source->button);
  backSegments = darkestOf(source->segments);
  backSearch = darkestOf(source->search);
  backPopUp = darkestOf(source->popUp);
  backPlain = darkestOf(plain);

  [source->button setEnabled: NO];
  disabled = darkestOf(source->button);
  [source->button setEnabled: YES];

  PASS(backButton >= keyButton + 75,
    "a toolbar button is lighter when its window is not key (%d, key %d)",
    backButton, keyButton);
  PASS(backSegments >= keySegments + 75,
    "a toolbar segmented control is lighter when its window is not key (%d, key %d)",
    backSegments, keySegments);
  PASS(backSearch >= keySearch + 75,
    "a toolbar search field is lighter when its window is not key (%d, key %d)",
    backSearch, keySearch);
  PASS(backPopUp >= keyPopUp + 75,
    "a toolbar pop-up button is lighter when its window is not key (%d, key %d)",
    backPopUp, keyPopUp);
  PASS(backButton < disabled,
    "it is not drawn as disabled (%d, disabled %d)", backButton, disabled);
  PASS(backPlain == keyPlain,
    "a button outside the toolbar does not change (%d, key %d)", backPlain, keyPlain);

  [window makeKeyWindow];
  PASS(darkestOf(source->button) == keyButton && darkestOf(source->segments) == keySegments
    && darkestOf(source->search) == keySearch,
    "in the key window the toolbar controls are drawn as before");

  [window makeMainWindow];
  [window resignKeyWindow];
  PASS([window isMainWindow] && darkestOf(source->button) == keyButton
    && darkestOf(source->search) == keySearch,
    "the main window keeps them while another window takes the keys (%d, key %d)",
    darkestOf(source->button), keyButton);
  [window resignMainWindow];
  PASS(darkestOf(source->button) == backButton,
    "they fade once it is no longer the main window either (%d)", darkestOf(source->button));

  [window makeKeyWindow];
  [window makeFirstResponder: source->search];
  keySearch = darkestOf(source->search);
  [window resignKeyWindow];
  backSearch = darkestOf(source->search);
  PASS([[window firstResponder] isKindOfClass: [NSTextView class]]
    && backSearch >= keySearch + 75,
    "text being typed into the search field fades with it (%d, key %d)",
    backSearch, keySearch);
  END_SET("controls in the toolbar of a window that is not key")

  [arp release];
  return 0;
}
