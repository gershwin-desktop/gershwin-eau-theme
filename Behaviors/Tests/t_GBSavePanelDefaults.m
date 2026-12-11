/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for what the open and save panels start with: the
 * save panel's button says Save and the open panel's says Open and the
 * sidebar calls the home folder's group Places.
 *
 * The panels come from the GershwinBehaviors bundle built next to this
 * directory.  Needs an X display; run from this directory with
 * -GSTheme GNUstep and no user bundles:
 *   DISPLAY=:97 ./obj/t_GBSavePanelDefaults -GSTheme GNUstep \
 *     -GSAppKitUserBundles '()' */

#import <AppKit/AppKit.h>
#import "Testing.h"

static NSButton *okButtonOf(NSSavePanel *panel)
{
  /* Key-value coding reads the panel's ivar; there is no accessor. */
  return [panel valueForKey: @"_okButton"];
}

int main(int argc, char **argv)
{
  CREATE_AUTORELEASE_POOL(arp);
  NSString *path = [[[NSFileManager defaultManager] currentDirectoryPath]
    stringByAppendingPathComponent: @"../GershwinBehaviors.bundle"];
  NSBundle *bundle = [NSBundle bundleWithPath: path];

  START_SET("GBFilePanels defaults")

  [NSApplication sharedApplication];
  PASS([bundle load], "behaviors bundle loads from %s", [path UTF8String]);

  NSSavePanel *save = [NSSavePanel savePanel];
  PASS_EQUAL([okButtonOf(save) title], @"Save", "the save panel's button says Save");
  PASS_EQUAL([okButtonOf([NSOpenPanel openPanel]) title], @"Open",
             "the open panel's button says Open");

  /* The first group of the sidebar names the home folder's group. */
  id chrome = [save valueForKey: @"_chrome"];
  NSTableView *sidebar = [chrome valueForKey: @"_sidebar"];
  NSTableColumn *col = [[sidebar tableColumns] firstObject];
  id first = [[sidebar dataSource] tableView: sidebar objectValueForTableColumn: col row: 0];
  PASS_EQUAL([first description], @"Places", "the home folder is under Places");

  END_SET("GBFilePanels defaults")

  DESTROY(arp);
  return 0;
}
