/*
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */

/* ObjectTesting coverage for NSScroller+GB: a click in a scroller's track
 * with Option held does the other of what a plain click does there, so a
 * user who scrolls by the page can still jump to a spot and the other way
 * round.  Needs an X display; run with -GSTheme GNUstep so the Eau theme
 * bundle is not loaded on top. */

#import "Testing.h"
#import <AppKit/AppKit.h>

/* Starts at its top, as text and lists do. */
@interface Page : NSView
@end

@implementation Page
- (BOOL)isFlipped
{
  return YES;
}
@end

static NSEvent *mouseEvent(NSEventType type, NSWindow *w, NSPoint p, NSUInteger mods)
{
  return [NSEvent mouseEventWithType:type
                            location:p
                       modifierFlags:mods
                           timestamp:0
                        windowNumber:[w windowNumber]
                             context:nil
                         eventNumber:0
                          clickCount:1
                            pressure:1];
}

/* Clicks the vertical scroller's track near its bottom end and answers how
 * far down the document then shows. */
static CGFloat clickTrack(NSScrollView *scroll, NSUInteger mods)
{
  NSScroller *scroller = [scroll verticalScroller];
  NSWindow *w = [scroll window];
  NSRect slot = [scroller rectForPart:NSScrollerKnobSlot];
  NSPoint p = [scroller convertPoint:NSMakePoint(NSMidX(slot), NSMaxY(slot) - 5) toView:nil];

  [[scroll documentView] scrollPoint:NSZeroPoint];
  [NSApp postEvent:mouseEvent(NSLeftMouseUp, w, p, mods) atStart:NO];
  [scroller mouseDown:mouseEvent(NSLeftMouseDown, w, p, mods)];
  return NSMinY([[scroll contentView] bounds]);
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  NSScrollView *scroll;
  NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
  CGFloat page;

  [NSApplication sharedApplication];
  window = [[NSWindow alloc] initWithContentRect:NSMakeRect(100, 100, 300, 200)
                                       styleMask:NSTitledWindowMask
                                         backing:NSBackingStoreBuffered
                                           defer:NO];
  scroll = [[[NSScrollView alloc] initWithFrame:NSMakeRect(0, 0, 300, 200)] autorelease];
  [scroll setHasVerticalScroller:YES];
  [scroll setDocumentView:[[[Page alloc] initWithFrame:NSMakeRect(0, 0, 280, 4000)] autorelease]];
  [window setContentView:scroll];
  page = NSHeight([[scroll contentView] bounds]) - [scroll verticalPageScroll];

  START_SET("a plain click in the track jumps, an Option click pages")
  [defaults setBool:NO forKey:@"GSScrollerScrollsByPage"];
  PASS(clickTrack(scroll, 0) > 3000, "a plain click jumps to the spot (%.0f)",
       NSMinY([[scroll contentView] bounds]));
  PASS(clickTrack(scroll, NSAlternateKeyMask) == page, "an Option click goes one page (%.0f)",
       NSMinY([[scroll contentView] bounds]));
  END_SET("a plain click in the track jumps, an Option click pages")

  START_SET("a plain click in the track pages, an Option click jumps")
  [defaults setBool:YES forKey:@"GSScrollerScrollsByPage"];
  PASS(clickTrack(scroll, 0) == page, "a plain click goes one page (%.0f)",
       NSMinY([[scroll contentView] bounds]));
  PASS(clickTrack(scroll, NSAlternateKeyMask) > 3000, "an Option click jumps to the spot (%.0f)",
       NSMinY([[scroll contentView] bounds]));
  END_SET("a plain click in the track pages, an Option click jumps")

  [defaults removeObjectForKey:@"GSScrollerScrollsByPage"];
  [arp release];
  return 0;
}
