/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

/* ObjectTesting coverage for choosing a folder in the list of the open
 * panel.  A panel that may choose folders answers the folder clicked when
 * Open is pressed, not the folder it shows; a panel that only chooses
 * files goes into the folder clicked on Open instead, and a file clicked
 * is still the answer.  An application bundle is such a file: a click
 * selects it and Open answers it, without the panel going inside it.
 * The clicks are mouse events sent to the list as a
 * user's arrive.  The panels come from the GershwinBehaviors bundle built
 * next to this directory.  Needs an X display; run from this directory
 * with -GSTheme GNUstep and no user bundles:
 *   DISPLAY=:97 ./obj/t_GBOpenFolder -GSTheme GNUstep \
 *     -GSAppKitUserBundles '()' */

#import <AppKit/AppKit.h>
#import "Testing.h"

static NSString *root;

static void spin(NSTimeInterval seconds)
{
  NSDate *limit = [NSDate dateWithTimeIntervalSinceNow: seconds];
  while ([limit timeIntervalSinceNow] > 0)
    {
      NSEvent *e = [NSApp nextEventMatchingMask: NSAnyEventMask
                                      untilDate: [NSDate dateWithTimeIntervalSinceNow: 0.02]
                                         inMode: ([NSApp modalWindow] != nil
                                                  ? NSModalPanelRunLoopMode : NSDefaultRunLoopMode)
                                        dequeue: YES];
      if (e != nil)
        {
          [NSApp sendEvent: e];
        }
    }
}

static BOOL samePath(NSString *a, NSString *b)
{
  return [[a stringByResolvingSymlinksInPath] isEqual: [b stringByResolvingSymlinksInPath]];
}

/* The list of files: the table whose click action picks a file. */
static NSTableView *findList(NSView *view)
{
  NSView *sub;
  if ([view isKindOfClass: [NSTableView class]]
      && [(NSTableView *)view action] == NSSelectorFromString(@"listClicked:"))
    {
      return (NSTableView *)view;
    }
  for (sub in [view subviews])
    {
      NSTableView *found = findList(sub);
      if (found != nil)
        {
          return found;
        }
    }
  return nil;
}

static NSSegmentedControl *findViewMode(NSView *view)
{
  NSView *sub;
  /* Back and Forward have two segments too; the action tells them apart. */
  if ([view isKindOfClass: [NSSegmentedControl class]]
      && [(NSSegmentedControl *)view action] == NSSelectorFromString(@"viewModeClicked:"))
    {
      return (NSSegmentedControl *)view;
    }
  for (sub in [view subviews])
    {
      NSSegmentedControl *found = findViewMode(sub);
      if (found != nil)
        {
          return found;
        }
    }
  return nil;
}

/* Shows the files as a list, as the panel does by default. */
static NSTableView *showList(NSOpenPanel *panel)
{
  NSSegmentedControl *mode = findViewMode([panel contentView]);
  if (mode != nil && [mode selectedSegment] != 0)
    {
      [mode setSelectedSegment: 0];
      [mode sendAction: [mode action] to: [mode target]];
      spin(0.3);
    }
  return findList([panel contentView]);
}

static NSInteger rowNamed(NSTableView *list, NSString *name)
{
  NSInteger row;
  NSTableColumn *column = [[list tableColumns] objectAtIndex: 0];
  for (row = 0; row < [list numberOfRows]; row++)
    {
      id value = [[list dataSource] tableView: list objectValueForTableColumn: column row: row];
      if ([[value description] isEqual: name])
        {
          return row;
        }
    }
  return -1;
}

static NSEvent *mouse(NSEventType type, NSTableView *list, NSPoint point)
{
  return [NSEvent mouseEventWithType: type
                            location: [list convertPoint: point toView: nil]
                       modifierFlags: 0
                           timestamp: [[NSProcessInfo processInfo] systemUptime]
                        windowNumber: [[list window] windowNumber]
                             context: nil
                         eventNumber: 0
                          clickCount: 1
                            pressure: 1];
}

/* A single click on the row: the release waits in the queue for the
 * table's own tracking, as it does when a user clicks. */
static BOOL clickRow(NSTableView *list, NSString *name)
{
  NSInteger row = rowNamed(list, name);
  if (row < 0)
    {
      return NO;
    }
  NSRect rect = [list rectOfRow: row];
  NSPoint point = NSMakePoint(NSMidX(rect), NSMidY(rect));
  [NSApp postEvent: mouse(NSLeftMouseUp, list, point) atStart: NO];
  [list mouseDown: mouse(NSLeftMouseDown, list, point)];
  spin(0.2);
  return YES;
}

