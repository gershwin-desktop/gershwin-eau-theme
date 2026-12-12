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
 * path that is no folder and is dismissed with Escape.  "/" or "~" typed
 * in the files starts Go to with it, and Go to a file opens it (open
 * panel) or takes its name (save panel).  The name of a save panel takes
 * paths too: a folder typed is gone to and the name before it comes back,
 * a path to a new file saves it in that folder.  Both fields complete a
 * path in grey (Tab or Right Arrow takes it, Return goes by what was
 * typed), and "*.txt" shows the matching files.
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

static NSForm *findForm(NSView *view)
{
  NSView *sub;
  if ([view isKindOfClass: [NSForm class]])
    {
      return (NSForm *)view;
    }
  for (sub in [view subviews])
    {
      NSForm *found = findForm(sub);
      if (found != nil)
        {
          return found;
        }
    }
  return nil;
}

static NSString *nameIn(NSSavePanel *panel)
{
  NSForm *form = findForm([panel contentView]);
  NSText *editor = [panel fieldEditor: NO forObject: form];
  if (editor != nil && [editor delegate] == (id)form)
    {
      return [editor string];
    }
  return [[form cellAtIndex: 0] stringValue];
}

/* Types over the whole name, as a user does after selecting it. */
static void typeName(NSSavePanel *panel, NSString *text)
{
  NSForm *form = findForm([panel contentView]);
  [form selectTextAtIndex: 0];
  NSText *editor = [panel fieldEditor: NO forObject: form];
  [editor selectAll: nil];
  [editor insertText: text];
}

static NSString *b(NSString *a)
{
  return [a stringByAppendingPathComponent: @"B"];
}

static NSSearchField *findSearch(NSView *view)
{
  NSView *sub;
  if ([view isKindOfClass: [NSSearchField class]])
    {
      return (NSSearchField *)view;
    }
  for (sub in [view subviews])
    {
      NSSearchField *found = findSearch(sub);
      if (found != nil)
        {
          return found;
        }
    }
  return nil;
}

/* Types into the field being edited, replacing what it holds, the way
 * keys do: the field and its delegate hear of the change. */
static void typeInto(NSWindow *window, NSString *text)
{
  NSText *editor = (NSText *)[window firstResponder];
  if ([editor isKindOfClass: [NSText class]])
    {
      [editor selectAll: nil];
      [editor insertText: text];
    }
}

static NSString *editedText(NSWindow *window)
{
  NSText *editor = (NSText *)[window firstResponder];
  return [editor isKindOfClass: [NSText class]] ? [editor string] : nil;
}

static NSString *rightArrow(void)
{
  unichar c = NSRightArrowFunctionKey;
  return [NSString stringWithCharacters: &c length: 1];
}

