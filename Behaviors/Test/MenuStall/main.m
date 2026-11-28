/* MenuStall - measures how long the main thread is held up by the global
 * menu bar client while windows become key and close
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 *
 * Every window change makes GBMenuClient talk to Menu.app.  A watcher
 * thread checks a heartbeat that a 1 ms timer on the main thread keeps
 * fresh; any gap is time the main thread could not answer the user.  The
 * scripted run opens windows, makes each key in turn and closes them,
 * prints "MENUSTALL ..." lines and exits with 0 when no window change held
 * the main thread longer than -maxStallMs (default 20).
 *
 *   MenuStall.app/MenuStall -GSAppKitUserBundles '("<path>/GershwinBehaviors.bundle")'
 *
 * run-sigstop-proof.sh runs it against a running and a stopped Menu.app.
 */

#import <AppKit/AppKit.h>
#include <stdatomic.h>
#include <signal.h>
#include <time.h>

static _Atomic double gHeartbeat = 0.0;
static _Atomic double gMaxGap = 0.0;
static _Atomic BOOL gWatching = NO;

static double Now(void)
{
  struct timespec ts;
  clock_gettime(CLOCK_MONOTONIC, &ts);
  return ts.tv_sec + ts.tv_nsec / 1e9;
}

@interface StallProbe : NSObject
{
  NSMutableArray *windows;
  NSInteger windowCount;
  NSInteger rounds;
  double maxStallMs;
  double worstKey;
  double worstClose;
  double worstCloseCall;
}
@end

@implementation StallProbe

- (void) beat: (NSTimer *)t
{
  (void)t;
  gHeartbeat = Now();
}

- (void) watch
{
  @autoreleasepool
    {
      while (YES)
        {
          usleep(500);
          if (gWatching)
            {
              double gap = Now() - gHeartbeat;
              if (gap > gMaxGap)
                {
                  gMaxGap = gap;
                }
            }
        }
    }
}

/* Validated items are what Menu.app gets to see; a few disabled ones make
 * the state pushes carry something. */
- (BOOL) validateMenuItem: (NSMenuItem *)item
{
  return ([item tag] % 3) != 0;
}

- (void) noop: (id)sender
{
  (void)sender;
}

/* A menu about the size of a large application's, so serializing and
 * sending it costs what it costs there. */
- (NSMenu *) makeMainMenu
{
  NSMenu *main = [[NSMenu alloc] initWithTitle: @"MenuStall"];
  NSInteger tag = 0;
  for (NSInteger m = 0; m < 10; m++)
    {
      NSString *title = [NSString stringWithFormat: @"Menu%ld", (long)m];
      NSMenu *sub = [[NSMenu alloc] initWithTitle: title];
      for (NSInteger i = 0; i < 30; i++)
        {
          NSString *it = [NSString stringWithFormat: @"Item %ld.%ld", (long)m, (long)i];
          NSString *key = (i < 9) ? [NSString stringWithFormat: @"%ld", (long)i + 1] : @"";
          NSMenuItem *item = (NSMenuItem *)[sub addItemWithTitle: it
                                            action: @selector(noop:)
                                     keyEquivalent: (m == 0) ? key : @""];
          [item setTarget: self];
          [item setTag: tag++];
        }
      NSMenuItem *top = (NSMenuItem *)[main addItemWithTitle: title action: NULL keyEquivalent: @""];
      [main setSubmenu: sub forItem: top];
    }
  return main;
}

/* Runs the default mode for a while so delayed performs (the client's
 * coalesced pushes) happen inside the measured span. */
- (void) spin: (double)seconds
{
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow: seconds];
  while ([until timeIntervalSinceNow] > 0)
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode beforeDate: until];
    }
}

- (double) settleAndTakeGap
{
  [self spin: 0.3];
  double gap = gMaxGap * 1000.0;
  gMaxGap = 0.0;
  return gap;
}

