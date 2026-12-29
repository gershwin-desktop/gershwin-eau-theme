/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "GBMenuProcess.h"

#import <Foundation/Foundation.h>

#import <errno.h>
#import <stdlib.h>
#import <string.h>
#import <unistd.h>

#if defined(__linux__)
#import <dirent.h>
#import <fcntl.h>
#import <stdio.h>
#import <sys/stat.h>
#elif defined(__FreeBSD__)
#import <sys/param.h>
#import <sys/sysctl.h>
#import <sys/user.h>
#elif defined(__OpenBSD__)
#import <sys/param.h>
#import <sys/sysctl.h>
#elif defined(__NetBSD__)
#import <sys/param.h>
#import <sys/sysctl.h>
/* NetBSD: the call OpenBSD has, under the names KERN_PROC2 and kinfo_proc2. */
#undef KERN_PROC
#define KERN_PROC KERN_PROC2
#define kinfo_proc kinfo_proc2
#else
#error "GBMenuProcess: no way to list this user's processes on this platform"
#endif

/* Every application asks this while it starts, and in a session without
   Menu the answer is no.  So the kernel is asked directly on each platform:
   no ps, no shell, no child process (that cost each starting application a
   fork of itself and two programs), and plain C with nothing autoreleased,
   because this runs before the application has drained a pool even once
   (an earlier version kept 139 KB per process alive that way).

   Only this user's processes count: another user's Menu (a second login on
   another display) does not show this application's menus. */
static BOOL GBUserProcessRuns(const char *name);

@implementation GBMenuProcess

+ (BOOL)isRunning
{
  return GBUserProcessRuns("Menu");
}

+ (BOOL)runsWithName:(NSString *)name
{
  return GBUserProcessRuns([name fileSystemRepresentation]);
}

@end

#if defined(__linux__)

static BOOL GBUserProcessRuns(const char *name)
{
  DIR *proc = opendir("/proc");
  if (proc == NULL)
    {
      NSLog(@"GBMenuProcess: cannot read /proc: %s", strerror(errno));
      return NO;
    }

  size_t nameLength = strlen(name);
  uid_t me = getuid();
  BOOL found = NO;
  struct dirent *entry;
  while (!found && (entry = readdir(proc)) != NULL)
    {
      if (entry->d_name[0] < '0' || entry->d_name[0] > '9')
        {
          continue;
        }
      /* A process may end at any point from here on: then it is not the
         one, which is no error. */
      char path[64];
      struct stat info;
      snprintf(path, sizeof(path), "/proc/%s", entry->d_name);
      if (stat(path, &info) != 0 || info.st_uid != me)
        {
          continue;
        }
      snprintf(path, sizeof(path), "/proc/%s/comm", entry->d_name);
      int fd = open(path, O_RDONLY | O_CLOEXEC);
      if (fd < 0)
        {
          continue;
        }
      /* The kernel's name is at most 15 bytes and ends with a newline. */
      char comm[64];
      ssize_t length = read(fd, comm, sizeof(comm));
      close(fd);
      if (length == (ssize_t)nameLength + 1 && comm[nameLength] == '\n'
          && memcmp(comm, name, nameLength) == 0)
        {
          found = YES;
        }
    }
  closedir(proc);
  return found;
}

#else /* FreeBSD, OpenBSD, NetBSD: sysctl kern.proc, this user's processes */

static BOOL GBUserProcessRuns(const char *name)
{
#if defined(__FreeBSD__)
  int mib[4] = { CTL_KERN, KERN_PROC, KERN_PROC_UID, (int)getuid() };
  const u_int mibLength = 4;
#else
  /* OpenBSD and NetBSD want the size of one entry and how many fit. */
  int mib[6] = { CTL_KERN, KERN_PROC, KERN_PROC_UID, (int)getuid(),
                 (int)sizeof(struct kinfo_proc), 0 };
  const u_int mibLength = 6;
#endif
  struct kinfo_proc *processes = NULL;
  size_t size = 0;

  /* Processes start between the call that tells the size and the call that
     fills the buffer; ENOMEM then says it was too small, so ask again. */
  for (int attempt = 0; attempt < 8; attempt++)
    {
      if (sysctl(mib, mibLength, NULL, &size, NULL, 0) != 0)
        {
          NSLog(@"GBMenuProcess: cannot size the process list: %s", strerror(errno));
          return NO;
        }
      size += size / 4 + 16 * sizeof(struct kinfo_proc);
      processes = malloc(size);
      if (processes == NULL)
        {
          NSLog(@"GBMenuProcess: out of memory for the process list");
          return NO;
        }
#if defined(__OpenBSD__) || defined(__NetBSD__)
      mib[5] = (int)(size / sizeof(struct kinfo_proc));
#endif
      if (sysctl(mib, mibLength, processes, &size, NULL, 0) == 0)
        {
          break;
        }
      int error = errno;
      free(processes);
      processes = NULL;
      if (error != ENOMEM)
        {
          NSLog(@"GBMenuProcess: cannot read the process list: %s", strerror(error));
          return NO;
        }
    }
  if (processes == NULL)
    {
      NSLog(@"GBMenuProcess: the process list kept growing");
      return NO;
    }

  BOOL found = NO;
  size_t count = size / sizeof(struct kinfo_proc);
  for (size_t i = 0; i < count && !found; i++)
    {
#if defined(__FreeBSD__)
      found = strcmp(processes[i].ki_comm, name) == 0;
#else
      found = strcmp(processes[i].p_comm, name) == 0;
#endif
    }
  free(processes);
  return found;
}

#endif