/* A save sheet: the grey typeahead and "*.txt" in the name and in Go to. */
static void checkTypeahead(NSSavePanel *panel, NSString *name)
{
  const char *n = [name UTF8String];
  NSString *a = [root stringByAppendingPathComponent: @"A"];
  NSString *typed = [a stringByAppendingPathComponent: @"no"];

  [[findForm([panel contentView]) window] makeFirstResponder: nil];
  typeName(panel, typed);
  spin(0.2);
  PASS([nameIn(panel) isEqual: [typed stringByAppendingString: @"te.txt"]],
       "%s: a path typed as the name is completed in grey (%s)", n, [nameIn(panel) UTF8String]);
  PASS(NSEqualRanges([(NSText *)[panel firstResponder] selectedRange],
                     NSMakeRange([typed length], 0)),
       "%s: the insertion point stays after what was typed (%s)", n,
       [NSStringFromRange([(NSText *)[panel firstResponder] selectedRange]) UTF8String]);
  sendKey(panel, @"\t", @"\t", 0);
  spin(0.2);
  PASS([nameIn(panel) isEqual: [a stringByAppendingPathComponent: @"note.txt"]]
       && [(NSText *)[panel firstResponder] selectedRange].location == [nameIn(panel) length],
       "%s: Tab takes the completion", n);

  typeName(panel, [a stringByAppendingPathComponent: @"B"]);
  spin(0.2);
  PASS([nameIn(panel) isEqual: [b(a) stringByAppendingString: @"/"]],
       "%s: a folder is completed with /", n);
  sendKey(panel, @"x", @"x", 0);
  spin(0.2);
  PASS([nameIn(panel) isEqual: [b(a) stringByAppendingString: @"x"]],
       "%s: typing on puts the grey text away (%s)", n, [nameIn(panel) UTF8String]);

  typeName(panel, @"*.txt");
  pressReturn(panel);
  spin(0.8);
  PASS([[findSearch([panel contentView]) stringValue] isEqual: @"*.txt"],
       "%s: *.txt as the name shows the matching files", n);
  PASS(![findSearch([panel contentView]) isHiddenOrHasHiddenAncestor],
       "%s: in the list, with the pattern in the search field", n);
  PASS([panel isVisible] && [nameIn(panel) isEqual: @"Report.txt"],
       "%s: saving nothing and keeping the name (%s)", n, [nameIn(panel) UTF8String]);

  commandShiftG(panel);
  spin(0.2);
  typeInto(panel, [root stringByAppendingPathComponent: @"A/n"]);
  spin(0.2);
  PASS([editedText(panel) isEqual: [a stringByAppendingPathComponent: @"note.txt"]],
       "%s: the Go to field completes too", n);
  pressReturn(panel);
  spin(0.2);
  PASS(sameFolder([panel directory], root) && findLabel([panel contentView], @"Go to:") != nil
       && [editedText(panel) isEqual: [a stringByAppendingPathComponent: @"n"]],
       "%s: Return goes by what was typed, not the grey text (%s)", n,
       [editedText(panel) UTF8String]);
  typeInto(panel, [root stringByAppendingPathComponent: @"A/B"]);
  spin(0.2);
  sendKey(panel, rightArrow(), rightArrow(), 0);
  spin(0.2);
  PASS([editedText(panel) isEqual: [b(a) stringByAppendingString: @"/"]],
       "%s: Right Arrow takes the completion", n);
  typeInto(panel, [root stringByAppendingPathComponent: @"A/*.TXT"]);
  pressReturn(panel);
  spin(0.4);
  PASS(sameFolder([panel directory], a)
       && [[findSearch([panel contentView]) stringValue] isEqual: @"*.TXT"],
       "%s: Go to a folder and a pattern shows its matching files", n);

  NSSearchField *search = findSearch([panel contentView]);
  [search setStringValue: @""];
  [search sendAction: [search action] to: [search target]];
  [panel setDirectory: root];
  spin(0.3);
}

/* A save panel, a sheet or not: paths typed as the name. */
static void checkNameField(NSSavePanel *panel, NSString *name)
{
  const char *n = [name UTF8String];
  NSString *a = [root stringByAppendingPathComponent: @"A"];
  NSString *b = [a stringByAppendingPathComponent: @"B"];

  PASS([nameIn(panel) isEqual: @"Report.txt"], "%s: the panel offers the name (%s)", n,
       [nameIn(panel) UTF8String]);
  typeName(panel, [a stringByAppendingString: @"/"]);
  spin(0.1);
  PASS(sameFolder([panel directory], root), "%s: a path being typed does not move the panel yet", n);
  pressReturn(panel);
  spin(0.2);
  PASS(sameFolder([panel directory], a), "%s: Return with a folder path goes there", n);
  PASS([panel isVisible], "%s: and does not save", n);
  PASS([nameIn(panel) isEqual: @"Report.txt"], "%s: the name typed over comes back (%s)", n,
       [nameIn(panel) UTF8String]);

  typeName(panel, @"B");
  pressReturn(panel);
  spin(0.2);
  PASS(sameFolder([panel directory], b), "%s: the name of a folder shown goes into it", n);
  PASS([nameIn(panel) isEqual: @"Report.txt"], "%s: keeping the name", n);

  typeName(panel, @"..");
  pressReturn(panel);
  spin(0.2);
  PASS(sameFolder([panel directory], a), "%s: .. goes to the enclosing folder", n);

  typeName(panel, @"~");
  pressReturn(panel);
  spin(0.2);
  PASS(sameFolder([panel directory], NSHomeDirectory()), "%s: ~ goes home", n);

  typeName(panel, root);
  pressReturn(panel);
  spin(0.2);
  typeName(panel, @"no such folder/x.txt");
  pressReturn(panel);
  spin(0.2);
  PASS([panel isVisible] && sameFolder([panel directory], root),
       "%s: a path into a folder that does not exist saves nothing", n);
  PASS([nameIn(panel) isEqual: @"no such folder/x.txt"], "%s: and stays to be corrected", n);

  typeName(panel, @"Report.txt");
  commandShiftG(panel);
  spin(0.3);
  NSWindow *sheet = [panel attachedSheet];
  NSWindow *keys = sheet != nil ? sheet : (NSWindow *)panel;
  typePath(keys, [a stringByAppendingPathComponent: @"note.txt"]);
  pressReturn(keys);
  spin(0.3);
  PASS(sameFolder([panel directory], a) && [nameIn(panel) isEqual: @"note.txt"],
       "%s: Go to a file shows its folder and takes its name (%s)", n, [nameIn(panel) UTF8String]);
  PASS([panel isVisible], "%s: without saving over it", n);

  typeName(panel, @"B/new.txt");
  pressReturn(panel);
  spin(0.3);
}

