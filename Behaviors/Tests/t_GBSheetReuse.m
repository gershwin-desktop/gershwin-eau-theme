/*
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for a panel that was a sheet and is then run as
 * an application-modal dialog, as the shared save panel is after Save As
 * and then Save as PDF: it has its title bar back, the window manager sees
 * a normal framed dialog (transient for no window), and it is the
 * key window, so Return and Escape reach it.
 *
 * The panels come from the GershwinBehaviors bundle built next to this
 * directory.  Needs an X display; run from this directory with the
 * GNUstep theme and no user bundles, under the window manager (key
 * windows need one):
 *   DISPLAY=:97 ./obj/t_GBSheetReuse -GSTheme GNUstep \
 *     -GSAppKitUserBundles '()' */

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>
#import <X11/Xatom.h>
#import <X11/Xlib.h>
#import "Testing.h"

static BOOL xWindowOf(NSWindow *window, Display **dpy, Window *xwin)
{
  GSDisplayServer *srv = GSServerForWindow(window);
  int num = (int)[window windowNumber];

  if (srv == nil || num == 0)
    {
      return NO;
    }
  *dpy = (Display *)[srv serverDevice];
  *xwin = (Window)(uintptr_t)[srv windowDevice: num];
  return (*dpy != NULL && *xwin != 0);
}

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

/* Looks at the panel while its modal session runs, then ends it. */
@interface Inspector : NSObject
{
@public
  NSWindow *panel;
  BOOL visible;
  BOOL titled;
  BOOL key;
  BOOL transientToOldParent;
  BOOL undecorated;
  BOOL sheetRole;
  BOOL closeEnded;
  NSTimer *fallback;
}
- (void) inspect: (NSTimer *)timer;
- (void) giveUp: (NSTimer *)timer;
@end

@implementation Inspector
- (void) inspect: (NSTimer *)timer
{
  Display *dpy;
  Window xwin;

  visible = [panel isVisible];
  titled = ([panel styleMask] & NSTitledWindowMask) != 0;
  key = [panel isKeyWindow];
  if (xWindowOf(panel, &dpy, &xwin))
    {
      Window transient = None;
      Atom motif = XInternAtom(dpy, "_MOTIF_WM_HINTS", False);
      Atom role = XInternAtom(dpy, "WM_WINDOW_ROLE", False);
      Atom type = None;
      int format = 0;
      unsigned long n = 0, after = 0;
      unsigned char *data = NULL;

      XSync(dpy, False);
      if (XGetTransientForHint(dpy, xwin, &transient) && transient != None)
        {
          /* libs-back names the root window for "no parent" */
          transientToOldParent = YES;
        }
      if (XGetWindowProperty(dpy, xwin, motif, 0, 5, False, motif, &type,
                             &format, &n, &after, &data) == Success
          && type == motif && format == 32 && n >= 3)
        {
          long *hints = (long *)data;

          /* Flag bit 1: the decorations field counts; 0 means none */
          undecorated = ((hints[0] & 2) != 0 && hints[2] == 0);
        }
      if (data != NULL)
        {
          XFree(data);
          data = NULL;
        }
      if (XGetWindowProperty(dpy, xwin, role, 0, 16, False, XA_STRING, &type,
                             &format, &n, &after, &data) == Success
          && type == XA_STRING && data != NULL)
        {
          sheetRole = (strncmp((char *)data, "sheet", n) == 0);
        }
      if (data != NULL)
        {
          XFree(data);
        }
    }
  /* Ended like the window manager's close button ends it (Cancel) */
  [panel performClose: nil];
  closeEnded = YES;
  wakeModalLoop();
  fallback = [NSTimer timerWithTimeInterval: 1.0
                                    target: self
                                  selector: @selector(giveUp:)
                                  userInfo: nil
                                   repeats: NO];
  [[NSRunLoop currentRunLoop] addTimer: fallback forMode: NSModalPanelRunLoopMode];
}

/* Still running a second after the close: end it so the test goes on. */
- (void) giveUp: (NSTimer *)timer
{
  if ([NSApp modalWindow] == panel)
    {
      closeEnded = NO;
      [NSApp stopModalWithCode: NSModalResponseAbort];
      wakeModalLoop();
    }
}
@end

