/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for the alert sound: every way an alert comes up
 * plays it exactly once.  It used to play twice for -[NSAlert runModal]
 * under Eau (once from NSAlert, once from the theme's panel) and not at all
 * for alerts shown as sheets.
 *
 * Each case runs under the GNUstep theme and again under the Eau theme
 * built next to this directory, so the theme's panel is covered too.  The
 * alert sound is counted by replacing -[NSApplication beep].
 *
 * Needs an X display; run from this directory with no user bundles, so
 * only the bundle built next to this directory is loaded:
 *   DISPLAY=:97 ./obj/t_GBAlertSoundOnce -GSTheme GNUstep \
 *     -GSAppKitUserBundles '()' */

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import <objc/runtime.h>
#import "Testing.h"

static NSUInteger sBeeps = 0;

static void countBeep(id self, SEL _cmd)
{
  sBeeps++;
}

static void pump(NSTimeInterval seconds)
{
  [[NSRunLoop currentRunLoop]
    runUntilDate: [NSDate dateWithTimeIntervalSinceNow: seconds]];
}

/* Ends the next modal session once it has had time to show.  Modal mode
 * also runs before a session has begun (while a panel is set up), so the
 * timer waits for the session itself; and it keeps ticking until the
 * session is gone, since the event that makes the loop look at the stop is
 * only picked up after the run loop wakes up again. */
@interface ModalEnder : NSObject
{
  BOOL stopped;
}
- (void) end: (NSTimer *)timer;
@end

@implementation ModalEnder
- (void) end: (NSTimer *)timer
{
  if ([NSApp modalWindow] != nil)
    {
      [NSApp stopModalWithCode: NSAlertFirstButtonReturn];
      stopped = YES;
      /* The modal loop looks at the stop only after an event. */
      [NSApp postEvent: [NSEvent otherEventWithType: NSApplicationDefined
                                           location: NSZeroPoint
                                      modifierFlags: 0
                                          timestamp: 0
                                       windowNumber: 0
                                            context: nil
                                            subtype: 0
                                              data1: 0
                                              data2: 0]
               atStart: NO];
    }
  else if (stopped)
    {
      [timer invalidate];
    }
}
@end

static void endModalSoon(void)
{
  ModalEnder *ender = [[ModalEnder new] autorelease];
  NSTimer *timer = [NSTimer timerWithTimeInterval: 0.2
                                           target: ender
                                         selector: @selector(end:)
                                         userInfo: nil
                                          repeats: YES];

  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
}

static NSAlert *makeAlert(void)
{
  NSAlert *alert = [[NSAlert new] autorelease];

  [alert setMessageText: @"Do you really want to quit the assistant?"];
  [alert setInformativeText: @"Your settings are not saved yet."];
  [alert addButtonWithTitle: @"Quit"];
  [alert addButtonWithTitle: @"Cancel"];
  return alert;
}

static void checkAlerts(NSString *theme, NSWindow *parent)
{
  NSAlert *alert;
  NSWindow *panel;

  [parent orderOut: nil];
  pump(0.2);

  sBeeps = 0;
  endModalSoon();
  [makeAlert() runModal];
  pump(0.2);
  PASS(sBeeps == 1, "%s: -[NSAlert runModal] plays the alert sound once (%lu)",
       [theme UTF8String], (unsigned long)sBeeps);

  sBeeps = 0;
  endModalSoon();
  NSRunAlertPanel(@"Quit the assistant?", @"Your settings are not saved yet.",
                  @"Quit", @"Cancel", nil);
  pump(0.2);
  PASS(sBeeps == 1, "%s: NSRunAlertPanel plays the alert sound once (%lu)",
       [theme UTF8String], (unsigned long)sBeeps);

  [parent orderFront: nil];
  [parent makeKeyWindow];
  pump(0.3);

  /* Becomes a sheet on the key window when the application is active,
   * else stays centered; once either way. */
  sBeeps = 0;
  endModalSoon();
  [makeAlert() runModal];
  pump(0.4);
  PASS(sBeeps == 1, "%s: -[NSAlert runModal] over a document window plays the "
       "alert sound once (%lu)", [theme UTF8String], (unsigned long)sBeeps);

  sBeeps = 0;
  alert = makeAlert();
  [alert beginSheetModalForWindow: parent completionHandler: nil];
  pump(0.4);
  panel = [alert window];
  PASS(sBeeps == 1, "%s: -[NSAlert beginSheetModalForWindow:] plays the alert "
       "sound once (%lu)", [theme UTF8String], (unsigned long)sBeeps);
  [NSApp endSheet: panel];
  [panel orderOut: nil];
  pump(0.4);
  PASS(sBeeps == 1, "%s: ending the alert sheet plays no sound (%lu)",
       [theme UTF8String], (unsigned long)sBeeps);
}

int main(int argc, char **argv)
{
  CREATE_AUTORELEASE_POOL(arp);
  NSString *cwd = [[NSFileManager defaultManager] currentDirectoryPath];
  NSString *bundlePath =
    [cwd stringByAppendingPathComponent: @"../GershwinBehaviors.bundle"];
  NSString *themePath =
    [cwd stringByAppendingPathComponent: @"../../Eau.theme"];
  NSBundle *bundle = [NSBundle bundleWithPath: bundlePath];
  GSTheme *eau;
  NSWindow *parent;

  START_SET("alert sound played once per alert")

  [NSApplication sharedApplication];
  PASS([bundle load], "behaviors bundle loads from %s", [bundlePath UTF8String]);
  (void)[[[bundle principalClass] alloc] init];
  class_replaceMethod([NSApplication class], @selector(beep), (IMP)countBeep, "v@:");

  parent = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 600, 500)
                                       styleMask: NSTitledWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];

  checkAlerts(@"GNUstep theme", parent);

  eau = [GSTheme loadThemeNamed: themePath];
  PASS(eau != nil, "Eau theme loads from %s", [themePath UTF8String]);
  [GSTheme setTheme: eau];
  PASS([[[GSTheme theme] name] isEqualToString: @"Eau"], "Eau theme is active");
  checkAlerts(@"Eau theme", parent);

  [parent release];
  END_SET("alert sound played once per alert")
  DESTROY(arp);
  return 0;
}
