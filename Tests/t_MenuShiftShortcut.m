/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

/* t_MenuShiftShortcut.m - ObjectTesting coverage for how a menu shows a
 * shortcut with Shift.  An application asks for Shift by giving its item
 * an uppercase letter ("O" is Shift-Command-O, as libs-gui matches it), so
 * the menu has to show the Shift symbol for it; otherwise Open... (Command-O)
 * and Add Audiobook... (Shift-Command-O) look alike.  A lowercase letter
 * shows no Shift, and Shift asked for in the mask is shown once.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_MenuShiftShortcut -GSTheme $PWD/../Eau.theme */
#import <AppKit/AppKit.h>
#import "Testing.h"

@interface NSMenuItemCell (EauTheme)
- (NSString *) EAUconvertKeyEquivalentToMacStyle: (NSString *)keyEquivalent
                                   withModifiers: (NSUInteger)modifierMask;
@end

static NSString *shown(NSString *key, NSUInteger mask)
{
  NSMenuItemCell *cell = [[[NSMenuItemCell alloc] initTextCell: @"Add Audiobook..."] autorelease];
  return [cell EAUconvertKeyEquivalentToMacStyle: key withModifiers: mask];
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  [NSApplication sharedApplication];
  NSString *shift = [NSString stringWithFormat: @"%C", (unichar)0x21E7];
  NSString *command = [NSString stringWithFormat: @"%C", (unichar)0x2318];
  /* Built here: a comma inside a PASS argument would split it */
  NSString *shiftO = [NSString stringWithFormat: @"%@%@O", command, shift];
  NSString *shiftZ = [NSString stringWithFormat: @"%@%@Z", command, shift];
  NSString *upperZ = shown(@"Z", NSCommandKeyMask | NSShiftKeyMask);

  START_SET("shortcuts with Shift in the menu")
  PASS([NSMenuItemCell instancesRespondToSelector:
         @selector(EAUconvertKeyEquivalentToMacStyle:withModifiers:)],
       "the theme under test is loaded");
  PASS([shown(@"o", NSCommandKeyMask) isEqual: [command stringByAppendingString: @"O"]],
       "a lowercase letter shows no Shift (%s)", [shown(@"o", NSCommandKeyMask) UTF8String]);
  PASS([shown(@"O", NSCommandKeyMask) isEqual: shiftO],
       "an uppercase letter shows Shift (%s)", [shown(@"O", NSCommandKeyMask) UTF8String]);
  PASS([upperZ isEqual: shiftZ], "Shift in the mask too is shown once (%s)", [upperZ UTF8String]);
  PASS([shown(@"]", NSCommandKeyMask) isEqual: [command stringByAppendingString: @"]"]],
       "a sign without case shows no Shift");
  END_SET("shortcuts with Shift in the menu")

  [arp release];
  return 0;
}