/* "/" typed in the files starts Go to with it; a path to a file opens it. */
static void checkSlashOpens(NSSavePanel *panel, NSString *name)
{
  const char *n = [name UTF8String];
  NSWindow *sheet;
  NSWindow *keys;

  sendKey(panel, @"~", @"~", NSShiftKeyMask);
  spin(0.3);
  sheet = [panel attachedSheet];
  keys = sheet != nil ? sheet : (NSWindow *)panel;
  PASS([[keys firstResponder] isKindOfClass: [NSText class]]
       && [[(NSText *)[keys firstResponder] string] hasPrefix: @"~"],
       "%s: ~ typed in the files starts Go to with ~", n);
  pressEscape(keys);
  spin(0.3);

  sendKey(panel, @"/", @"/", 0);
  spin(0.3);
  sheet = [panel attachedSheet];
  keys = sheet != nil ? sheet : (NSWindow *)panel;
  PASS([[keys firstResponder] isKindOfClass: [NSText class]]
       && [[(NSText *)[keys firstResponder] string] isEqual: @"/"],
       "%s: / typed in the files starts Go to with /", n);
  typePath(keys, [root stringByAppendingPathComponent: @"A/note.txt"]);
  pressReturn(keys);
  spin(0.3);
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

/* Paths in the name of a save panel of its own, ending in a save. */
@interface NameDriver : NSObject
{
@public
  NSSavePanel *panel;
}
- (void) drive: (NSTimer *)timer;
@end

@implementation NameDriver
- (void) drive: (NSTimer *)timer
{
  checkNameField(panel, @"save panel of its own");
}
@end

@interface SlashDriver : NSObject
{
@public
  NSSavePanel *panel;
}
- (void) drive: (NSTimer *)timer;
@end

@implementation SlashDriver
- (void) drive: (NSTimer *)timer
{
  checkSlashOpens(panel, @"open panel of its own");
}
@end

static void runModalNames(void)
{
  NSSavePanel *panel = [NSSavePanel savePanel];
  NameDriver *driver = [[NameDriver new] autorelease];
  NSString *saved = [root stringByAppendingPathComponent: @"A/B/new.txt"];
  NSTimer *timer;

  driver->panel = panel;
  timer = [NSTimer timerWithTimeInterval: 0.3 target: driver selector: @selector(drive:)
                                userInfo: nil repeats: NO];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
  PASS([panel runModalForDirectory: root file: @"Report.txt"] == NSFileHandlingPanelOKButton,
       "save panel of its own: a path to a new file saves");
  PASS(sameFolder([[panel filename] stringByDeletingLastPathComponent],
                  [saved stringByDeletingLastPathComponent])
       && [[[panel filename] lastPathComponent] isEqual: @"new.txt"],
       "save panel of its own: in the folder typed (%s)", [[panel filename] UTF8String]);
}

static void runModalSlash(void)
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  SlashDriver *driver = [[SlashDriver new] autorelease];
  NSTimer *timer;

  driver->panel = panel;
  timer = [NSTimer timerWithTimeInterval: 0.3 target: driver selector: @selector(drive:)
                                userInfo: nil repeats: NO];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
  PASS([panel runModalForDirectory: root file: nil] == NSFileHandlingPanelOKButton,
       "open panel of its own: Go to a file opens it");
  PASS([[[panel filename] lastPathComponent] isEqual: @"note.txt"],
       "open panel of its own: the file typed (%s)", [[panel filename] UTF8String]);
}

