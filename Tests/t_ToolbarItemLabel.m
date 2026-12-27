/* t_ToolbarItemLabel.m - ObjectTesting coverage for the space around the
 * label of a toolbar item under the Eau theme.
 *
 * The rule proven here (behavioral spec, gershwin-eau-theme): the button of
 * an item is at least 8 pixels wider than its label on each side, so that
 * neighboring labels keep apart and the last one keeps off the window's
 * border.
 *
 * Run with the theme under test, on a scratch display:
 *   DISPLAY=:97 ./obj/t_ToolbarItemLabel -GSTheme $PWD/../Eau.theme
 *
 * SPDX-License-Identifier: BSD-2-Clause OR GPL-3.0-or-later
 */
#import <AppKit/AppKit.h>
#import "Testing.h"

@interface NSToolbarItem (BackView)
- (NSView *) _backView;
@end

@interface Labels : NSObject <NSToolbarDelegate>
@end

@implementation Labels

- (NSArray *) toolbarAllowedItemIdentifiers: (NSToolbar *)toolbar
{
  return [NSArray arrayWithObjects: @"A Rather Long Label", @"Cut", nil];
}

- (NSArray *) toolbarDefaultItemIdentifiers: (NSToolbar *)toolbar
{
  return [self toolbarAllowedItemIdentifiers: toolbar];
}

- (NSToolbarItem *) toolbar: (NSToolbar *)toolbar
      itemForItemIdentifier: (NSString *)identifier
  willBeInsertedIntoToolbar: (BOOL)flag
{
  NSToolbarItem *item = [[NSToolbarItem alloc] initWithItemIdentifier: identifier];

  [item setLabel: identifier];
  [item setImage: [NSImage imageNamed: @"NSApplicationIcon"]];
  return [item autorelease];
}

@end

int main(void)
{
  NSAutoreleasePool *arp = [NSAutoreleasePool new];
  NSWindow *window;
  NSToolbar *toolbar;
  NSButton *button;
  NSUInteger i;

  [NSApplication sharedApplication];

  START_SET("space around the label of a toolbar item")
  window = [[NSWindow alloc] initWithContentRect: NSMakeRect(100, 100, 400, 200)
                                       styleMask: NSTitledWindowMask
                                         backing: NSBackingStoreBuffered
                                           defer: NO];
  toolbar = [[NSToolbar alloc] initWithIdentifier: @"labels"];
  [toolbar setDelegate: [Labels new]];
  [window setToolbar: toolbar];
  [window orderFront: nil];
  PASS([[toolbar items] count] == 2, "the toolbar has its items");
  for (i = 0; i < 2; i++)
    {
      button = (NSButton *)[[[toolbar items] objectAtIndex: i] _backView];
      CGFloat label = [[button title] sizeWithAttributes:
        [NSDictionary dictionaryWithObject: [button font] forKey: NSFontAttributeName]].width;
      PASS(label > 0 && NSWidth([button frame]) >= label + 16,
           "%s has space on both sides (%g in %g)", [[button title] UTF8String], label,
           NSWidth([button frame]));
    }
  END_SET("space around the label of a toolbar item")

  [arp release];
  return 0;
}
