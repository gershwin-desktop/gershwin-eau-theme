/* t_PopUpFace.m - ObjectTesting coverage for the closed face of a pop-up
 * button under the Eau theme.
 *
 * The rules proven here (behavioral spec, gershwin-eau-theme):
 *
 *  1. The arrow is there whatever the selected item is; an image of the
 *     item's own (a color swatch) stands before its title, not in place of
 *     the arrow.
 *  2. The arrow of a small button is hardly smaller than a regular one's.
 *  3. Fitting the button to its content leaves room for the image.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_PopUpFace -GSTheme $PWD/../Eau.theme
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <AppKit/AppKit.h>
#import "Testing.h"

static NSBitmapImageRep *pictureOf(NSView *content)
{
  NSBitmapImageRep *rep = [content bitmapImageRepForCachingDisplayInRect: [content bounds]];

  [[content window] display];
  [content cacheDisplayInRect: [content bounds] toBitmapImageRep: rep];
  return rep;
}

/* Rows of the last 20 points before the right border of control that hold a
 * dark pixel: the height of its arrow.  redRight says whether a red one is
 * among them. */
static int arrowRows(NSBitmapImageRep *rep, NSView *control, BOOL *redRight)
{
  NSRect r = [control frame];
  NSInteger high = [rep pixelsHigh];
  NSInteger x, y;
  int rows = 0;

  *redRight = NO;
  for (y = NSMinY(r) + 2; y < NSMaxY(r) - 2; y++)
    {
      BOOL dark = NO;
      for (x = NSMaxX(r) - 20; x < NSMaxX(r) - 4; x++)
        {
          NSColor *c = [[rep colorAtX: x y: high - 1 - y]
            colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
          dark = dark || ([c redComponent] < 0.45 && [c blueComponent] < 0.45);
          *redRight = *redRight || ([c redComponent] > 0.9 && [c blueComponent] < 0.2);
        }
      rows += dark;
    }
  return rows;
}

static int firstRedColumn(NSBitmapImageRep *rep, NSView *control)
{
  NSRect r = [control frame];
  NSInteger row = [rep pixelsHigh] - 1 - (NSInteger)NSMidY(r);
  NSInteger x;

  for (x = NSMinX(r); x < NSMaxX(r); x++)
    {
      NSColor *c = [[rep colorAtX: x y: row]
        colorUsingColorSpaceName: NSCalibratedRGBColorSpace];
      if ([c redComponent] > 0.9 && [c blueComponent] < 0.2)
        {
          return (int)(x - NSMinX(r));
        }
    }
  return -1;
}

static NSPopUpButton *popUp(NSView *content, CGFloat y, CGFloat height, NSImage *image)
{
  NSPopUpButton *button = [[NSPopUpButton alloc] initWithFrame: NSMakeRect(20, y, 120, height)
                                                     pullsDown: NO];

  [button addItemWithTitle: @"Red"];
  [button addItemWithTitle: @"Blue as the sky"];
  [[button itemAtIndex: 0] setImage: image];
  [button selectItemAtIndex: 1];
  [button selectItemAtIndex: 0];
  [content addSubview: button];
  return [button autorelease];
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSImage *swatch;
  NSWindow *window;
  NSView *content;
  NSPopUpButton *plain, *colored, *small;
  NSBitmapImageRep *rep;
  BOOL red;
  int rows;
  CGFloat width;

  [NSApplication sharedApplication];

  START_SET("closed face of a pop-up button")
  swatch = [[NSImage alloc] initWithSize: NSMakeSize(12, 12)];
  [swatch lockFocus];
  [[NSColor redColor] set];
  NSRectFill(NSMakeRect(0, 0, 12, 12));
  [swatch unlockFocus];
  window = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 300, 200)
                                       styleMask: NSTitledWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  content = [window contentView];
  plain = popUp(content, 150, 22, nil);
  colored = popUp(content, 100, 22, swatch);
  small = popUp(content, 50, 16, nil);
  [window orderFront: nil];
  rep = pictureOf(content);

  rows = arrowRows(rep, plain, &red);
  PASS(rows >= 8, "a button has its arrow (%d rows)", rows);
  PASS(arrowRows(rep, colored, &red) == rows, "and has it when the item brings an image");
  PASS(red == NO, "the image is not where the arrow is");
  PASS(firstRedColumn(rep, colored) >= 4 && firstRedColumn(rep, colored) < 20,
       "it stands before the title (%d)", firstRedColumn(rep, colored));
  PASS(arrowRows(rep, small, &red) * 3 >= rows * 2,
       "a small button's arrow is not much smaller (%d of %d rows)", arrowRows(rep, small, &red),
       rows);

  [plain sizeToFit];
  width = NSWidth([plain frame]);
  [colored sizeToFit];
  PASS(NSWidth([colored frame]) >= width + 12, "fitted to its content it has room for the image");
  END_SET("closed face of a pop-up button")

  [arp release];
  return 0;
}