@interface Driver : NSObject
{
@public
  NSOpenPanel *panel;
  NSString *click;
  BOOL entered;      /* Open went into the folder instead of ending */
  BOOL doubleClick;  /* instead of a click and Open */
  BOOL stayed;       /* the list still shows what was clicked, selected */
  NSTimer *checkTimer;
}
- (void) drive: (NSTimer *)timer;
- (void) check: (NSTimer *)timer;
@end

@implementation Driver
- (void) drive: (NSTimer *)timer
{
  NSTableView *list = showList(panel);
  PASS(samePath([panel directory], root), "the panel shows the folder it was asked to (%s)",
       [[panel directory] UTF8String]);
  PASS(list != nil && clickRow(list, click), "the list shows %s to click", [click UTF8String]);
  NSInteger row = list != nil ? rowNamed(list, click) : -1;
  stayed = row >= 0 && [list selectedRow] == row;
  /* No events are read after Open: the one that wakes the modal loop when
   * Open ends it must reach that loop. */
  if (doubleClick)
    {
      [NSApp sendAction: [list doubleAction] to: [list target] from: list];
    }
  else
    {
      [panel ok: nil];
    }
  checkTimer = [NSTimer timerWithTimeInterval: 0.3 target: self selector: @selector(check:)
                                     userInfo: nil repeats: NO];
  [[NSRunLoop currentRunLoop] addTimer: checkTimer forMode: NSModalPanelRunLoopMode];
}

/* Only runs while the panel is still up: Open did not end it. */
- (void) check: (NSTimer *)timer
{
  entered = samePath([panel directory], [root stringByAppendingPathComponent: click]);
  [panel cancel: nil];
}
@end

static NSInteger run(NSOpenPanel *panel, NSString *click, BOOL *entered)
{
  Driver *driver = [[Driver new] autorelease];
  NSTimer *timer;
  NSInteger result;

  driver->panel = panel;
  driver->click = click;
  timer = [NSTimer timerWithTimeInterval: 0.4 target: driver selector: @selector(drive:)
                                userInfo: nil repeats: NO];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
  result = [panel runModalForDirectory: root file: nil];
  /* Open ended the run: the check must not reach the next one. */
  [driver->checkTimer invalidate];
  if (entered != NULL)
    {
      *entered = driver->entered;
    }
  return result;
}

/* A run that offers applications, as a dialog that asks which one to open
 * a document with. */
static void checkApplication(BOOL doubleClick)
{
  NSString *how = doubleClick ? @"double click" : @"click and Open";
  NSString *application = [root stringByAppendingPathComponent: @"Painter.app"];
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  Driver *driver = [[Driver new] autorelease];
  NSInteger result;

  [panel setCanChooseFiles: YES];
  [panel setCanChooseDirectories: NO];
  driver->panel = panel;
  driver->click = @"Painter.app";
  driver->doubleClick = doubleClick;
  [[NSRunLoop currentRunLoop]
    addTimer: [NSTimer timerWithTimeInterval: 0.4 target: driver selector: @selector(drive:)
                                    userInfo: nil repeats: NO]
     forMode: NSModalPanelRunLoopMode];
  result = [panel runModalForDirectory: root file: nil types: [NSArray arrayWithObject: @"app"]];
  [driver->checkTimer invalidate];
  PASS(driver->stayed, "%s: an application clicked is selected, the panel stays in its folder",
       [how UTF8String]);
  PASS(result == NSFileHandlingPanelOKButton && samePath([panel filename], application),
       "%s: the application is the answer (%ld, %s)", [how UTF8String], (long)result,
       [[panel filename] UTF8String]);
}

/* What the next run shows: its folder and the row selected in its list. */
@interface Looker : NSObject
{
@public
  NSOpenPanel *panel;
  NSString *directory;
  NSString *selected;
}
- (void) look: (NSTimer *)timer;
@end

@implementation Looker
- (void) look: (NSTimer *)timer
{
  NSTableView *list = showList(panel);
  NSInteger row = [list selectedRow];
  directory = [[panel directory] copy];
  if (row >= 0)
    {
      NSTableColumn *column = [[list tableColumns] objectAtIndex: 0];
      selected = [[[[list dataSource] tableView: list objectValueForTableColumn: column row: row]
                    description] copy];
    }
  [panel cancel: nil];
}
@end

/* A run that names no folder, as most applications start one. */
static Looker *lookAtNextRun(NSOpenPanel *panel)
{
  Looker *looker = [[Looker new] autorelease];
  looker->panel = panel;
  [[NSRunLoop currentRunLoop]
    addTimer: [NSTimer timerWithTimeInterval: 0.4 target: looker selector: @selector(look:)
                                    userInfo: nil repeats: NO]
     forMode: NSModalPanelRunLoopMode];
  [panel runModalForDirectory: nil file: nil];
  return looker;
}

