/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for GBFilePanels: the open and save panels have a
 * close button, and closing them from the title bar or the window manager
 * (both arrive as -performClose:) ends the modal session or the sheet with
 * Cancel, like the Cancel button.
 *
 * The panels come from the GershwinBehaviors bundle built next to this
 * directory, loaded before the first panel is made.  Needs an X display;
 * run from this directory with -GSTheme GNUstep and no user bundles, so
 * nothing loads an installed copy of the bundle on top:
 *   DISPLAY=:97 ./obj/t_GBFilePanelClose -GSTheme GNUstep \
 *     -GSAppKitUserBundles '()' */

#import <AppKit/AppKit.h>
#import "Testing.h"

/* Fires -performClose: on the panel once its modal session runs, as the
 * window manager's close does. */
@interface Closer : NSObject
{
@public
  NSWindow *panel;
  BOOL wasVisible;
}
- (void) close: (NSTimer *)timer;
- (void) giveUp: (NSTimer *)timer;
@end

/* A modal loop only looks at its stop flag after an event; from a timer
 * there is none, so one is posted. */
static void wakeModalLoop(void)
{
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

@implementation Closer
- (void) close: (NSTimer *)timer
{
  wasVisible = [panel isVisible];
  [panel performClose: nil];
  wakeModalLoop();
}

/* A close that does nothing would leave the test in the panel's modal loop
 * for good; end it with a code that is neither OK nor Cancel instead. */
- (void) giveUp: (NSTimer *)timer
{
  if ([panel isVisible])
    {
      [NSApp stopModalWithCode: NSModalResponseAbort];
      wakeModalLoop();
    }
}
@end

static void closeSoon(Closer *closer, NSWindow *panel)
{
  NSTimer *timer;

  closer->panel = panel;
  closer->wasVisible = NO;
  timer = [NSTimer timerWithTimeInterval: 0.2
                                  target: closer
                                selector: @selector(close:)
                                userInfo: nil
                                 repeats: NO];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSDefaultRunLoopMode];
  timer = [NSTimer timerWithTimeInterval: 2.0
                                  target: closer
                                selector: @selector(giveUp:)
                                userInfo: nil
                                 repeats: NO];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
}

static void checkModalClose(NSSavePanel *panel, NSString *name)
{
  Closer *closer = [[Closer new] autorelease];
  NSInteger result;

  PASS(([panel styleMask] & NSClosableWindowMask) != 0,
       "%s panel has a close button", [name UTF8String]);
  closeSoon(closer, panel);
  result = [panel runModal];
  PASS(closer->wasVisible, "%s panel was up when it was closed", [name UTF8String]);
  PASS(result == NSFileHandlingPanelCancelButton,
       "closing the modal %s panel returns Cancel (got %ld)", [name UTF8String], (long)result);
  PASS(![panel isVisible], "closed %s panel is gone", [name UTF8String]);
}

static void checkSheetClose(NSSavePanel *panel, NSWindow *parent, NSString *name)
{
  Closer *closer = [[Closer new] autorelease];
  __block NSInteger result = -1;
  NSDate *limit = [NSDate dateWithTimeIntervalSinceNow: 5.0];

  closeSoon(closer, panel);
  [panel beginSheetModalForWindow: parent
                completionHandler: ^(NSInteger r) { result = r; }];
  while (result == -1 && [limit timeIntervalSinceNow] > 0)
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
                               beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.05]];
    }
  PASS(closer->wasVisible, "%s sheet was up when it was closed", [name UTF8String]);
  PASS(result == NSFileHandlingPanelCancelButton,
       "closing the %s sheet ends it with Cancel (got %ld)", [name UTF8String], (long)result);
  PASS(![panel isVisible], "closed %s sheet is gone", [name UTF8String]);
}

int main(int argc, char **argv)
{
  CREATE_AUTORELEASE_POOL(arp);
  NSString *path = [[[NSFileManager defaultManager] currentDirectoryPath]
    stringByAppendingPathComponent: @"../GershwinBehaviors.bundle"];
  NSBundle *bundle = [NSBundle bundleWithPath: path];
  NSWindow *parent;

  START_SET("GBFilePanels close")

  [NSApplication sharedApplication];
  PASS([bundle load], "behaviors bundle loads from %s", [path UTF8String]);
  PASS([[NSOpenPanel openPanel] isKindOfClass: NSClassFromString(@"GBOpenPanel")],
       "open panel is the redesigned one");
  PASS([[NSSavePanel savePanel] isKindOfClass: NSClassFromString(@"GBSavePanel")],
       "save panel is the redesigned one");

  checkModalClose([NSOpenPanel openPanel], @"open");
  checkModalClose([NSSavePanel savePanel], @"save");

  parent = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 600, 500)
                                       styleMask: NSTitledWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  [parent orderFront: nil];
  checkSheetClose([NSOpenPanel openPanel], parent, @"open");
  checkSheetClose([NSSavePanel savePanel], parent, @"save");
  [parent close];

  END_SET("GBFilePanels close")

  DESTROY(arp);
  return 0;
}