static void waitFor(NSInteger *result)
{
  NSDate *limit = [NSDate dateWithTimeIntervalSinceNow: 5.0];
  while (*result == -1 && [limit timeIntervalSinceNow] > 0)
    {
      spin(0.05);
    }
}

static void runSheetNames(NSWindow *parent, NSString *name, BOOL expand)
{
  NSSavePanel *panel = [NSSavePanel savePanel];
  __block NSInteger result = -1;

  [panel setDirectory: root];
  [panel setNameFieldStringValue: @"Report.txt"];
  [panel beginSheetModalForWindow: parent completionHandler: ^(NSInteger r) { result = r; }];
  spin(0.5);
  if (expand)
    {
      NSButton *disclosure = findDisclosure([panel contentView]);
      if (disclosure != nil && [disclosure state] == NSOffState)
        {
          [disclosure performClick: nil];
          spin(0.6);
        }
    }
  [[NSFileManager defaultManager] removeItemAtPath:
    [root stringByAppendingPathComponent: @"A/B/new.txt"] error: NULL];
  checkTypeahead(panel, name);
  checkNameField(panel, name);
  waitFor(&result);
  PASS(result == NSFileHandlingPanelOKButton
       && [[[panel filename] lastPathComponent] isEqual: @"new.txt"]
       && sameFolder([[panel filename] stringByDeletingLastPathComponent],
                     [root stringByAppendingPathComponent: @"A/B"]),
       "%s: a path to a new file saves it there (%s)", [name UTF8String],
       [[panel filename] UTF8String]);
}

static void runSheetSlash(NSWindow *parent)
{
  NSOpenPanel *panel = [NSOpenPanel openPanel];
  __block NSInteger result = -1;

  [panel setDirectory: root];
  [panel beginSheetModalForWindow: parent completionHandler: ^(NSInteger r) { result = r; }];
  spin(0.5);
  checkSlashOpens(panel, @"open sheet");
  waitFor(&result);
  PASS(result == NSFileHandlingPanelOKButton
       && [[[panel filename] lastPathComponent] isEqual: @"note.txt"],
       "open sheet: Go to a file opens it (%s)", [[panel filename] UTF8String]);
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
  [@"note" writeToFile: [root stringByAppendingPathComponent: @"A/note.txt"]
            atomically: NO encoding: NSUTF8StringEncoding error: NULL];

  [NSApplication sharedApplication];
  PASS([bundle load], "behaviors bundle loads from %s", [path UTF8String]);

  runModal([NSOpenPanel openPanel], @"open panel of its own");
  runModal([NSSavePanel savePanel], @"save panel of its own");
  runModalNames();
  runModalSlash();

  parent = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 800, 600)
                                       styleMask: NSTitledWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  [parent orderFront: nil];
  runSheet([NSOpenPanel openPanel], parent, @"open sheet", NO);
  [[NSUserDefaults standardUserDefaults] setBool: NO forKey: @"GBFilePanelExpanded"];
  runSheet([NSSavePanel savePanel], parent, @"compact save sheet", NO);
  runSheet([NSSavePanel savePanel], parent, @"expanded save sheet", YES);
  runSheetSlash(parent);
  [[NSUserDefaults standardUserDefaults] setBool: NO forKey: @"GBFilePanelExpanded"];
  runSheetNames(parent, @"compact save sheet", NO);
  runSheetNames(parent, @"expanded save sheet", YES);
  [parent close];

  [fm removeItemAtPath: root error: NULL];
  END_SET("GBFilePanels Go to folder")

  DESTROY(arp);
  return 0;
}
