/* t_AlertPanelStopsModal.m - ObjectTesting coverage for how a button of the
 * Eau theme's alert panel ends the panel's modal loop.
 *
 * The rule proven here (behavioral spec, gershwin-eau-theme):
 *
 *  1. A click on a button of a modal alert ends -runModalForWindow: right
 *     after the click, even when other timers of the application are due and
 *     no further event follows the click.
 *
 * The panel used to stop its modal session from a timer.  The run loop fires
 * only one due timer per pass, so with other timers due (a busy application,
 * a loaded computer) the stop was left for the pass in which the modal loop
 * waits for its next event without a time limit.  -stopModalWithCode: from
 * there only takes effect with that next event, and when the click was the
 * last one the application got, the alert stayed on screen with its button
 * already pressed and the application hung in it.
 *
 * The click is a real mouse down and up in the event queue, as from the
 * window server.  A watchdog thread wakes the modal loop after a few seconds,
 * so a failure ends the test instead of hanging it.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_AlertPanelStopsModal -GSTheme $PWD/../Eau.theme
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */
#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import <objc/runtime.h>
#import "Testing.h"
#import "NSAlert+Eau.h"

/* Longer than a tagged small string: a file whose string literals all fit
 * into tagged pointers emits no constant string section, and the runtime's
 * section bounds then fail to link. */
static NSString * const kQuestion = @"Is the alert gone right after the click?";

/* Timers of the application that are due when the click arrives. */
static const int kDueTimers = 4;

@interface AlertDriver : NSObject
{
@public
  EauAlertPanel *panel;
  BOOL watchdogFired;
}
- (void) click;
- (void) tick: (NSTimer *)timer;
- (void) watch;
- (void) wake;
@end

static NSEvent *mouseEvent(NSEventType type, NSWindow *window, NSPoint point)
{
  return [NSEvent mouseEventWithType: type
                            location: point
                       modifierFlags: 0
                           timestamp: 0
                        windowNumber: [window windowNumber]
                             context: nil
                         eventNumber: 0
                          clickCount: 1
                            pressure: 1.0];
}

@implementation AlertDriver
/* Runs in the modal loop, once the panel is on screen. */
- (void) click
{
  NSButton *button = object_getIvar(panel,
    class_getInstanceVariable([panel class], "defButton"));
  NSRect bounds = [button bounds];
  NSPoint center = [button convertPoint: NSMakePoint(NSMidX(bounds), NSMidY(bounds))
                                 toView: nil];

  for (int i = 0; i < kDueTimers; i++)
    {
      NSTimer *timer = [[NSTimer alloc]
        initWithFireDate: [NSDate dateWithTimeIntervalSinceNow: -1.0]
                interval: 0
                  target: self
                selector: @selector(tick:)
                userInfo: nil
                 repeats: NO];
      [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
      [timer release];
    }
  [NSApp postEvent: mouseEvent(NSLeftMouseDown, panel, center) atStart: NO];
  [NSApp postEvent: mouseEvent(NSLeftMouseUp, panel, center) atStart: NO];
}

- (void) tick: (NSTimer *)timer
{
}

/* On its own thread: a perform request from another thread is what wakes a
 * run loop that waits for input. */
- (void) watch
{
  @autoreleasepool {
    [NSThread sleepForTimeInterval: 4.0];
    [self performSelectorOnMainThread: @selector(wake)
                           withObject: nil
                        waitUntilDone: NO
                                modes: [NSArray arrayWithObject:
                                         NSModalPanelRunLoopMode]];
  }
}

- (void) wake
{
  if ([NSApp modalWindow] == panel)
    {
      watchdogFired = YES;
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
}
@end

int main(void)
{
  @autoreleasepool {
    [NSApplication sharedApplication];

    NSString *themeName = [[GSTheme theme] name];
    PASS([themeName isEqualToString: @"Eau"], "Eau theme is active (%s)",
         [themeName UTF8String]);

    AlertDriver *driver = [AlertDriver new];
    driver->panel = [[NSClassFromString(@"EauAlertPanel") alloc] init];
    [driver->panel setTitleBar: @"" icon: nil title: kQuestion
                       message: @"The test clicks OK; nothing happens after it."
                           def: @"OK" alt: nil other: nil];

    [[NSRunLoop currentRunLoop] performSelector: @selector(click)
                                         target: driver
                                       argument: nil
                                          order: 0
                                          modes: [NSArray arrayWithObject:
                                                   NSModalPanelRunLoopMode]];
    [NSThread detachNewThreadSelector: @selector(watch)
                             toTarget: driver
                           withObject: nil];
    NSDate *start = [NSDate date];
    NSInteger code = [NSApp runModalForWindow: driver->panel];
    NSTimeInterval took = -[start timeIntervalSinceNow];

    PASS(code == NSAlertDefaultReturn,
         "the click answers the alert (code %ld)", (long)code);
    PASS(!driver->watchdogFired && took < 2.0,
         "the modal loop ends right after the click, without another event "
         "(took %.1f s)", took);
  }
  return 0;
}
