/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause
 */

/* ObjectTesting coverage for Command-Shift-G in the open and save panels.
 * A panel of its own (run with -runModal) asks for the path in a sheet on
 * the panel.  A panel that is itself a sheet cannot carry another sheet (it
 * would come up as a window of its own), so it asks in its toolbar row:
 * Return goes to the folder, Escape puts the toolbar back, and neither
 * reaches the panel's own Save, Open or Cancel buttons.  Each kind goes to
 * an absolute path, a path relative to the folder shown, "~", refuses a
 * path that is no folder and is dismissed with Escape.
 *
 * The keys are events sent through the application, as typed keys arrive.
 * The panels come from the GershwinBehaviors bundle built next to this
 * directory.  Needs an X display; run from this directory with
 * -GSTheme GNUstep and no user bundles:
 *   DISPLAY=:97 ./obj/t_GBGoToFolder -GSTheme GNUstep \
 *     -GSAppKitUserBundles '()' */

#import <AppKit/AppKit.h>
#import "Testing.h"

static NSString *root;

static NSEvent *keyEvent(NSWindow *window, NSString *chars, NSString *plain, NSUInteger mods)
{
  return [NSEvent keyEventWithType: NSKeyDown
                          location: NSZeroPoint
                     modifierFlags: mods
                         timestamp: [[NSProcessInfo processInfo] systemUptime]
                      windowNumber: [window windowNumber]
                           context: nil
                        characters: chars
       charactersIgnoringModifiers: plain
                         isARepeat: NO
                           keyCode: 0];
}

/* What -[NSApplication sendEvent:] does with a typed key: the key window
 * gets it as a key equivalent first, then as an event.  The window is used
 * directly because a test program is never made the key window by a window
 * manager. */
static void sendKey(NSWindow *window, NSString *chars, NSString *plain, NSUInteger mods)
{
  NSEvent *event = keyEvent(window, chars, plain, mods);
  if (![window performKeyEquivalent: event])
    {
      [window sendEvent: event];
    }
}

static void commandShiftG(NSWindow *window)
{
  sendKey(window, @"G", @"G", NSCommandKeyMask | NSShiftKeyMask);
}

static void pressReturn(NSWindow *window)
{
  sendKey(window, @"\r", @"\r", 0);
}

static void pressEscape(NSWindow *window)
{
  sendKey(window, @"\e", @"\e", 0);
}

/* Lets the panel draw and the sheet machinery settle. */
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

/* The label of the inline row, found anywhere in the window. */
static NSTextField *findLabel(NSView *view, NSString *text)
{
  NSView *sub;
  if ([view isKindOfClass: [NSTextField class]] && ![view isHidden]
      && [[(NSTextField *)view stringValue] isEqual: text])
    {
      return (NSTextField *)view;
    }
  for (sub in [view subviews])
    {
      NSTextField *found = findLabel(sub, text);
      if (found != nil)
        {
          return found;
        }
    }
  return nil;
}

static NSButton *findDisclosure(NSView *view)
{
  NSView *sub;
  if ([view isKindOfClass: [NSButton class]]
      && [(NSButton *)view bezelStyle] == NSRoundedDisclosureBezelStyle)
    {
      return (NSButton *)view;
    }
  for (sub in [view subviews])
    {
      NSButton *found = findDisclosure(sub);
      if (found != nil)
        {
          return found;
        }
    }
  return nil;
}

static NSUInteger visibleWindows(void)
{
  NSUInteger n = 0;
  NSWindow *w;
  for (w in [NSApp windows])
    {
      if ([w isVisible] && ![w isKindOfClass: NSClassFromString(@"NSIconWindow")]
          && ![w isKindOfClass: NSClassFromString(@"NSMenuPanel")])
        {
          n++;
        }
    }
  return n;
}

/* Replaces what the Go to field holds, as typing over the selection does. */
static void typePath(NSWindow *window, NSString *path)
{
  NSText *editor = (NSText *)[window firstResponder];
  if ([editor isKindOfClass: [NSText class]])
    {
      [editor setString: path];
    }
}

static BOOL sameFolder(NSString *a, NSString *b)
{
  return [[a stringByResolvingSymlinksInPath] isEqual: [b stringByResolvingSymlinksInPath]];
}

