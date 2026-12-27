/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for what the open and save panels start with: the
 * save panel offers "Untitled" (with the required extension) and selects the
 * name without the extension, the save panel's button says Save and the open
 * panel's says Open, the list's Kind column keeps its width after the panel
 * went compact and back and the sidebar calls the home folder's group
 * Places.  A panel shown with a block starts in its folder like one run in
 * a modal loop, and -setPrompt: names its button.
 *
 * The panels come from the GershwinBehaviors bundle built next to this
 * directory.  Needs an X display; run from this directory with
 * -GSTheme GNUstep and no user bundles:
 *   DISPLAY=:97 ./obj/t_GBSavePanelDefaults -GSTheme GNUstep \
 *     -GSAppKitUserBundles '()' */

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import <objc/message.h>
#import "Testing.h"
#import "../GBFileDialogDefaults.h"

/* The panel slides between compact and expanded for as long as the theme's
 * sheets take; the GNUstep theme has no such time and would skip the slide. */
@interface GSTheme (SlideTime)
- (NSTimeInterval) sheetAnimationDurationForWindow: (NSWindow *)sheet;
@end

@implementation GSTheme (SlideTime)
- (NSTimeInterval) sheetAnimationDurationForWindow: (NSWindow *)sheet
{
  return 0.1;
}
@end

static void slide(id chrome, BOOL expanded)
{
  NSDate *limit = [NSDate dateWithTimeIntervalSinceNow: 0.5];

  ((void (*)(id, SEL, BOOL))objc_msgSend)(chrome, @selector(animateToExpanded:), expanded);
  while ([limit timeIntervalSinceNow] > 0)
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
                               beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]];
    }
}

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

static NSTableView *listOf(NSView *view)
{
  NSView *sub;
  NSEnumerator *e;

  if ([view isKindOfClass: [NSTableView class]]
      && [(NSTableView *)view tableColumnWithIdentifier: @"kind"] != nil)
    {
      return (NSTableView *)view;
    }
  e = [[view subviews] objectEnumerator];
  while ((sub = [e nextObject]) != nil)
    {
      NSTableView *t = listOf(sub);
      if (t != nil)
        {
          return t;
        }
    }
  return nil;
}

static NSString *folderShownBy(NSSavePanel *panel, NSString *popUp)
{
  id chrome = [panel valueForKey: @"_chrome"];

  return [[[chrome valueForKey: popUp] selectedItem] representedObject];
}

static void checkPrompt(NSSavePanel *panel, NSString *title)
{
  NSButton *ok = okButtonOf(panel);
  CGFloat right = NSMaxX([ok frame]);
  NSString *label = [panel nameFieldLabel];

  [panel setPrompt: @"Archive"];
  PASS_EQUAL([ok title], @"Archive", "-setPrompt: names the button");
  PASS_EQUAL([panel prompt], @"Archive", "and -prompt answers it");
  PASS_EQUAL([panel nameFieldLabel], label, "the label of the name field stays");
  [panel setPrompt: @"Restore Everything from This Archive"];
  PASS(NSWidth([ok frame]) >= [[ok cell] cellSize].width && NSMaxX([ok frame]) == right,
       "the button is as wide as a long prompt needs, to the left");
  [panel setPrompt: nil];
  PASS_EQUAL([ok title], title, "without a prompt the button says %s", [title UTF8String]);
  PASS(NSWidth([ok frame]) == 100 && NSMaxX([ok frame]) == right, "and has its usual width");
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
  PASS(GBNameColumnWidth(600, 300, 40) == 300, "Name takes what the others leave");
  PASS(GBNameColumnWidth(200, 300, 40) == 40, "Name keeps its minimum");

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

  checkPrompt(save, @"Save");
  checkPrompt([NSOpenPanel openPanel], @"Open");

  /* The panels are shared; a folder set for the next run is the one a panel
   * shown with a block starts in, and the name set for it stays. */
  NSString *folder = [NSHomeDirectory() stringByStandardizingPath];
  [save setDirectory: NSTemporaryDirectory()];
  [save setDirectoryURL: [NSURL fileURLWithPath: folder]];
  [save setNameFieldStringValue: @"Film.zip"];
  [save beginWithCompletionHandler: NULL];
  PASS_EQUAL(folderShownBy(save, @"_compactWhere"), folder,
             "a save panel shown with a block names its folder");
  PASS_EQUAL([save nameFieldStringValue], @"Film.zip", "and offers the name set for it");
  PASS([okButtonOf(save) isEnabled], "which can be saved right away");
  [save orderOut: nil];

  /* A new panel nobody gave a folder starts in the default one. */
  save = [[[[save class] alloc] init] autorelease];
  [save beginWithCompletionHandler: NULL];
  PASS([folderShownBy(save, @"_compactWhere") length] > 0,
       "a panel without a folder shows the default one");
  [save orderOut: nil];
  save = [NSSavePanel savePanel];

  /* Compact and back with the slide the disclosure button starts, with the
   * list shown. */
  id chrome = [save valueForKey: @"_chrome"];
  NSTableView *list = listOf([save contentView]);
  PASS(chrome != nil && list != nil, "the save panel has its chrome and list");
  /* The list view, not the column browser, as the user left it. */
  NSSegmentedControl *mode = [chrome valueForKey: @"_viewMode"];
  [mode setSelectedSegment: 0];
  [chrome performSelector: @selector(viewModeClicked:) withObject: mode];
  [save orderFront: nil];
  ((void (*)(id, SEL, BOOL))objc_msgSend)(chrome, @selector(setExpanded:), YES);
  slide(chrome, NO);
  slide(chrome, YES);
  CGFloat visible = NSWidth([[[list enclosingScrollView] contentView] bounds]);
  CGFloat total = 0;
  NSTableColumn *c;
  NSEnumerator *e = [[list tableColumns] objectEnumerator];
  while ((c = [e nextObject]) != nil)
    {
      total += [c width];
    }
  PASS([[list tableColumnWithIdentifier: @"kind"] width] >= 100,
       "Kind keeps room for its text (%g)", [[list tableColumnWithIdentifier: @"kind"] width]);
  PASS(total <= visible + 0.5, "the columns fit the list (%g of %g)", total, visible);

  /* The first group of the sidebar names the home folder's group. */
  NSTableView *sidebar = [chrome valueForKey: @"_sidebar"];
  NSTableColumn *col = [[sidebar tableColumns] firstObject];
  id first = [[sidebar dataSource] tableView: sidebar objectValueForTableColumn: col row: 0];
  PASS_EQUAL([first description], @"Places", "the home folder is under Places");

  END_SET("GBFilePanels defaults")

  DESTROY(arp);
  return 0;
}
