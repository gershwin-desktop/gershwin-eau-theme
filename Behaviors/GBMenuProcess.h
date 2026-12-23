/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import <Foundation/Foundation.h>

@interface GBMenuProcess : NSObject

/* Whether a process named Menu of this user runs, answering or not: the
   menu bar is Menu's from the moment it starts, before its server is
   registered, so no application may put up its own bar meanwhile. */
+ (BOOL)isRunning;

/* The same question for any name, so a test can ask for one nobody has.
   The kernel keeps only the first 15 bytes of a name (Linux); a longer one
   is never found. */
+ (BOOL)runsWithName:(NSString *)name;

@end
