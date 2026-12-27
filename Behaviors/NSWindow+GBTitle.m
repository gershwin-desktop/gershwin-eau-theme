/*
 * NSWindow+GBTitle.m
 *
 * The window of a file is named after the file.  libs-gui appends the folder
 * ("Report.txt  --  ~/Documents"), which fills the title bar and the Window
 * menu with what is the same for most windows; the file itself stays known as
 * the window's represented file.
 *
 * TODO: Upstream to GNUstep - -[NSWindow setTitleWithRepresentedFilename:]
 * should set the display name of the file as the title.
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

#import "GBRuntime.h"
#import <AppKit/AppKit.h>

@interface NSWindow (GBTitle)
- (void)gb_setTitleWithRepresentedFilename:(NSString *)path;
@end

@implementation NSWindow (GBTitle)

+ (void)load
{
  GBSwizzleMethod(objc_getClass("NSWindow"), @selector(setTitleWithRepresentedFilename:),
                  @selector(gb_setTitleWithRepresentedFilename:));
}

/* Does not chain to the original, whose title would flash in the title bar
 * before this one. */
- (void)gb_setTitleWithRepresentedFilename:(NSString *)path
{
  [self setRepresentedFilename:path];
  [self setTitle:[[NSFileManager defaultManager] displayNameAtPath:path]];
}

@end