int main(int argc, char **argv)
{
  CREATE_AUTORELEASE_POOL(arp);
  NSString *path = [[[NSFileManager defaultManager] currentDirectoryPath]
    stringByAppendingPathComponent: @"../GershwinBehaviors.bundle"];
  NSBundle *bundle = [NSBundle bundleWithPath: path];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSString *folder;
  NSOpenPanel *panel;
  BOOL entered = NO;

  START_SET("GBFilePanels choosing a folder in the list")

  root = [NSTemporaryDirectory() stringByAppendingPathComponent:
           [NSString stringWithFormat: @"t_GBOpenFolder-%d", (int)getpid()]];
  folder = [root stringByAppendingPathComponent: @"Chapters"];
  [fm createDirectoryAtPath: folder withIntermediateDirectories: YES attributes: nil error: NULL];
  [fm createDirectoryAtPath: [root stringByAppendingPathComponent: @"Painter.app/Resources"]
      withIntermediateDirectories: YES attributes: nil error: NULL];
  [@"note" writeToFile: [root stringByAppendingPathComponent: @"note.txt"]
            atomically: NO encoding: NSUTF8StringEncoding error: NULL];

  [NSApplication sharedApplication];
  PASS([bundle load], "behaviors bundle loads from %s", [path UTF8String]);

  panel = [NSOpenPanel openPanel];
  [panel setCanChooseFiles: YES];
  [panel setCanChooseDirectories: YES];
  [panel setAllowsMultipleSelection: YES];
  PASS(run(panel, @"Chapters", NULL) == NSFileHandlingPanelOKButton,
       "a panel that chooses folders ends with Open on a folder");
  PASS([[panel URLs] count] == 1 && samePath([[[panel URLs] lastObject] path], folder),
       "and answers the folder clicked, not the one shown (%s)",
       [[[[panel URLs] lastObject] path] UTF8String]);
  PASS(samePath([panel filename], folder), "also as its file name");

  panel = [NSOpenPanel openPanel];
  [panel setCanChooseFiles: YES];
  [panel setCanChooseDirectories: YES];
  [panel setAllowsMultipleSelection: NO];
  PASS(run(panel, @"note.txt", NULL) == NSFileHandlingPanelOKButton
       && samePath([[[panel URLs] lastObject] path], [root stringByAppendingPathComponent: @"note.txt"]),
       "a file clicked is still the answer");

  panel = [NSOpenPanel openPanel];
  [panel setCanChooseFiles: NO];
  [panel setCanChooseDirectories: YES];
  PASS(run(panel, @"Chapters", NULL) == NSFileHandlingPanelOKButton
       && samePath([[[panel URLs] lastObject] path], folder),
       "a panel that chooses only folders answers the folder clicked");

  /* The next panel opens where the user was, not inside the answer */
  Looker *again = lookAtNextRun(panel);
  PASS(samePath(again->directory, root) && [again->selected isEqual: @"Chapters"],
       "the same panel opens again on the folder chosen, selected (%s, %s)",
       [again->directory UTF8String], [again->selected UTF8String]);
  panel = [NSOpenPanel openPanel];
  [panel setCanChooseFiles: NO];
  [panel setCanChooseDirectories: YES];
  run(panel, @"Chapters", NULL);
  panel = [NSOpenPanel openPanel];
  [panel setCanChooseFiles: NO];
  [panel setCanChooseDirectories: YES];
  again = lookAtNextRun(panel);
  PASS(samePath(again->directory, root) && [again->selected isEqual: @"Chapters"],
       "so does the next open panel asked for (%s, %s)",
       [again->directory UTF8String], [again->selected UTF8String]);

  panel = [NSOpenPanel openPanel];
  [panel setCanChooseFiles: YES];
  [panel setCanChooseDirectories: NO];
  PASS(run(panel, @"Chapters", &entered) == NSFileHandlingPanelCancelButton && entered,
       "a panel that chooses only files goes into the folder on Open");

  checkApplication(NO);
  checkApplication(YES);
  panel = [NSOpenPanel openPanel];
  [panel setCanChooseDirectories: NO];
  again = lookAtNextRun(panel);
  PASS(samePath(again->directory, root),
       "and the next panel opens on the folder of the application, not inside it (%s)",
       [again->directory UTF8String]);

  [fm removeItemAtPath: root error: NULL];
  END_SET("GBFilePanels choosing a folder in the list")

  DESTROY(arp);
  return 0;
}
