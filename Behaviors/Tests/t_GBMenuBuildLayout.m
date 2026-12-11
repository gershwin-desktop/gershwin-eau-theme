/*
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* t_GBMenuBuildLayout.m - an application builds its menus with their change
 * messages off, and NSMenu sends them all once they are turned back on: an
 * item added, then each change to it (target, key equivalent modifiers).
 * The menu view laid the whole menu out again for every change after an
 * added item, so building a menu cost time with the square of its items,
 * about 15 ms of every Workspace launch.  The layout now waits until the
 * menu is shown or measured.
 *
 * Runs with the plain GNUstep theme and no GSAppKitUserBundles, so only the
 * unit under test changes the menu view.  Needs DISPLAY. */

#import "Testing.h"
#import <AppKit/AppKit.h>
#import <objc/runtime.h>

static NSUInteger layouts = 0;
static void (*originalSizeToFit)(id, SEL) = NULL;

static void countingSizeToFit(id self, SEL _cmd)
{
  layouts++;
  originalSizeToFit(self, _cmd);
}

static NSMenu *builtMenu(NSUInteger count)
{
  NSMenu *menu = [[[NSMenu alloc] initWithTitle:@"File"] autorelease];
  NSUInteger i;

  [menu setMenuChangedMessagesEnabled:NO];
  for (i = 0; i < count; i++) {
    id<NSMenuItem> item =
        [menu addItemWithTitle:[NSString stringWithFormat:@"Item %lu", (unsigned long)i]
                        action:@selector(terminate:)
                 keyEquivalent:@"k"];

    [item setTarget:NSApp];
    [item setKeyEquivalentModifierMask:NSCommandKeyMask | NSShiftKeyMask];
  }
  [menu setMenuChangedMessagesEnabled:YES];
  return menu;
}

int main(void)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSUserDefaults *defs = [NSUserDefaults standardUserDefaults];
  NSMutableDictionary *args =
      [NSMutableDictionary dictionaryWithDictionary:[defs volatileDomainForName:NSArgumentDomain]];
  Method sizeToFit = class_getInstanceMethod([NSMenuView class], @selector(sizeToFit));
  NSMenu *menu;
  NSMenuView *view;
  NSRect last;

  [args setObject:@"GNUstep" forKey:@"GSTheme"];
  [args setObject:[NSArray array] forKey:@"GSAppKitUserBundles"];
  [defs removeVolatileDomainForName:NSArgumentDomain];
  [defs setVolatileDomain:args forName:NSArgumentDomain];
  [NSApplication sharedApplication];

  originalSizeToFit = (void (*)(id, SEL))method_getImplementation(sizeToFit);
  method_setImplementation(sizeToFit, (IMP)countingSizeToFit);

  menu = builtMenu(40);
  view = (NSMenuView *)[menu menuRepresentation];
  PASS(layouts <= 1, "building a menu of 40 items lays it out at most once (%lu)",
       (unsigned long)layouts);

  last = [view rectOfItemAtIndex:39];
  PASS(NSHeight(last) > 0 && NSWidth(last) > 0, "the last item has its place once it is asked for");
  PASS([view needsSizing] == NO, "and the menu is laid out then");

  [pool release];
  return 0;
}
