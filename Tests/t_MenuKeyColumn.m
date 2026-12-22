/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

/* t_MenuKeyColumn.m - ObjectTesting coverage for where a menu draws its
 * key equivalents.  Menus have always shown the key left-aligned in a
 * column of its own and the modifiers right-aligned against it, so the
 * Command symbols of all items stand in one line whatever letter follows
 * them (a narrow I and a wide W alike) and the letters start in one line.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_MenuKeyColumn -GSTheme $PWD/../Eau.theme */
#import <AppKit/AppKit.h>
#import "Testing.h"

/* The left edge of the first run of dark pixels right of x, in the middle
 * band of the item at row; -1 if there is none. */
static NSInteger inkLeft(NSBitmapImageRep *rep, NSRect item, CGFloat scale, NSInteger fromX)
{
  NSInteger top = (NSInteger)(NSMinY(item) * scale) + 2;
  NSInteger bottom = (NSInteger)(NSMaxY(item) * scale) - 2;
  NSInteger x, y;
  for (x = fromX; x < [rep pixelsWide] - 4; x++)
    {
      for (y = top; y < bottom; y++)
        {
          NSColor *c = [[rep colorAtX: x y: y] colorUsingColorSpaceName: NSCalibratedWhiteColorSpace];
          if ([c whiteComponent] < 0.4)
            {
              return x;
            }
        }
    }
  return -1;
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  [NSApplication sharedApplication];

  NSMenu *menu = [[[NSMenu alloc] initWithTitle: @"Key column"] autorelease];
  NSString *keys[] = { @"i", @"w", @"o", @"m" };
  NSUInteger i;
  for (i = 0; i < 4; i++)
    {
      [menu addItemWithTitle: @"Item" action: @selector(terminate:) keyEquivalent: keys[i]];
    }
  NSMenuView *view = [[[NSMenuView alloc] initWithFrame: NSMakeRect(0, 0, 100, 100)] autorelease];
  [view setMenu: menu];
  [view sizeToFit];
  NSRect frame = [view frame];
  NSWindow *window = [[NSWindow alloc] initWithContentRect: frame
                                                  styleMask: NSBorderlessWindowMask
                                                    backing: NSBackingStoreBuffered
                                                      defer: NO];
  [[window contentView] addSubview: view];
  [window orderFrontRegardless];
  [window display];
  [view lockFocus];
  NSBitmapImageRep *rep = [[[NSBitmapImageRep alloc] initWithFocusedViewRect: [view bounds]] autorelease];
  [view unlockFocus];
  CGFloat scale = [rep pixelsWide] / NSWidth([view bounds]);

  /* The titles all say Item; past them only the key equivalents are drawn. */
  NSInteger past = (NSInteger)(NSMinX([view rectOfItemAtIndex: 0]) * scale
                               + NSWidth(frame) * scale / 2);
  NSInteger command[4];
  NSInteger letter[4];
  for (i = 0; i < 4; i++)
    {
      NSRect item = [view rectOfItemAtIndex: i];
      if (![view isFlipped])
        {
          item.origin.y = NSHeight([view bounds]) - NSMaxY(item);
        }
      command[i] = inkLeft(rep, item, scale, past);
      letter[i] = -1;
      if (command[i] >= 0)
        {
          /* The symbol is one run of ink; the letter starts after the gap. */
          NSInteger x = command[i];
          while (x < [rep pixelsWide] && inkLeft(rep, item, scale, x) == x)
            {
              x++;
            }
          letter[i] = inkLeft(rep, item, scale, x);
        }
    }

  START_SET("key equivalents in one column")
  PASS(command[0] > 0 && letter[0] > command[0], "the Command symbol and the key are drawn");
  PASS(command[0] == command[1] && command[1] == command[2] && command[2] == command[3],
       "the Command symbols line up (%ld %ld %ld %ld)",
       (long)command[0], (long)command[1], (long)command[2], (long)command[3]);
  /* Glyphs start a pixel or two apart within their own advance. */
  PASS(labs(letter[0] - letter[1]) <= 2 * scale && labs(letter[1] - letter[2]) <= 2 * scale
       && labs(letter[1] - letter[3]) <= 2 * scale,
       "the letters start in one line (%ld %ld %ld %ld)",
       (long)letter[0], (long)letter[1], (long)letter[2], (long)letter[3]);
  END_SET("key equivalents in one column")

  [arp release];
  return 0;
}
