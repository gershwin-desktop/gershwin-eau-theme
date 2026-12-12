/* t_ToolbarGradient.m - ObjectTesting coverage for the background of a
 * window's toolbar under the Eau theme.
 *
 * The rules proven here (behavioral spec, gershwin-eau-theme):
 *
 *  1. The toolbar is a gradient, light gray at the top (white 0.92) and a
 *     little darker at the bottom (white 0.82), the same as the top bars
 *     apps draw themselves (AppGarden, Player), so every app's top area
 *     looks alike.
 *  2. Its bottom edge is a one pixel hairline in the grid color.
 *  3. Redrawing part of the toolbar gives the same pixels as drawing all
 *     of it: the gradient spans the whole toolbar, not the redrawn part.
 *  4. Only the toolbar of the key or the main window has the gradient;
 *     another window's is flat window gray, with the same hairline.  The
 *     main window keeps it while a panel takes the keys.
 *  5. A window's toolbar is redrawn when the window becomes or stops
 *     being key or main.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_ToolbarGradient -GSTheme $PWD/../Eau.theme
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import <GNUstepGUI/GSToolbarView.h>
#import "Testing.h"

/* Draws the theme's toolbar background the way GSToolbarView does. */
@interface BarView : NSView
@end

@implementation BarView
- (void) drawRect: (NSRect)rect
{
  [[GSTheme theme] drawToolbarRect: rect
                             frame: [self frame]
                        borderMask: GSToolbarViewBottomBorder];
}
@end

/* A borderless window can be key or main only if it says so. */
@interface KeyableWindow : NSWindow
@end

@implementation KeyableWindow
- (BOOL) canBecomeKeyWindow
{
  return YES;
}

- (BOOL) canBecomeMainWindow
{
  return YES;
}
@end

@interface NSToolbar (TestToolbarView)
- (GSToolbarView *) _toolbarView;
@end

/* Longer than a tagged small string: a file whose string literals all fit
 * into tagged pointers emits no constant string section, and the runtime's
 * section bounds then fail to link. */
static NSString * const kWindowTitle = @"Toolbar background gradient";

static const NSInteger kWidth = 120;
static const NSInteger kHeight = 52;

/* Gray level, 0-255, of row y counted from the top, in the middle. */
static int grayAt(NSBitmapImageRep *rep, NSInteger y)
{
  NSColor *c = [[rep colorAtX: kWidth / 2 y: y]
    colorUsingColorSpaceName: NSCalibratedWhiteColorSpace];
  return (int)lround([c whiteComponent] * 255.0);
}

static NSBitmapImageRep *capture(NSView *view, NSRect dirty)
{
  NSBitmapImageRep *rep;

  /* GNUstep's cacheDisplayInRect: copies the window's backing store and
   * does not draw, so draw first. */
  [view displayRect: dirty];
  rep = [view bitmapImageRepForCachingDisplayInRect: [view bounds]];
  [view cacheDisplayInRect: [view bounds] toBitmapImageRep: rep];
  return rep;
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  BarView *view;
  NSBitmapImageRep *full, *part;
  int grid, flat;
  NSWindow *titled;
  NSToolbar *toolbar;
  GSToolbarView *barView;

  [NSApplication sharedApplication];

  START_SET("toolbar background")
  window = [[KeyableWindow alloc]
    initWithContentRect: NSMakeRect(100, 100, kWidth, kHeight)
              styleMask: NSBorderlessWindowMask
                backing: NSBackingStoreBuffered
                  defer: NO];
  view = [[BarView alloc] initWithFrame: NSMakeRect(0, 0, kWidth, kHeight)];
  [window setTitle: kWindowTitle];
  [[window contentView] addSubview: view];
  [window orderFront: nil];
  [window makeKeyWindow];

  full = capture(view, [view bounds]);
  grid = (int)lround([[[NSColor gridColor]
    colorUsingColorSpaceName: NSCalibratedWhiteColorSpace] whiteComponent] * 255.0);

  PASS(abs(grayAt(full, 0) - 235) <= 2,
    "the top of the toolbar is white 0.92 (%d)", grayAt(full, 0));
  PASS(abs(grayAt(full, kHeight - 2) - 209) <= 2,
    "just above its bottom edge it is white 0.82 (%d)", grayAt(full, kHeight - 2));
  PASS(grayAt(full, kHeight / 2) < grayAt(full, 1)
    && grayAt(full, kHeight / 2) > grayAt(full, kHeight - 2),
    "it darkens steadily from top to bottom");
  PASS(abs(grayAt(full, kHeight - 1) - grid) <= 1,
    "its bottom edge is a hairline in the grid color (%d, want %d)",
    grayAt(full, kHeight - 1), grid);

  /* The upper half alone, as an expose of the area under a menu would. */
  part = capture(view, NSMakeRect(0, kHeight / 2, kWidth, kHeight / 2));
  PASS(grayAt(part, 0) == grayAt(full, 0) && grayAt(part, kHeight / 4) == grayAt(full, kHeight / 4),
    "redrawing part of it draws the same gradient (%d, %d)",
    grayAt(part, 0), grayAt(part, kHeight / 4));

  [window makeMainWindow];
  [window resignKeyWindow];
  part = capture(view, [view bounds]);
  PASS(grayAt(part, 0) == grayAt(full, 0) && grayAt(part, kHeight - 2) == grayAt(full, kHeight - 2),
    "the main window keeps the gradient while another window takes the keys (%d, %d)",
    grayAt(part, 0), grayAt(part, kHeight - 2));
  [window resignMainWindow];
  full = capture(view, [view bounds]);
  flat = (int)lround([[[NSColor windowBackgroundColor]
    colorUsingColorSpaceName: NSCalibratedWhiteColorSpace] whiteComponent] * 255.0);
  PASS(grayAt(full, 0) == flat && grayAt(full, kHeight - 2) == flat,
    "a window that is not key has a flat window gray toolbar (%d, %d, want %d)",
    grayAt(full, 0), grayAt(full, kHeight - 2), flat);
  PASS(abs(grayAt(full, kHeight - 1) - grid) <= 1,
    "with the same hairline at its bottom edge (%d, want %d)",
    grayAt(full, kHeight - 1), grid);
  END_SET("toolbar background")

  START_SET("toolbar redrawn on key changes")
  titled = [[NSWindow alloc]
    initWithContentRect: NSMakeRect(300, 100, 200, 100)
              styleMask: NSTitledWindowMask
                backing: NSBackingStoreBuffered
                  defer: NO];
  toolbar = [[NSToolbar alloc] initWithIdentifier: kWindowTitle];
  [titled setTitle: kWindowTitle];
  [titled setToolbar: toolbar];
  [titled orderFront: nil];
  barView = [toolbar _toolbarView];

  [titled makeKeyWindow];
  [titled display];
  [titled resignKeyWindow];
  PASS([barView needsDisplay], "a toolbar is redrawn when its window stops being key");
  [titled display];
  [titled makeKeyWindow];
  PASS([barView needsDisplay], "a toolbar is redrawn when its window becomes key");
  [titled display];
  [titled makeMainWindow];
  PASS([barView needsDisplay], "a toolbar is redrawn when its window becomes main");
  [titled display];
  [titled resignMainWindow];
  PASS([barView needsDisplay], "a toolbar is redrawn when its window stops being main");
  END_SET("toolbar redrawn on key changes")

  [arp release];
  return 0;
}
