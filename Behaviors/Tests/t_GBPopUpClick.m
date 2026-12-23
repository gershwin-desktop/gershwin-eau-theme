/* t_GBPopUpClick.m
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* A popup is worked in two ways: press, drag to an item and release, or click
 * to open, move, and click an item.  The release of the opening click chooses
 * nothing, so it must neither blink the item nor hold the pointer in place.
 * Uses the built GershwinBehaviors bundle and the real pointer: needs an X
 * display of its own; run with -GSTheme GNUstep. */

#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSDisplayServer.h>
#import <X11/Xlib.h>
#import <objc/runtime.h>
#import "Testing.h"

/* What the user does, one step each 0.4 seconds, while the menu tracks. */
enum { kEnd, kRelease, kPress, kMoveTo };
typedef struct { int what; int item; } Step;

@interface Hand : NSObject
{
@public
  NSPopUpButton *popUp;
  NSWindow *window;
  const Step *steps;
  int next;
  NSInteger highlightedAfterMove;
  int changes;
  int changesOnFirstRelease;
}
@end

static Hand *gHand = nil;

static void (*originalHighlight)(id, SEL, NSInteger) = NULL;

static void countedHighlight(id self, SEL _cmd, NSInteger index)
{
  gHand->changes++;
  originalHighlight(self, _cmd, index);
}

@implementation Hand
- (NSMenuView *) menuView
{
  return [[popUp menu] menuRepresentation];
}

- (void) pointTo: (int)item
{
  NSMenuView *view = [self menuView];
  NSRect r = [view convertRect: [view rectOfItemAtIndex: item] toView: nil];
  NSPoint p = [[view window] convertBaseToScreen: NSMakePoint(NSMidX(r), NSMidY(r))];
  Display *dpy = (Display *)[GSCurrentServer() serverDevice];

  XWarpPointer(dpy, None, DefaultRootWindow(dpy), 0, 0, 0, 0, (int)p.x,
               (int)(NSHeight([[window screen] frame]) - p.y));
  XSync(dpy, False);
}

- (NSEvent *) button: (NSEventType)type
{
  return [NSEvent mouseEventWithType: type
                            location: [window mouseLocationOutsideOfEventStream]
                       modifierFlags: 0
                           timestamp: 0
                        windowNumber: [window windowNumber]
                             context: nil
                         eventNumber: 0
                          clickCount: 1
                            pressure: 1.0];
}

- (void) step: (NSTimer *)timer
{
  Step step = steps[next];

  if (next == 1 && changesOnFirstRelease < 0)
    {
      changesOnFirstRelease = changes;
    }
  if (next > 0 && steps[next - 1].what == kMoveTo)
    {
      highlightedAfterMove = [[self menuView] highlightedItemIndex];
    }
  if (step.what == kEnd)
    {
      return;
    }
  next++;
  if (step.what == kMoveTo)
    {
      [self pointTo: step.item];
    }
  else
    {
      changes = 0;
      [NSApp postEvent: [self button: step.what == kPress ? NSLeftMouseDown : NSLeftMouseUp]
               atStart: NO];
    }
}

- (void) perform: (const Step *)what
{
  NSTimer *timer;

  [popUp selectItemAtIndex: 0];
  steps = what;
  next = 0;
  highlightedAfterMove = -1;
  changesOnFirstRelease = -1;
  timer = [NSTimer timerWithTimeInterval: 0.4 target: self selector: @selector(step:)
                                userInfo: nil repeats: YES];
  [[NSRunLoop currentRunLoop] addTimer: timer forMode: NSEventTrackingRunLoopMode];
  /* The pointer is on the popup's title, where the chosen item opens. */
  {
    NSRect r = [popUp convertRect: [popUp bounds] toView: nil];
    NSPoint p = [window convertBaseToScreen: NSMakePoint(NSMidX(r), NSMidY(r))];
    Display *dpy = (Display *)[GSCurrentServer() serverDevice];

    XWarpPointer(dpy, None, DefaultRootWindow(dpy), 0, 0, 0, 0, (int)p.x,
                 (int)(NSHeight([[window screen] frame]) - p.y));
    XSync(dpy, False);
  }
  [popUp mouseDown: [self button: NSLeftMouseDown]];
  [timer invalidate];
}
@end

int main(int argc, const char *argv[])
{
  NSAutoreleasePool *pool = [NSAutoreleasePool new];
  NSBundle *bundle;

  [[NSUserDefaults standardUserDefaults]
    registerDefaults: [NSDictionary dictionaryWithObject: @"NSMacintoshInterfaceStyle"
                                                  forKey: @"NSMenuInterfaceStyle"]];
  bundle = [NSBundle bundleWithPath:
    [[[NSFileManager defaultManager] currentDirectoryPath]
      stringByAppendingPathComponent: @"../GershwinBehaviors.bundle"]];
  PASS([bundle load], "the built GershwinBehaviors bundle loads");
  [[[bundle principalClass] alloc] init];
  [NSApplication sharedApplication];

  gHand = [Hand new];
  originalHighlight = (void (*)(id, SEL, NSInteger))method_setImplementation(
    class_getInstanceMethod([NSMenuView class], @selector(setHighlightedItemIndex:)),
    (IMP)countedHighlight);
  gHand->window = [[NSWindow alloc] initWithContentRect: NSMakeRect(200, 200, 300, 200)
                                              styleMask: NSTitledWindowMask
                                                backing: NSBackingStoreBuffered
                                                  defer: NO];
  gHand->popUp = [[NSPopUpButton alloc] initWithFrame: NSMakeRect(50, 90, 200, 24)
                                            pullsDown: NO];
  [gHand->popUp addItemsWithTitles:
    [NSArray arrayWithObjects: @"Alpha", @"Beta", @"Gamma", nil]];
  [[gHand->window contentView] addSubview: gHand->popUp];
  [gHand->window orderFrontRegardless];
  [[NSRunLoop currentRunLoop] runUntilDate: [NSDate dateWithTimeIntervalSinceNow: 1.0]];

  {
    static const Step clicks[] = {
      { kRelease, 0 }, { kMoveTo, 1 }, { kMoveTo, 2 }, { kPress, 0 }, { kRelease, 0 }, { kEnd, 0 } };
    [gHand perform: clicks];
    PASS(gHand->changesOnFirstRelease == 0, "the click that opens a popup blinks nothing (%d)",
         gHand->changesOnFirstRelease);
    PASS(gHand->highlightedAfterMove == 2, "the item under the pointer is highlighted (%d)",
         (int)gHand->highlightedAfterMove);
    PASS([gHand->popUp indexOfSelectedItem] == 2, "and a second click chooses it");
  }
  {
    static const Step drag[] = { { kMoveTo, 1 }, { kRelease, 0 }, { kEnd, 0 } };
    [gHand perform: drag];
    PASS([gHand->popUp indexOfSelectedItem] == 1, "press, drag and release chooses as well");
    PASS(gHand->changes >= 4, "and the chosen item blinks (%d)", gHand->changes);
  }
  {
    static const Step twice[] = {
      { kRelease, 0 }, { kPress, 0 }, { kRelease, 0 }, { kEnd, 0 } };
    [gHand perform: twice];
    PASS([gHand->popUp indexOfSelectedItem] == 0
         && ![[[gHand menuView] window] isVisible],
         "two clicks in place close the menu with what was chosen before");
    PASS(gHand->changes >= 4, "which blinks at the second (%d)", gHand->changes);
  }
  [pool release];
  return 0;
}
