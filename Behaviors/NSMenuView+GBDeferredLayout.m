/*
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* NSMenuView+GBDeferredLayout.m - a menu is laid out once while it is built.
 *
 * An application builds its menus with their change messages off; turned
 * back on, NSMenu sends all of them at once: an item added, then each change
 * to it (target, key equivalent modifiers).  The menu view marks a changed
 * item for redrawing by its rectangle, and an added item has left the menu
 * needing a new layout, so every change laid the whole menu out again: time
 * with the square of the items, at every application launch.
 *
 * While a menu view needs a new layout, no item has a rectangle yet: the
 * whole view is marked instead, and the layout is done once, when the menu
 * is shown or an item's rectangle is asked for. */

#import <AppKit/AppKit.h>
#import <AppKit/NSMenuView.h>
#import <objc/runtime.h>

static void (*originalSetNeedsDisplayForItemAtIndex)(id, SEL, NSInteger) = NULL;

static void GBSetNeedsDisplayForItemAtIndex(id self, SEL _cmd, NSInteger index)
{
  if ([(NSMenuView *)self needsSizing]) {
    [(NSMenuView *)self setNeedsDisplay:YES];
    return;
  }
  originalSetNeedsDisplayForItemAtIndex(self, _cmd, index);
}

@implementation NSMenuView (GBDeferredLayout)

+ (void)load
{
  Method method =
      class_getInstanceMethod(objc_getClass("NSMenuView"), @selector(setNeedsDisplayForItemAtIndex:));

  originalSetNeedsDisplayForItemAtIndex = (void (*)(id, SEL, NSInteger))method_setImplementation(
      method, (IMP)GBSetNeedsDisplayForItemAtIndex);
}

@end
