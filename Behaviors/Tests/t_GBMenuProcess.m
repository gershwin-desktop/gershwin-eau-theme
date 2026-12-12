/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* t_GBMenuProcess.m - an application must not put up its own menu bar while
 * Menu runs, even before Menu has registered its server: the client asks
 * whether a process named Menu of this user runs.  A copy of sleep named
 * Menu stands in for it.  Headless. */
#import <Foundation/Foundation.h>
#import <signal.h>
#import <sys/wait.h>
#import <unistd.h>
#import "Testing.h"
#import "GBMenuRelaunchManager.h"

static NSString *SleepPath(void)
{
  NSArray *candidates = @[ @"/bin/sleep", @"/usr/bin/sleep" ];
  for (NSString *path in candidates)
    {
      if ([[NSFileManager defaultManager] isExecutableFileAtPath: path])
        {
          return path;
        }
    }
  return nil;
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  GBMenuRelaunchManager *manager = [GBMenuRelaunchManager sharedManager];
  /* A desktop that runs the tests may have its own Menu running. */
  BOOL menuWasRunning = [manager menuProcessIsRunning];

  NSString *dir = [NSTemporaryDirectory() stringByAppendingPathComponent:
    [NSString stringWithFormat: @"t_GBMenuProcess.%d", (int)getpid()]];
  NSString *fake = [dir stringByAppendingPathComponent: @"Menu"];
  NSFileManager *fm = [NSFileManager defaultManager];
  [fm createDirectoryAtPath: dir withIntermediateDirectories: YES attributes: nil error: NULL];
  NSString *sleepPath = SleepPath();
  PASS(sleepPath != nil && [fm copyItemAtPath: sleepPath toPath: fake error: NULL],
       "a stand-in for Menu is made");

  pid_t child = fork();
  if (child == 0)
    {
      execl([fake fileSystemRepresentation], "Menu", "30", (char *)NULL);
      _exit(127);
    }
  /* Until the child has run exec it is still called t_GBMenuProcess. */
  BOOL seen = NO;
  for (int i = 0; i < 100 && !seen; i++)
    {
      usleep(20000);
      seen = [manager menuProcessIsRunning];
    }
  PASS(seen, "a running Menu is found before it answers");

  kill(child, SIGTERM);
  waitpid(child, NULL, 0);
  if (!menuWasRunning)
    {
      PASS(![manager menuProcessIsRunning], "no Menu is found once it has ended");
    }

  [fm removeItemAtPath: dir error: NULL];
  [arp release];
  return 0;
}
