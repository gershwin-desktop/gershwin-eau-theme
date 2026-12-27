/* t_ButtonShadowScroll.m - ObjectTesting coverage for the shadow of a push
 * button in a scroll view under the Eau theme.
 *
 * The rule proven here (behavioral spec, gershwin-eau-theme): the shadow is
 * part of what scrolls.  It never shows outside the scroll view, also when the
 * button is at the very edge of what is visible, and no copy of it stays
 * behind when the button moves on.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_ButtonShadowScroll -GSTheme $PWD/../Eau.theme
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <AppKit/AppKit.h>
#import "Testing.h"

static void settle(NSWindow *window)
{
  for (int i = 0; i < 4; i++)
    {
      [[NSRunLoop currentRunLoop]
        runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.05]];
      [window displayIfNeeded];
    }
}

/* How much the darkest pixel of a part of the window differs from the
 * lightest. */
static CGFloat contrastIn(NSView *content, NSRect rect)
{
  NSBitmapImageRep *rep;
  CGFloat darkest = 1.0, lightest = 0.0;

  [content lockFocus];
  rep = [[NSBitmapImageRep alloc] initWithFocusedViewRect: rect];
  [content unlockFocus];
  for (NSInteger y = 0; y < [rep pixelsHigh]; y++)
    {
      for (NSInteger x = 0; x < [rep pixelsWide]; x++)
        {
          NSColor *color = [[rep colorAtX: x y: y]
            colorUsingColorSpaceName: NSCalibratedWhiteColorSpace];
          darkest = MIN(darkest, [color whiteComponent]);
          lightest = MAX(lightest, [color whiteComponent]);
        }
    }
  [rep release];
  return lightest - darkest;
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  NSView *content, *document;
  NSScrollView *scroll;
  NSButton *button;
  CGFloat contrast;

  [NSApplication sharedApplication];

  START_SET("shadow of a button in a scroll view")
  window = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 300, 200)
                                       styleMask: NSTitledWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  content = [window contentView];
  scroll = [[NSScrollView alloc] initWithFrame: NSMakeRect(0, 50, 300, 100)];
  [scroll setDrawsBackground: YES];
  [scroll setBackgroundColor: [NSColor colorWithCalibratedWhite: 0.9 alpha: 1.0]];
  document = [[NSView alloc] initWithFrame: NSMakeRect(0, 0, 300, 400)];
  button = [[NSButton alloc] initWithFrame: NSMakeRect(20, 200, 200, 20)];
  [button setTitle: @"Add Audio Effect"];
  [button setBezelStyle: NSRoundedBezelStyle];
  [document addSubview: button];
  [scroll setDocumentView: document];
  [content addSubview: scroll];
  [document scrollPoint: NSMakePoint(0, 200)];
  [window orderFront: nil];
  settle(window);

  contrast = contrastIn(content, NSMakeRect(30, 40, 180, 9));
  PASS(contrast < 0.01, "no shadow shows below the scroll view (%.3f)", contrast);

  [document scrollPoint: NSMakePoint(0, 160)];
  settle(window);
  contrast = contrastIn(content, NSMakeRect(30, 83, 180, 6));
  PASS(contrast > 0.02, "the shadow scrolls along with its button (%.3f)", contrast);
  contrast = contrastIn(content, NSMakeRect(30, 52, 180, 23));
  PASS(contrast < 0.01, "and leaves nothing behind (%.3f)", contrast);

  /* What lies below the button is drawn again, as when a control that was
     there goes away. */
  [[scroll contentView] setNeedsDisplayInRect: NSMakeRect(100, 190, 150, 10)];
  [[scroll contentView] displayIfNeeded];
  settle(window);
  contrast = contrastIn(content, NSMakeRect(110, 83, 90, 6));
  PASS(contrast > 0.02,
       "it stays when the view behind it is drawn again (%.3f)", contrast);

  [document scrollPoint: NSMakePoint(0, 230)];
  settle(window);
  contrast = contrastIn(content, NSMakeRect(30, 52, 180, 78));
  PASS(contrast < 0.01, "a button that is scrolled away has no shadow (%.3f)", contrast);
  END_SET("shadow of a button in a scroll view")

  [arp release];
  return 0;
}
