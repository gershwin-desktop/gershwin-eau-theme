/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* t_GBMenuProcess.m - an application must not put up its own menu bar while
 * Menu runs, even before Menu has registered its server: the client asks
 * whether a process named Menu of this user runs.  A copy of sleep named
 * Menu stands in for it.
 *
 * Every application asks this while it starts, and in a session without
 * Menu the answer is no: finding that out must not start a process (it
 * used to run ps through a shell from each starting application).
 * Headless. */
#import <Foundation/Foundation.h>
#import <signal.h>
#import <sys/resource.h>
#import <sys/wait.h>
#import <unistd.h>
#import "Testing.h"
#import "GBMenuProcess.h"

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

/* What the children this process has waited for have used.  All of it is
   zero until the first child was started and reaped, and no program runs
   without a page fault. */
static long ReapedChildrenUse(void)
{
  struct rusage usage;

  getrusage(RUSAGE_CHILDREN, &usage);
  return usage.ru_maxrss + usage.ru_minflt + usage.ru_majflt + usage.ru_nvcsw + usage.ru_nivcsw
    + usage.ru_utime.tv_usec + usage.ru_stime.tv_usec;
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  /* First of all, while this process has had no child yet.  A child that
     was started and not waited for would be reaped here. */
  long childrenBefore = ReapedChildrenUse();
  BOOL absentFound = [GBMenuProcess runsWithName: @"GBNoSuchProc"];
  while (waitpid(-1, NULL, WNOHANG) > 0)
    {
    }
  PASS(!absentFound, "a name no process has is not found");
  PASS(ReapedChildrenUse() == childrenBefore,
       "looking for a process that does not run starts no process");

  /* A desktop that runs the tests may have its own Menu running. */
  BOOL menuWasRunning = [GBMenuProcess isRunning];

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
      seen = [GBMenuProcess isRunning];
    }
  PASS(seen, "a running Menu is found before it answers");

  kill(child, SIGTERM);
  waitpid(child, NULL, 0);
  if (!menuWasRunning)
    {
      PASS(![GBMenuProcess isRunning], "no Menu is found once it has ended");
    }

  [fm removeItemAtPath: dir error: NULL];
  [arp release];
  return 0;
}
