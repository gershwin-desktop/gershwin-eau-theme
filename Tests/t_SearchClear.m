/* t_SearchClear.m - the "x" of a search field under the Eau theme: the text
 * editor must not cover it, and clicking it while typing empties the text.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_SearchClear -GSTheme $PWD/../Eau.theme
 *
 * Copyright (c) 2026 Simon Peter
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <AppKit/AppKit.h>
#import "Testing.h"

static NSString * const kWindowTitle = @"Clearing a search field";

@interface Counter : NSObject
{
@public
  int sent;
}
- (void)changed:(id)sender;
@end

@implementation Counter
- (void)changed:(id)sender
{
  sent++;
}
@end

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  NSSearchField *field;
  NSRect cancel, text;
  NSPoint click;
  Counter *counter;
  int typed;

  [NSApplication sharedApplication];

  START_SET("clearing a search field")
  window = [[NSWindow alloc]
    initWithContentRect: NSMakeRect(100, 100, 300, 60)
              styleMask: NSBorderlessWindowMask
                backing: NSBackingStoreBuffered
                  defer: NO];
  [window setTitle: kWindowTitle];
  field = [[NSSearchField alloc] initWithFrame: NSMakeRect(10, 10, 180, 22)];
  counter = [Counter new];
  [field setTarget: counter];
  [field setAction: @selector(changed:)];
  [[window contentView] addSubview: field];
  [window orderFront: nil];
  [window makeFirstResponder: field];
  [(NSText *)[field currentEditor] insertText: @"mouse"];

  cancel = [[field cell] cancelButtonRectForBounds: [field bounds]];
  text = [[field cell] searchTextRectForBounds: [field bounds]];
  PASS_EQUAL([field stringValue], @"mouse", "the field knows what is typed");
  PASS(NSMaxX(text) <= NSMinX(cancel),
    "the editor leaves the x uncovered (%g, x at %g)",
    NSMaxX(text), NSMinX(cancel));

  click = [field convertPoint: NSMakePoint(NSMidX(cancel), NSMidY(cancel))
                       toView: nil];
  typed = counter->sent;
  [field mouseDown:
    [NSEvent mouseEventWithType: NSLeftMouseDown
                       location: click
                  modifierFlags: 0
                      timestamp: 0
                   windowNumber: [window windowNumber]
                        context: nil
                    eventNumber: 0
                     clickCount: 1
                       pressure: 1.0]];
  PASS_EQUAL([field stringValue], @"", "the x empties the field");
  PASS_EQUAL([(NSText *)[field currentEditor] string], @"",
    "and what the editor shows");
  PASS(counter->sent > typed, "and tells the target");
  END_SET("clearing a search field")

  [arp release];
  return 0;
}
