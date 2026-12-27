/*
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for NSWindow+GBTitle: the window of a file is named
 * after the file alone, and still knows the file.  Needs an X display.  Run
 * with -GSTheme GNUstep so the Eau theme bundle is not loaded on top. */

#import "Testing.h"
#import <AppKit/AppKit.h>

int main(void)
{
  @autoreleasepool {
    NSWindow *window;

    [NSApplication sharedApplication];

    START_SET("title of the window of a file")
    window = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 300, 200)
                                         styleMask:NSTitledWindowMask
                                           backing:NSBackingStoreBuffered
                                             defer:NO];
    [window setTitleWithRepresentedFilename:@"/tmp/Some Folder/Report.txt"];
    PASS_EQUAL([window title], @"Report.txt", "the title is the file's name");
    PASS_EQUAL([window representedFilename], @"/tmp/Some Folder/Report.txt",
               "the window knows its file");
    END_SET("title of the window of a file")
  }
  return 0;
}