/* A panel that is a sheet: the row in its toolbar. */
static void checkRow(NSSavePanel *panel, NSString *name, NSUInteger windowsBefore)
{
  const char *n = [name UTF8String];
  NSString *a = [root stringByAppendingPathComponent: @"A"];
  NSString *b = [a stringByAppendingPathComponent: @"B"];

  commandShiftG(panel);
  spin(0.2);
  PASS(findLabel([panel contentView], @"Go to:") != nil, "%s: Command-Shift-G shows the Go to row", n);
  PASS(visibleWindows() == windowsBefore, "%s: and no window of its own", n);
  PASS([panel attachedSheet] == nil, "%s: and no sheet on the sheet", n);
  PASS([[panel firstResponder] isKindOfClass: [NSText class]], "%s: the path field has the focus", n);

  typePath(panel, a);
  pressReturn(panel);
  spin(0.2);
  PASS(sameFolder([panel directory], a), "%s: Return goes to an absolute path (%s)", n,
       [[panel directory] UTF8String]);
  PASS(findLabel([panel contentView], @"Go to:") == nil, "%s: and puts the toolbar back", n);
  PASS([panel isVisible], "%s: the panel is still up after Return", n);

  commandShiftG(panel);
  spin(0.1);
  typePath(panel, @"B");
  pressReturn(panel);
  spin(0.2);
  PASS(sameFolder([panel directory], b), "%s: a relative path is taken from the folder shown", n);

  commandShiftG(panel);
  spin(0.1);
  typePath(panel, @"no such folder");
  pressReturn(panel);
  spin(0.2);
  PASS(sameFolder([panel directory], b), "%s: a path that is no folder changes nothing", n);
  PASS(findLabel([panel contentView], @"Go to:") != nil, "%s: and leaves the row up to correct it", n);
  PASS([panel isVisible], "%s: the panel is still up", n);

  pressEscape(panel);
  spin(0.2);
  PASS(findLabel([panel contentView], @"Go to:") == nil, "%s: Escape puts the toolbar back", n);
  PASS([panel isVisible], "%s: and does not cancel the panel", n);

  commandShiftG(panel);
  spin(0.1);
  typePath(panel, @"~");
  pressReturn(panel);
  spin(0.2);
  PASS(sameFolder([panel directory], NSHomeDirectory()), "%s: ~ goes home", n);
}

/* A panel of its own: the sheet on it. */
static void checkSheet(NSSavePanel *panel, NSString *name)
{
  const char *n = [name UTF8String];
  NSString *a = [root stringByAppendingPathComponent: @"A"];
  NSWindow *sheet;

  commandShiftG(panel);
  spin(0.3);
  sheet = [panel attachedSheet];
  PASS(sheet != nil && [sheet isVisible], "%s: Command-Shift-G shows a sheet on the panel", n);
  PASS(findLabel([sheet contentView], @"Go to the folder:") != nil, "%s: asking for the folder", n);
  typePath(sheet, a);
  pressReturn(sheet);
  spin(0.3);
  PASS(sameFolder([panel directory], a), "%s: Return in the sheet goes there", n);
  PASS([panel attachedSheet] == nil && ![sheet isVisible], "%s: and the sheet is gone", n);
  PASS([panel isVisible], "%s: the panel is still up", n);

  commandShiftG(panel);
  spin(0.3);
  sheet = [panel attachedSheet];
  typePath(sheet, @"/");
  pressEscape(sheet);
  spin(0.3);
  PASS([panel attachedSheet] == nil && sameFolder([panel directory], a),
       "%s: Escape closes the sheet and stays in the folder", n);
  PASS([panel isVisible], "%s: and does not cancel the panel", n);
}

/* Runs check on the panel while it is up modally, then cancels it. */
@interface ModalDriver : NSObject
{
@public
  NSSavePanel *panel;
  NSString *name;
  NSUInteger windows;
}
- (void) drive: (NSTimer *)timer;
@end

@implementation ModalDriver
- (void) drive: (NSTimer *)timer
{
  checkSheet(panel, name);
  [panel cancel: nil];
}
@end