static void runSheet(NSSavePanel *panel, NSWindow *parent, BOOL ok)
{
  __block NSInteger result = -1;
  NSDate *limit = [NSDate dateWithTimeIntervalSinceNow: 5.0];
  NSDate *up = [NSDate dateWithTimeIntervalSinceNow: 0.5];

  [panel beginSheetModalForWindow: parent
                completionHandler: ^(NSInteger r) { result = r; }];
  while ([up timeIntervalSinceNow] > 0)
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
                               beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.05]];
    }
  if (ok)
    {
      [panel ok: nil];
    }
  else
    {
      [panel cancel: nil];
    }
  while (result == -1 && [limit timeIntervalSinceNow] > 0)
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
                               beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.05]];
    }
  PASS(result == (ok ? NSFileHandlingPanelOKButton : NSFileHandlingPanelCancelButton),
       "the sheet ended with %s (got %ld)", ok ? "OK" : "Cancel", (long)result);
}

static void pump(NSTimeInterval seconds)
{
  NSDate *until = [NSDate dateWithTimeIntervalSinceNow: seconds];

  while ([until timeIntervalSinceNow] > 0)
    {
      [[NSRunLoop currentRunLoop] runMode: NSDefaultRunLoopMode
                               beforeDate: [NSDate dateWithTimeIntervalSinceNow: 0.05]];
    }
}

/* Save As in TextEdit: a synchronous run of the panel that the behaviors
 * attach to the document window as a sheet. */
@interface Answerer : NSObject
{
@public
  NSSavePanel *panel;
  BOOL ok;
  BOOL wasSheet;
}
- (void) answer: (NSTimer *)timer;
@end

@implementation Answerer
- (void) answer: (NSTimer *)timer
{
  wasSheet = ([panel styleMask] & NSTitledWindowMask) == 0;
  if (ok)
    {
      [panel ok: nil];
    }
  else
    {
      [panel cancel: nil];
    }
  wakeModalLoop();
}
@end

static void runAutoSheet(NSSavePanel *panel, NSWindow *parent, NSString *dir, BOOL ok)
{
  Answerer *answerer = [[Answerer new] autorelease];
  NSInteger result;

  answerer->panel = panel;
  answerer->ok = ok;
  [[NSRunLoop currentRunLoop]
    addTimer: [NSTimer timerWithTimeInterval: 0.5
                                      target: answerer
                                    selector: @selector(answer:)
                                    userInfo: nil
                                     repeats: NO]
     forMode: NSModalPanelRunLoopMode];
  /* Named here, the parent needs not be key, which the window manager
   * decides on its own time. */
  [NSApp activateIgnoringOtherApps: YES];
  pump(0.5);
  result = [panel runModalForDirectory: dir file: @"zzz" relativeToWindow: parent];
  PASS(answerer->wasSheet, "a synchronous save panel hangs from the window as a sheet");
  PASS(result == (ok ? NSOKButton : NSCancelButton),
       "the synchronous sheet ended with %s (got %ld)", ok ? "OK" : "Cancel", (long)result);
}

/* A panel of the application's own, run for a window that is named. */
@interface PanelLook : NSObject
{
@public
  NSPanel *panel;
  BOOL wasSheet;
}
- (void) look: (NSTimer *)timer;
@end

@implementation PanelLook
- (void) look: (NSTimer *)timer
{
  wasSheet = ([panel styleMask] & NSTitledWindowMask) == 0;
  [NSApp stopModalWithCode: 7];
  wakeModalLoop();
}
@end

static void runOwnPanel(NSWindow *docWindow, BOOL sheet)
{
  PanelLook *look = [[PanelLook new] autorelease];
  NSPanel *panel = [[[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 200, 100)
                                               styleMask: NSTitledWindowMask
                                                 backing: NSBackingStoreBuffered
                                                   defer: NO] autorelease];
  NSInteger code;
  NSTimer *timer;

  [panel setReleasedWhenClosed: NO];
  look->panel = panel;
  /* Repeats, as a loop without any timer left does not see that it was
   * stopped. */
  timer = [NSTimer timerWithTimeInterval: 0.5
                                  target: look
                                selector: @selector(look:)
                                userInfo: nil
                                 repeats: YES];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
  if (docWindow != nil)
    {
      code = [NSApp runModalForWindow: panel relativeToWindow: docWindow];
    }
  else
    {
      code = [NSApp runModalForWindow: panel];
    }
  [timer invalidate];
  [panel orderOut: nil];
  PASS(look->wasSheet == sheet, "an own panel run %s is %s sheet",
       docWindow != nil ? "for a window" : "alone", sheet ? "a" : "no");
  PASS(code == 7, "and its code is returned (%ld)", (long)code);
  PASS(([panel styleMask] & NSTitledWindowMask) != 0, "it has its title bar back");
}

