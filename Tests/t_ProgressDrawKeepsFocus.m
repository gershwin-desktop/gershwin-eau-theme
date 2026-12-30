/* t_ProgressDrawKeepsFocus.m - ObjectTesting coverage for what drawing a
 * progress bar may do besides drawing, under the Eau theme.
 *
 * The rules proven here (behavioral spec, gershwin-eau-theme):
 *
 *  1. Drawing a progress bar does not wait for the Dock.  A wait for an
 *     answer over Distributed Objects runs the run loop, and the run loop
 *     serves whatever else is due: a file operation that ends then takes
 *     its bar out of the window while the bar is being drawn, and the
 *     drawing that holds the focus ends in an exception that leaves the
 *     application unable to draw.
 *  2. The Dock is still told about the bar, from the run loop.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_ProgressDrawKeepsFocus -GSTheme $PWD/../Eau.theme
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <AppKit/AppKit.h>
#import "Testing.h"

/* The Dock's side of the progress service, vended by the test itself. */
@interface DockStub : NSObject
{
@public
  NSUInteger values;
}
- (oneway void) setProgressValue: (double)value;
- (oneway void) setProgressVisible: (BOOL)visible;
@end

@implementation DockStub
- (oneway void) setProgressValue: (double)value
{
  values++;
}
- (oneway void) setProgressVisible: (BOOL)visible
{
}
@end

/* Stands for the work the run loop has waiting: a timer in the mode a wait
 * for an answer runs. */
@interface PendingWork : NSObject
{
@public
  NSUInteger runs;
}
- (void) run: (NSTimer *)timer;
@end

@implementation PendingWork
- (void) run: (NSTimer *)timer
{
  runs++;
}
@end

/* Longer than a tagged small string: a file whose string literals all fit
 * into tagged pointers emits no constant string section, and the runtime's
 * section bounds then fail to link. */
static NSString * const kWindowTitle = @"A progress bar that is being drawn";

static void runLoopFor(NSTimeInterval seconds)
{
  NSDate *end = [NSDate dateWithTimeIntervalSinceNow: seconds];

  while ([end timeIntervalSinceNow] > 0)
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode beforeDate: end];
    }
}

int main(void)
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSWindow *window;
  NSProgressIndicator *bar;
  NSConnection *dock;
  DockStub *stub = [DockStub new];
  PendingWork *work = [PendingWork new];
  NSTimer *timer;
  BOOL raised = NO;

  [NSApplication sharedApplication];

  START_SET("drawing a progress bar")
  dock = [[NSConnection alloc] init];
  [dock setRootObject: stub];
  if ([dock registerName: @"DockIcon"] == NO)
    {
      SKIP("the name of the Dock's progress service is taken")
    }

  window = [[NSWindow alloc]
    initWithContentRect: NSMakeRect(100, 100, 240, 60)
              styleMask: NSTitledWindowMask
                backing: NSBackingStoreBuffered
                  defer: NO];
  [window setTitle: kWindowTitle];
  bar = [[NSProgressIndicator alloc] initWithFrame: NSMakeRect(20, 20, 200, 20)];
  [bar setStyle: NSProgressIndicatorBarStyle];
  [bar setIndeterminate: NO];
  [bar setMaxValue: 10.0];
  [bar setDoubleValue: 4.0];
  [[window contentView] addSubview: bar];
  [window orderFront: nil];

  timer = [NSTimer timerWithTimeInterval: 0.0
                                  target: work
                                selector: @selector(run:)
                                userInfo: nil
                                 repeats: YES];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSConnectionReplyMode];

  NS_DURING
    [window display];
  NS_HANDLER
    raised = YES;
  NS_ENDHANDLER
  PASS(raised == NO, "the bar is drawn")
  PASS(work->runs == 0,
       "drawing the bar ran nothing else that was waiting (%lu runs)",
       (unsigned long)work->runs)
  [timer invalidate];

  /* The bar redraws as it animates; the Dock hears of it from there. */
  runLoopFor(0.5);
  [bar setDoubleValue: 6.0];
  [window display];
  runLoopFor(0.5);
  PASS(stub->values > 0, "the Dock is told the value of the bar (%lu times)",
       (unsigned long)stub->values)
  END_SET("drawing a progress bar")

  [pool release];
  return 0;
}