static void runModal(NSSavePanel *panel, NSString *name)
{
  ModalDriver *driver = [[ModalDriver new] autorelease];
  NSTimer *timer;

  driver->panel = panel;
  driver->name = name;
  [panel setDirectory: root];
  timer = [NSTimer timerWithTimeInterval: 0.3 target: driver selector: @selector(drive:)
                                userInfo: nil repeats: NO];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
  PASS([panel runModalForDirectory: root file: nil] == NSFileHandlingPanelCancelButton,
       "%s ends with Cancel", [name UTF8String]);
}

static void runSheet(NSSavePanel *panel, NSWindow *parent, NSString *name, BOOL expand)
{
  __block NSInteger result = -1;
  NSUInteger windows;
  NSDate *limit;

  [panel setDirectory: root];
  [panel beginSheetModalForWindow: parent completionHandler: ^(NSInteger r) { result = r; }];
  spin(0.5);
  PASS([panel sheetParent] == parent, "%s is a sheet", [name UTF8String]);
  if (expand)
    {
      NSButton *disclosure = findDisclosure([panel contentView]);
      if (disclosure != nil && [disclosure state] == NSOffState)
        {
          [disclosure performClick: nil];
          spin(0.6);
        }
    }
  windows = visibleWindows();
  checkRow(panel, name, windows);

  /* The disclosure button changes the layout: the row goes first. */
  NSButton *disclosure = findDisclosure([panel contentView]);
  if (disclosure != nil)
    {
      commandShiftG(panel);
      spin(0.1);
      [disclosure performClick: nil];
      spin(0.6);
      PASS(findLabel([panel contentView], @"Go to:") == nil,
           "%s: the disclosure button puts the toolbar back first", [name UTF8String]);
      [disclosure performClick: nil];
      spin(0.6);
    }

  /* Left open, the row is gone the next time the shared panel is used. */
  commandShiftG(panel);
  spin(0.1);
  [panel cancel: nil];
  limit = [NSDate dateWithTimeIntervalSinceNow: 5.0];
  while (result == -1 && [limit timeIntervalSinceNow] > 0)
    {
      spin(0.05);
    }
  PASS(result == NSFileHandlingPanelCancelButton, "%s ends with Cancel", [name UTF8String]);
  [panel setDirectory: root];
  result = -1;
  [panel beginSheetModalForWindow: parent completionHandler: ^(NSInteger r) { result = r; }];
  spin(0.5);
  PASS(findLabel([panel contentView], @"Go to:") == nil,
       "%s: a row left open is gone when the panel comes up again", [name UTF8String]);
  [panel cancel: nil];
  limit = [NSDate dateWithTimeIntervalSinceNow: 5.0];
  while (result == -1 && [limit timeIntervalSinceNow] > 0)
    {
      spin(0.05);
    }
}

int main(int argc, char **argv)
{
  CREATE_AUTORELEASE_POOL(arp);
  NSString *path = [[[NSFileManager defaultManager] currentDirectoryPath]
    stringByAppendingPathComponent: @"../GershwinBehaviors.bundle"];
  NSBundle *bundle = [NSBundle bundleWithPath: path];
  NSFileManager *fm = [NSFileManager defaultManager];
  NSWindow *parent;

  START_SET("GBFilePanels Go to folder")

  root = [NSTemporaryDirectory() stringByAppendingPathComponent:
           [NSString stringWithFormat: @"t_GBGoToFolder-%d", (int)getpid()]];
  [fm createDirectoryAtPath: [root stringByAppendingPathComponent: @"A/B"]
      withIntermediateDirectories: YES attributes: nil error: NULL];

  [NSApplication sharedApplication];
  PASS([bundle load], "behaviors bundle loads from %s", [path UTF8String]);

  runModal([NSOpenPanel openPanel], @"open panel of its own");
  runModal([NSSavePanel savePanel], @"save panel of its own");

  parent = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 800, 600)
                                       styleMask: NSTitledWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  [parent orderFront: nil];
  runSheet([NSOpenPanel openPanel], parent, @"open sheet", NO);
  [[NSUserDefaults standardUserDefaults] setBool: NO forKey: @"GBFilePanelExpanded"];
  runSheet([NSSavePanel savePanel], parent, @"compact save sheet", NO);
  runSheet([NSSavePanel savePanel], parent, @"expanded save sheet", YES);
  [parent close];

  [fm removeItemAtPath: root error: NULL];
  END_SET("GBFilePanels Go to folder")

  DESTROY(arp);
  return 0;
}