- (void) run
{
  NSUserDefaults *defs = [NSUserDefaults standardUserDefaults];
  windowCount = [defs integerForKey: @"windows"] > 0 ? [defs integerForKey: @"windows"] : 6;
  rounds = [defs integerForKey: @"rounds"] > 0 ? [defs integerForKey: @"rounds"] : 2;
  maxStallMs = [defs doubleForKey: @"maxStallMs"] > 0 ? [defs doubleForKey: @"maxStallMs"] : 20.0;

  windows = [NSMutableArray array];
  for (NSInteger i = 0; i < windowCount; i++)
    {
      NSWindow *w = [[NSWindow alloc]
        initWithContentRect: NSMakeRect(40 + 30 * i, 40 + 30 * i, 300, 200)
                  styleMask: NSTitledWindowMask | NSClosableWindowMask
                    backing: NSBackingStoreBuffered
                      defer: NO];
      [w setReleasedWhenClosed: NO];
      [w setTitle: [NSString stringWithFormat: @"Window %ld", (long)i]];
      [w orderFront: nil];
      [windows addObject: w];
    }
  /* Connecting, the first full push and drawing are start-up costs. */
  [self spin: 2.0];

  /* -stopPid stops Menu.app once this app is connected to it: the case of
   * a Menu.app that hangs while the applications keep working. */
  pid_t stopPid = (pid_t)[defs integerForKey: @"stopPid"];
  if (stopPid > 0)
    {
      kill(stopPid, SIGSTOP);
      printf("MENUSTALL stopped pid %d\n", (int)stopPid);
    }
  gHeartbeat = Now();
  gMaxGap = 0.0;
  gWatching = YES;

  for (NSInteger r = 0; r < rounds; r++)
    {
      for (NSWindow *w in windows)
        {
          [w makeKeyAndOrderFront: nil];
          double gap = [self settleAndTakeGap];
          worstKey = MAX(worstKey, gap);
          printf("MENUSTALL key round=%ld window=%s maxgap=%.1fms\n",
                 (long)r, [[w title] UTF8String], gap);
        }
    }

  for (NSWindow *w in windows)
    {
      [w makeKeyAndOrderFront: nil];
      [self settleAndTakeGap];
      double t0 = Now();
      [w close];
      double call = (Now() - t0) * 1000.0;
      double gap = [self settleAndTakeGap];
      worstClose = MAX(worstClose, gap);
      worstCloseCall = MAX(worstCloseCall, call);
      printf("MENUSTALL close window=%s call=%.1fms maxgap=%.1fms\n",
             [[w title] UTF8String], call, gap);
    }
  gWatching = NO;
  if (stopPid > 0)
    {
      kill(stopPid, SIGCONT);
    }

  BOOL ok = (worstKey < maxStallMs && worstClose < maxStallMs && worstCloseCall < maxStallMs);
  printf("MENUSTALL %s worst key=%.1fms close=%.1fms closecall=%.1fms limit=%.0fms\n",
         ok ? "PASS" : "FAIL", worstKey, worstClose, worstCloseCall, maxStallMs);
  fflush(stdout);
  /* -holdSeconds keeps the app up for looking at it from outside (the menu
   * bar, Menu.app's pull of the menu states). */
  NSInteger hold = [defs integerForKey: @"holdSeconds"];
  if (hold > 0)
    {
      NSWindow *w = [windows objectAtIndex: 0];
      [w makeKeyAndOrderFront: nil];
      [self spin: (double)hold];
    }
  /* Skip the termination path: it talks to Menu.app as well. */
  _exit(ok ? 0 : 1);
}

/* GershwinBehaviors quits an app whose last window closed by default. */
- (BOOL) applicationShouldTerminateAfterLastWindowClosed: (NSApplication *)app
{
  (void)app;
  return NO;
}

- (void) applicationDidFinishLaunching: (NSNotification *)n
{
  (void)n;
  NSTimer *t = [NSTimer timerWithTimeInterval: 0.001
                                       target: self
                                     selector: @selector(beat:)
                                     userInfo: nil
                                      repeats: YES];
  [[NSRunLoop currentRunLoop] addTimer: t forMode: NSDefaultRunLoopMode];
  [[NSRunLoop currentRunLoop] addTimer: t forMode: NSModalPanelRunLoopMode];
  [[NSRunLoop currentRunLoop] addTimer: t forMode: NSEventTrackingRunLoopMode];
  [NSThread detachNewThreadSelector: @selector(watch) toTarget: self withObject: nil];
  [self performSelector: @selector(run) withObject: nil afterDelay: 0.0];
}

@end

int main(int argc, const char **argv)
{
  setvbuf(stdout, NULL, _IOLBF, 0);
  @autoreleasepool
    {
      [NSApplication sharedApplication];
      StallProbe *probe = [StallProbe new];
      [NSApp setDelegate: (id)probe];
      [NSApp setMainMenu: [probe makeMainMenu]];
      [NSApp run];
    }
  return 0;
}
