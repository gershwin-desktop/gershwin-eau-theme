/* t_TexturedButtonCorners.m - ObjectTesting coverage for the corners of a
 * textured rounded button (the toolbar button style) under the Eau theme.
 *
 * The rules proven here (behavioral spec, gershwin-eau-theme):
 *
 *  1. A textured rounded button has the corners of a segmented control
 *     (radius 4) at any height, so the buttons of a toolbar match the
 *     segmented controls beside them instead of turning into pills when
 *     they are as short as those.
 *  2. A rounded push button of that height is still a pill.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_TexturedButtonCorners -GSTheme $PWD/../Eau.theme
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <AppKit/AppKit.h>
#import <GNUstepGUI/GSTheme.h>
#import "Testing.h"

@interface GSTheme (EauButtonPath)
- (NSBezierPath *) buttonBezierPathWithRect: (NSRect)frame
                                   andStyle: (int)style
                                     inCell: (NSCell *)cell;
@end

/* Longer than a tagged small string: a file whose string literals all fit
 * into tagged pointers emits no constant string section, and the runtime's
 * section bounds then fail to link. */
static NSString * const kButtonTitle = @"Toolbar button title";

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSRect frame = NSMakeRect(0, 0, 60, 24);
  /* Inside a corner of radius 4, outside one of radius 12. */
  NSPoint nearCorner = NSMakePoint(3, 3);
  NSBezierPath *textured, *rounded;
  NSButtonCell *cell;

  [NSApplication sharedApplication];

  START_SET("textured rounded button corners")
  cell = [[[NSButtonCell alloc] initTextCell: kButtonTitle] autorelease];
  textured = [[GSTheme theme] buttonBezierPathWithRect: frame
                                              andStyle: NSTexturedRoundedBezelStyle
                                                inCell: cell];
  rounded = [[GSTheme theme] buttonBezierPathWithRect: frame
                                             andStyle: NSRoundedBezelStyle
                                               inCell: cell];
  PASS([textured containsPoint: nearCorner],
       "a 24 point textured rounded button has small corners, like a segmented control");
  PASS([rounded containsPoint: nearCorner] == NO,
       "a 24 point rounded push button is still a pill");
  END_SET("textured rounded button corners")

  [arp release];
  return 0;
}
