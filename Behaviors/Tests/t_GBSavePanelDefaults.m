/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for what the open and save panels start with: the
 * save panel offers "Untitled" (with the required extension) and selects the
 * name without the extension, the save panel's button says Save and the open
 * panel's says Open and the sidebar calls the home folder's group Places.
 *
 * The panels come from the GershwinBehaviors bundle built next to this
 * directory.  Needs an X display; run from this directory with
 * -GSTheme GNUstep and no user bundles:
 *   DISPLAY=:97 ./obj/t_GBSavePanelDefaults -GSTheme GNUstep \
 *     -GSAppKitUserBundles '()' */

#import <AppKit/AppKit.h>
#import "Testing.h"
#import "../GBFileDialogDefaults.h"

@interface Probe : NSObject
{
@public
  NSSavePanel *panel;
  NSString *name;
  NSRange selection;
  BOOL okEnabled;
}
- (void) look: (NSTimer *)timer;
@end

static void wakeModalLoop(void)
{
  [NSApp postEvent: [NSEvent otherEventWithType: NSApplicationDefined
                                       location: NSZeroPoint
                                  modifierFlags: 0
                                      timestamp: 0
                                   windowNumber: 0
                                        context: nil
                                        subtype: 0
                                          data1: 0
                                          data2: 0]
           atStart: NO];
}

static NSButton *okButtonOf(NSSavePanel *panel)
{
  /* Key-value coding reads the panel's ivar; there is no accessor. */
  return [panel valueForKey: @"_okButton"];
}

@implementation Probe
- (void) look: (NSTimer *)timer
{
  id editor = [panel firstResponder];

  name = [[panel nameFieldStringValue] copy];
  selection = [editor isKindOfClass: [NSTextView class]]
    ? [editor selectedRange] : NSMakeRange(NSNotFound, 0);
  okEnabled = [okButtonOf(panel) isEnabled];
  /* Ends the modal session the way the Cancel button does. */
  [panel cancel: nil];
  wakeModalLoop();
}
@end

static void checkOffer(NSSavePanel *panel, NSString *type, NSString *wanted, NSRange sel)
{
  Probe *probe = [[Probe new] autorelease];
  NSTimer *timer = [NSTimer timerWithTimeInterval: 0.5
                                           target: probe
                                         selector: @selector(look:)
                                         userInfo: nil
                                          repeats: NO];

  probe->panel = panel;
  [panel setRequiredFileType: type];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
  [panel runModalForDirectory: NSTemporaryDirectory() file: @""];
  PASS_EQUAL(probe->name, wanted, "an unnamed save offers %s", [wanted UTF8String]);
  PASS(NSEqualRanges(probe->selection, sel),
       "%s comes up with %s selected (got %s)", [wanted UTF8String],
       [NSStringFromRange(sel) UTF8String], [NSStringFromRange(probe->selection) UTF8String]);
  PASS(probe->okEnabled, "Save can be clicked right away for %s", [wanted UTF8String]);
}

int main(int argc, char **argv)
{
  CREATE_AUTORELEASE_POOL(arp);
  NSString *path = [[[NSFileManager defaultManager] currentDirectoryPath]
    stringByAppendingPathComponent: @"../GershwinBehaviors.bundle"];
  NSBundle *bundle = [NSBundle bundleWithPath: path];

  START_SET("GBFileDialogDefaults")

  PASS_EQUAL(GBDefaultSaveName(@"", nil), @"Untitled", "no name and no type is Untitled");
  PASS_EQUAL(GBDefaultSaveName(nil, @"rtf"), @"Untitled.rtf", "the required type is appended");
  PASS_EQUAL(GBDefaultSaveName(@"Notes.txt", @"rtf"), @"Notes.txt", "a given name stays");
  PASS(NSEqualRanges(GBSaveNameSelection(@"Untitled.rtf"), NSMakeRange(0, 8)),
       "the extension is left out of the selection");
  PASS(NSEqualRanges(GBSaveNameSelection(@"Untitled"), NSMakeRange(0, 8)),
       "a name without extension is selected whole");
  PASS(NSEqualRanges(GBSaveNameSelection(@".profile"), NSMakeRange(0, 8)),
       "a name that is only an extension is selected whole");

  END_SET("GBFileDialogDefaults")

  START_SET("GBFilePanels defaults")

  [NSApplication sharedApplication];
  PASS([bundle load], "behaviors bundle loads from %s", [path UTF8String]);

  NSSavePanel *save = [NSSavePanel savePanel];
  PASS_EQUAL([okButtonOf(save) title], @"Save", "the save panel's button says Save");
  PASS_EQUAL([okButtonOf([NSOpenPanel openPanel]) title], @"Open",
             "the open panel's button says Open");

  checkOffer(save, nil, @"Untitled", NSMakeRange(0, 8));
  checkOffer(save, @"rtf", @"Untitled.rtf", NSMakeRange(0, 8));
  [save setRequiredFileType: nil];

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
