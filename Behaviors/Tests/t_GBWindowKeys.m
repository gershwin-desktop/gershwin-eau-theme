/*
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for NSWindow+GBKeys: in a dialog, Escape and
 * Command-period press Cancel and Command-D and Command-Delete press Don't
 * Save, also when the app gave those buttons no key equivalent;
 * Command-` brings the app's next window to the front and Command-Shift-`
 * the one before; closing a window with Option held closes the app's other
 * windows too.  Needs an X display; run with -GSTheme GNUstep so the Eau
 * theme bundle is not loaded on top. */

#import "../GBWindowKeys.h"
#import "Testing.h"
#import <AppKit/AppKit.h>

@interface Recorder : NSObject
@property (copy) NSString *pressed;
@end

@implementation Recorder
- (void)press:(id)sender
{
  self.pressed = [sender title];
}
@end

static NSEvent *keyEvent(NSWindow *w, unichar c, NSUInteger mods)
{
  NSString *chars = [NSString stringWithCharacters:&c length:1];

  return [NSEvent keyEventWithType:NSKeyDown
                          location:NSZeroPoint
                     modifierFlags:mods
                         timestamp:0
                      windowNumber:[w windowNumber]
                           context:nil
                        characters:chars
       charactersIgnoringModifiers:chars
                         isARepeat:NO
                           keyCode:0];
}

static NSButton *button(NSWindow *w, NSString *title, CGFloat x, Recorder *r)
{
  NSButton *b = [[[NSButton alloc] initWithFrame:NSMakeRect(x, 10, 90, 24)] autorelease];

  [b setTitle:title];
  [b setTarget:r];
  [b setAction:@selector(press:)];
  [[w contentView] addSubview:b];
  return b;
}

static NSWindow *makeWindow(Class cls, CGFloat x)
{
  NSWindow *w = [[cls alloc] initWithContentRect:NSMakeRect(x, 300, 300, 120)
                                       styleMask:NSTitledWindowMask | NSClosableWindowMask
                                         backing:NSBackingStoreBuffered
                                           defer:NO];

  [w setReleasedWhenClosed:NO];
  return w;
}

/* Lets the X server and libs-gui settle the window order. */
static void settle(void)
{
  [[NSRunLoop currentRunLoop] runUntilDate:[NSDate dateWithTimeIntervalSinceNow:0.3]];
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSUInteger cmd = NSCommandKeyMask;
  Recorder *r = [[Recorder new] autorelease];
  NSWindow *dialog;
  NSWindow *a;
  NSWindow *b;
  NSWindow *c;

  [NSApplication sharedApplication];

  START_SET("a dialog's Cancel and Don't Save answer their keys")
  dialog = makeWindow([NSPanel class], 100);
  button(dialog, @"Save", 200, r);
  button(dialog, @"Cancel", 100, r);
  button(dialog, @"Don't Save", 10, r);
  PASS([dialog performKeyEquivalent:keyEvent(dialog, 0x1b, 0)] &&
           [r.pressed isEqualToString:@"Cancel"],
       "Escape presses Cancel (%s)", [r.pressed UTF8String]);
  r.pressed = nil;
  PASS([dialog performKeyEquivalent:keyEvent(dialog, '.', cmd)] &&
           [r.pressed isEqualToString:@"Cancel"],
       "so does Command-period (%s)", [r.pressed UTF8String]);
  r.pressed = nil;
  PASS([dialog performKeyEquivalent:keyEvent(dialog, 'd', cmd)] &&
           [r.pressed isEqualToString:@"Don't Save"],
       "Command-D presses Don't Save (%s)", [r.pressed UTF8String]);
  r.pressed = nil;
  PASS([dialog performKeyEquivalent:keyEvent(dialog, NSDeleteCharacter, cmd)] &&
           [r.pressed isEqualToString:@"Don't Save"],
       "so does Command-Delete (%s)", [r.pressed UTF8String]);
  r.pressed = nil;
  PASS([dialog performKeyEquivalent:keyEvent(dialog, 'd', 0)] == NO && r.pressed == nil,
       "a plain d presses nothing");

  dialog = makeWindow([NSWindow class], 100);
  button(dialog, @"Cancel", 100, r);
  r.pressed = nil;
  PASS([dialog performKeyEquivalent:keyEvent(dialog, 0x1b, 0)] == NO && r.pressed == nil,
       "a document window's Cancel button is left to the app");
  END_SET("a dialog's Cancel and Don't Save answer their keys")

  START_SET("Command-` goes through the app's windows")
  a = makeWindow([NSWindow class], 100);
  b = makeWindow([NSWindow class], 150);
  c = makeWindow([NSWindow class], 200);
  [c orderFront:nil];
  [b orderFront:nil];
  [a makeKeyAndOrderFront:nil];
  settle();
  PASS([[NSApp orderedWindows] indexOfObject:a] == 0, "a is in front");
  PASS([a performKeyEquivalent:keyEvent(a, '`', cmd)], "Command-` is taken");
  settle();
  PASS([[NSApp orderedWindows] indexOfObject:b] == 0, "Command-` brings b to the front");
  PASS([[NSApp orderedWindows] lastObject] == a, "and sends a to the back");
  [b performKeyEquivalent:keyEvent(b, '`', cmd)];
  settle();
  PASS([[NSApp orderedWindows] indexOfObject:c] == 0, "again: c");
  [c performKeyEquivalent:keyEvent(c, '~', cmd | NSShiftKeyMask)];
  settle();
  PASS([[NSApp orderedWindows] indexOfObject:b] == 0, "Command-Shift-` goes back to b");
  END_SET("Command-` goes through the app's windows")

  START_SET("closing with Option closes every window")
  PASS(GBWindowCloseAllOthers(a, NO) == NO && [b isVisible] && [c isVisible],
       "without Option the other windows stay");
  PASS(GBWindowCloseAllOthers(a, YES) && [b isVisible] == NO && [c isVisible] == NO,
       "with Option the other windows close");
  PASS([a isVisible], "and the one being closed is left to its own close");
  END_SET("closing with Option closes every window")

  [arp release];
  return 0;
}
