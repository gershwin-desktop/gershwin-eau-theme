/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for an app that started before Menu.app answered:
 * it shows its own menu bar, and once Menu.app shows the menus instead that
 * bar must go and stay gone when the app becomes active again (NSMenu
 * -display).  Needs an X display; run with -GSTheme GNUstep so the Eau theme
 * bundle is not loaded on top. */

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import "Testing.h"
#import "GBMenuClient.h"

/* Stands in for GSTheme+GBMenu: whether Menu.app has taken the main menu. */
static BOOL gMenuServerShowsMenus = NO;

@interface GSTheme (InAppBarTest)
@end

@implementation GSTheme (InAppBarTest)
- (NSRect) modifyRect: (NSRect)rect forMenu: (NSMenu *)menu isHorizontal: (BOOL)horizontal
{
  if (gMenuServerShowsMenus && [NSApp mainMenu] == menu)
    {
      return NSZeroRect;
    }
  return rect;
}
@end

int main(void)
{
  @autoreleasepool
    {
      [[NSUserDefaults standardUserDefaults] setObject: @"NSMacintoshInterfaceStyle"
                                                forKey: @"NSMenuInterfaceStyle"];
      [NSApplication sharedApplication];

      NSMenu *mainMenu = [[NSMenu alloc] initWithTitle: @"Test"];
      NSMenuItem *file = (NSMenuItem *)[mainMenu addItemWithTitle: @"File" action: NULL keyEquivalent: @""];
      [mainMenu setSubmenu: [[NSMenu alloc] initWithTitle: @"File"] forItem: file];
      [NSApp setMainMenu: mainMenu];
      [mainMenu display];

      NSWindow *bar = [mainMenu window];
      PASS([bar isVisible] && NSWidth([bar frame]) > 0,
           "before Menu.app answers the app shows its own bar");

      gMenuServerShowsMenus = YES;
      GBTakeDownInAppMenuBar(mainMenu);
      PASS(![bar isVisible], "the bar goes once Menu.app shows the menus");

      /* What NSApplication does each time the app becomes active.  An X
         window is at least one pixel, which is what an app that found
         Menu.app at its start has as well. */
      [mainMenu display];
      PASS(NSWidth([bar frame]) <= 1 && NSHeight([bar frame]) <= 1,
           "the bar stays off the screen when the app becomes active again");

      GBTakeDownInAppMenuBar(nil);
      PASS(YES, "an app without a main menu is left alone");
    }
  return 0;
}
