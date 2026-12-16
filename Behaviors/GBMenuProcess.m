/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "GBMenuProcess.h"

#import <Foundation/Foundation.h>

#import <pwd.h>
#import <stdio.h>
#import <string.h>
#import <sys/stat.h>
#import <unistd.h>

static pid_t GBFindMenuPIDInProcFS(void);
static pid_t GBFindMenuPIDWithPS(void);

@implementation GBMenuProcess

+ (BOOL)isRunning
{
  return GBFindMenuPIDInProcFS() > 0 || GBFindMenuPIDWithPS() > 0;
}

@end

static pid_t GBFindMenuPIDInProcFS(void)
{
  /* This runs while the theme activates, before the application has drained
     an autorelease pool even once, so whatever is left autoreleased here
     stays for the life of the process.  -invertedSet copies the whole
     Unicode bitmap (139 KB) per call: made once, not once per process. */
  @autoreleasepool
    {
      NSFileManager *fm = [NSFileManager defaultManager];
      NSArray *entries = [fm contentsOfDirectoryAtPath:@"/proc" error:nil];
      NSCharacterSet *nonDigits =
        [[NSCharacterSet decimalDigitCharacterSet] invertedSet];
      NSCharacterSet *trim = [NSCharacterSet whitespaceAndNewlineCharacterSet];

      for (NSString *entry in entries)
        {
          if ([entry rangeOfCharacterFromSet:nonDigits].location != NSNotFound)
            {
              continue;
            }
          NSString *commPath = [[@"/proc" stringByAppendingPathComponent:entry] stringByAppendingPathComponent:@"comm"];
          NSString *comm = [NSString stringWithContentsOfFile:commPath
                                                     encoding:NSUTF8StringEncoding
                                                        error:nil];
          if (comm == nil)
            {
              continue;
            }
          /* Only this user's Menu shows this application's menus; another
             user's (a second login on another display) does not. */
          struct stat info;
          if ([[comm stringByTrimmingCharactersInSet:trim] isEqualToString:@"Menu"]
              && stat([[@"/proc" stringByAppendingPathComponent:entry] fileSystemRepresentation], &info) == 0
              && info.st_uid == getuid())
            {
              return (pid_t)[entry intValue];
            }
        }
    }
  return (pid_t)0;
}

static pid_t GBFindMenuPIDWithPS(void)
{
  /* Systems without /proc (the BSDs): this user's processes only, for the
     same reason as in the /proc scan. */
  struct passwd *user = getpwuid(getuid());
  if (user == NULL || user->pw_name == NULL || strpbrk(user->pw_name, " '\"\\$`;|&<>") != NULL)
    {
      return (pid_t)0;
    }
  char command[512];
  snprintf(command, sizeof(command), "ps -x -U %s -o pid= -o comm=", user->pw_name);
  FILE *pipe = popen(command, "r");
  if (pipe == NULL)
    {
      return (pid_t)0;
    }

  char line[1024];
  pid_t found = (pid_t)0;
  while (fgets(line, sizeof(line), pipe) != NULL)
    {
      int pid = 0;
      char comm[512];
      comm[0] = '\0';
      if (sscanf(line, "%d %511s", &pid, comm) == 2)
        {
          if (strcmp(comm, "Menu") == 0)
            {
              found = (pid_t)pid;
              break;
            }
        }
    }
  pclose(pipe);
  return found;
}
