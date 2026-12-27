/* t_IndicatorFocusRing.m - ObjectTesting coverage for the keyboard focus ring
 * of check boxes and radio buttons under the Eau theme.
 *
 * The rule proven here (behavioral spec, gershwin-eau-theme): the ring is
 * drawn around the box or the circle, not around the whole view, which a
 * layout usually makes much wider than the title.  A push button keeps the
 * ring around all of it.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_IndicatorFocusRing -GSTheme $PWD/../Eau.theme
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import "Testing.h"

@interface GSTheme (FocusRingHook)
- (void) gbKeyboardFocusVisibilityChanged: (BOOL)visible inWindow: (NSWindow *)window;
@end

static NSRect ringOf(NSView *view)
{
  NSView *content = [[view window] contentView];

  [[GSTheme theme] drawFocusFrame: [view bounds] view: view];
  for (NSView *sub in [content subviews])
    {
      if ([NSStringFromClass([sub class]) isEqualToString: @"EauFocusOverlay"])
        {
          return [[sub valueForKey: @"ringPath"] bounds];
        }
    }
  return NSZeroRect;
}

static NSButton *button(NSView *content, NSRect frame, NSButtonType type)
{
  NSButton *b = [[NSButton alloc] initWithFrame: frame];

  [b setTitle: @"Title"];
  [b setButtonType: type];
  [content addSubview: b];
  return [b autorelease];
}

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  NSView *content;
  NSRect ring;

  [NSApplication sharedApplication];

  START_SET("focus ring of check boxes and radio buttons")
  window = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 400, 200)
                                       styleMask: NSTitledWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  content = [window contentView];
  [window orderFront: nil];
  [[GSTheme theme] gbKeyboardFocusVisibilityChanged: YES inWindow: window];

  ring = ringOf(button(content, NSMakeRect(20, 150, 300, 18), NSSwitchButton));
  PASS(NSWidth(ring) > 10 && NSWidth(ring) < 30 && NSMinX(ring) < 22,
       "the ring of a check box is around its box (%s)", [NSStringFromRect(ring) UTF8String]);
  ring = ringOf(button(content, NSMakeRect(20, 100, 300, 18), NSRadioButton));
  PASS(NSWidth(ring) > 10 && NSWidth(ring) < 30 && NSMinX(ring) < 22,
       "the ring of a radio button is around its circle (%s)", [NSStringFromRect(ring) UTF8String]);
  ring = ringOf(button(content, NSMakeRect(20, 50, 100, 20), NSMomentaryPushInButton));
  PASS(NSWidth(ring) >= 100, "the ring of a push button is around the button (%s)",
       [NSStringFromRect(ring) UTF8String]);
  END_SET("focus ring of check boxes and radio buttons")

  [arp release];
  return 0;
}