static void checkModalAfterSheet(NSSavePanel *panel, NSWindow *parent, NSString *how)
{
  Inspector *inspector = [[Inspector new] autorelease];
  NSTimer *timer;
  const char *h = [how UTF8String];

  inspector->panel = panel;
  timer = [NSTimer timerWithTimeInterval: 0.5
                                  target: inspector
                                selector: @selector(inspect:)
                                userInfo: nil
                                 repeats: NO];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSModalPanelRunLoopMode];
  [panel runModal];
  [inspector->fallback invalidate];
  PASS(inspector->visible, "after a sheet ended with %s, the modal panel is up", h);
  PASS(inspector->titled, "after a sheet ended with %s, the modal panel has a title bar", h);
  PASS(!inspector->undecorated,
       "after a sheet ended with %s, the window manager frames the panel", h);
  PASS(!inspector->transientToOldParent,
       "after a sheet ended with %s, the panel is transient for no window", h);
  PASS(!inspector->sheetRole, "after a sheet ended with %s, the panel is no sheet", h);
  PASS(inspector->key, "after a sheet ended with %s, the modal panel is key", h);
  PASS(inspector->closeEnded, "after a sheet ended with %s, closing the panel ends it", h);
}

/* Save as PDF: the save panel runs app-modal while the Print panel hangs
 * from the document window as a sheet. */
static void checkModalOverPrintSheet(NSSavePanel *panel, NSWindow *parent, NSString *how)
{
  NSPanel *print = [[NSPanel alloc] initWithContentRect: NSMakeRect(0, 0, 400, 300)
                                              styleMask: NSTitledWindowMask
                                                backing: NSBackingStoreBuffered
                                                  defer: YES];

  [NSApp beginSheet: print
     modalForWindow: parent
      modalDelegate: nil
     didEndSelector: NULL
        contextInfo: NULL];
  pump(0.5);
  checkModalAfterSheet(panel, parent, how);
  [NSApp endSheet: print];
  [print orderOut: nil];
  pump(0.3);
  [print release];
}

int main(int argc, char **argv)
{
  CREATE_AUTORELEASE_POOL(arp);
  NSString *path = [[[NSFileManager defaultManager] currentDirectoryPath]
    stringByAppendingPathComponent: @"../GershwinBehaviors.bundle"];
  NSBundle *bundle = [NSBundle bundleWithPath: path];
  NSString *dir = [NSTemporaryDirectory()
    stringByAppendingPathComponent:
      [NSString stringWithFormat: @"t_GBSheetReuse-%d", getpid()]];
  NSWindow *parent;
  NSSavePanel *panel;

  START_SET("GBSheet panel reused as a modal dialog")

  [NSApplication sharedApplication];
  PASS([bundle load], "behaviors bundle loads from %s", [path UTF8String]);
  [[NSFileManager defaultManager] createDirectoryAtPath: dir
                            withIntermediateDirectories: YES
                                             attributes: nil
                                                  error: NULL];

  parent = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 600, 500)
                                       styleMask: NSTitledWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  [parent orderFront: nil];
  [parent makeKeyWindow];

  /* Each case first answers a sheet, then runs the same shared panel
   * app-modal while a print sheet is up, as Save as PDF does. */
  panel = [NSSavePanel savePanel];
  checkModalOverPrintSheet(panel, parent, @"no sheet before");
  [panel setDirectory: dir];
  [panel setNameFieldStringValue: @"first"];
  runSheet(panel, parent, YES);
  checkModalOverPrintSheet(panel, parent, @"OK");

  panel = [NSSavePanel savePanel];
  runSheet(panel, parent, NO);
  checkModalOverPrintSheet(panel, parent, @"Cancel");

  panel = [NSSavePanel savePanel];
  runAutoSheet(panel, parent, dir, YES);
  checkModalOverPrintSheet(panel, parent, @"OK, synchronous");

  panel = [NSSavePanel savePanel];
  runAutoSheet(panel, parent, dir, NO);
  runOwnPanel(parent, YES);
  runOwnPanel(nil, NO);
  checkModalOverPrintSheet(panel, parent, @"Cancel, synchronous");

  [parent close];
  [[NSFileManager defaultManager] removeItemAtPath: dir error: NULL];

  END_SET("GBSheet panel reused as a modal dialog")

  DESTROY(arp);
  return 0;
}
