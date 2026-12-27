/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for the link to Menu.app: the application hears that
 * the server answered also while a modal panel is open.  An application that
 * starts with a question (whether to recover what a crash left) runs it before
 * its run loop ever ran in the default mode, and Menu.app would show no menus
 * for it until the question is answered.  The server is a stand-in with a name
 * of its own; a Menu.app that runs is left alone.  Needs an X display. */

#import <AppKit/AppKit.h>
#import "Testing.h"
#import "GBMenuServerLink.h"

/* Menu.app's part, in a process of its own: this tool started again with the
 * name to serve.  Ends with the test, or after a while on its own. */
static int serve(NSString *name)
{
  NSConnection *connection = [NSConnection new];

  [connection setRootObject: [NSObject new]];
  if (![connection registerName: name])
    {
      return 1;
    }
  [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 20.0]];
  return 0;
}

@interface SLDelegate : NSObject <GBMenuServerLinkDelegate>
{
@public
  int connects;
  BOOL onMainThread;
}
@end

@implementation SLDelegate
- (void) menuServerLinkDidConnect: (GBMenuServerLink *)link
{
  connects++;
  onMainThread = [NSThread isMainThread];
}
@end

int main(void)
{
  @autoreleasepool
    {
      NSString *name = [NSString stringWithFormat: @"GBMenuServerLinkTest.%d",
                                 [[NSProcessInfo processInfo] processIdentifier]];
      SLDelegate *delegate = [SLDelegate new];
      NSArray *arguments = [[NSProcessInfo processInfo] arguments];

      if ([arguments count] == 3 && [[arguments objectAtIndex: 1] isEqual: @"--serve"])
        {
          return serve([arguments objectAtIndex: 2]);
        }
      [NSApplication sharedApplication];
      NSTask *server = [NSTask launchedTaskWithLaunchPath: [[NSBundle mainBundle] executablePath]
                                                arguments: @[@"--serve", name]];
      [[GBMenuServerLink alloc] initWithServerName: name clientName: @"test" delegate: delegate];

      /* The link looks again by itself when the first look was too early. */
      NSDate *end = [NSDate dateWithTimeIntervalSinceNow: 5.0];
      while (delegate->connects == 0 && [end timeIntervalSinceNow] > 0)
        {
          [[NSRunLoop currentRunLoop]
               runMode: NSModalPanelRunLoopMode
            beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.1]];
        }
      PASS(delegate->connects == 1 && delegate->onMainThread,
           "the application hears of the connection while a modal panel is open");
      [[NSRunLoop currentRunLoop]
        runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 0.2]];
      PASS(delegate->connects == 1, "and hears of it once");
      [server terminate];
    }
  return 0;
}
